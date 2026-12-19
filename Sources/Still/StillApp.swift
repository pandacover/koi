import AppKit
import SwiftUI
import Worlds

enum Light: String, CaseIterable { case automatic = "Auto", day = "Day", night = "Night" }

@MainActor
@main
final class StillApp: NSObject, NSApplicationDelegate, ObservableObject {
    static func main() {
        if CommandLine.arguments.contains("--check-art") {
            for id in WorldID.allCases {
                for night in [0.0, 1.0] {
                    let image = thumbnail(id, progress: ProgressState(), night: night)
                    guard !image.representations.isEmpty, image.tiffRepresentation != nil else {
                        fatalError("No image rendered for \(id.title)")
                    }
                }
            }
            print("Rendered all Still gallery images.")
            return
        }
        let application = NSApplication.shared
        let delegate = StillApp()
        application.setActivationPolicy(.accessory)
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }

    private let desktop = Desktop()
    private let sound = Ambience()
    private let shortcut = Shortcut()
    private let panel = NSPopover()
    private var status: NSStatusItem!
    private var clock: Timer?
    private var animation: Timer?
    private var lastTick = 0.0
    private var suspensions = Set<Notification.Name>()
    private var sleeping: Bool { !suspensions.isEmpty }
    private var weatherTask: Task<Void, Never>?
    private var nextLookup = Date.distantPast
    private var lastSaved = Journal()
    private var nextSave = Date.distantPast
    private var saveURL = URL.applicationSupportDirectory.appending(path: "Still/Journal.json")
    private(set) var studio = Studio(Journal())
    private(set) var shortcutReady = false

    @Published private(set) var selected = WorldID.island
    @Published private(set) var art: [WorldID: NSImage] = [:]
    @Published private(set) var focus = ""
    @Published private(set) var message = ""
    @Published private(set) var saveWarning = ""
    @Published private(set) var location = ""
    @Published private(set) var weatherStatus = ""
    @Published private(set) var weather = Weather.clear
    @Published var light = Light(rawValue: UserDefaults.standard.string(forKey: "light") ?? "") ?? .automatic {
        didSet {
            UserDefaults.standard.set(light.rawValue, forKey: "light")
            applySky()
            refreshArt()
        }
    }
    @Published var volume = UserDefaults.standard.double(forKey: "volume") {
        didSet {
            UserDefaults.standard.set(volume, forKey: "volume")
            updateSound()
        }
    }
    @Published var paused = UserDefaults.standard.bool(forKey: "paused") {
        didSet {
            UserDefaults.standard.set(paused, forKey: "paused")
            schedule()
            updateSound()
        }
    }
    @Published var economical = UserDefaults.standard.bool(forKey: "economical") {
        didSet {
            UserDefaults.standard.set(economical, forKey: "economical")
            schedule()
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let defaults = UserDefaults.standard
        if let id = defaults.string(forKey: "recovery"), let uuid = UUID(uuidString: id) {
            saveURL = saveURL.deletingLastPathComponent().appending(path: "Recovery-\(uuid).json")
        }
        do {
            lastSaved = try Journal.load(from: saveURL)
        } catch {
            // Never overwrite an unreadable journal, including a prior recovery file.
            let id = UUID()
            defaults.set(id.uuidString, forKey: "recovery")
            saveURL = saveURL.deletingLastPathComponent().appending(path: "Recovery-\(id).json")
            saveWarning = "Your original save was unreadable. Using \(saveURL.lastPathComponent) in Application Support/Still."
        }
        studio = Studio(lastSaved)
        selected = studio.world
        weather = Weather(rawValue: defaults.string(forKey: "weather") ?? "") ?? .clear
        location = defaults.string(forKey: "city") ?? ""
        applySky()
        desktop.rebuild(studio)

        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = status.button {
            let icon = NSImage(systemSymbolName: "mountain.2.fill", accessibilityDescription: "Still")
            icon?.isTemplate = true
            button.image = icon
            button.imagePosition = .imageLeading
            button.toolTip = "Still"
            button.target = self
            button.action = #selector(togglePanel)
        }
        shortcutReady = shortcut.install { [weak self] in self?.togglePlay() }
        panel.behavior = .transient
        panel.contentViewController = NSHostingController(rootView: Library(model: self))
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification,
                     NSWorkspace.willSleepNotification] {
            center.addObserver(self, selector: #selector(sleepDisplay), name: name, object: nil)
        }
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification,
                     NSWorkspace.didWakeNotification] {
            center.addObserver(self, selector: #selector(wakeDisplay), name: name, object: nil)
        }
        clock = Timer.scheduledTimer(timeInterval: 1, target: self, selector: #selector(clockFired(_:)),
                                     userInfo: nil, repeats: true)
        clock?.tolerance = 0.15
        heartbeat()
        updateSound()
        if !defaults.bool(forKey: "welcomed") {
            defaults.set(true, forKey: "welcomed")
            DispatchQueue.main.async { [weak self] in self?.togglePanel() }
        }
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        guard status != nil else { return }
        leavePlay()
        desktop.rebuild(studio)
        schedule()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !panel.isShown { togglePanel() }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        animation?.invalidate()
        clock?.invalidate()
        weatherTask?.cancel()
        sound.stop()
        shortcut.uninstall()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        save()
    }

    @objc private func sleepDisplay(_ note: Notification) {
        suspensions.insert(note.name)
        leavePlay()
        schedule()
        updateSound()
        save()
    }

    @objc private func wakeDisplay(_ note: Notification) {
        switch note.name {
        case NSWorkspace.screensDidWakeNotification: suspensions.remove(NSWorkspace.screensDidSleepNotification)
        case NSWorkspace.sessionDidBecomeActiveNotification: suspensions.remove(NSWorkspace.sessionDidResignActiveNotification)
        default: suspensions.remove(NSWorkspace.willSleepNotification)
        }
        guard !sleeping else { return }
        studio.advance(0, now: Date())
        heartbeat()
        updateSound()
        desktop.redraw(studio)
    }

    @objc private func togglePanel() {
        guard let button = status.button else { return }
        if panel.isShown { panel.close(); return }
        leavePlay()
        refreshArt()
        desktop.rememberFrontmostApp()
        NSApp.activate(ignoringOtherApps: true)
        panel.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        panel.contentViewController?.view.window?.makeKey()
    }

    func togglePlay() {
        guard !sleeping else { return }
        if studio.frame.playing { leavePlay(); return }
        panel.close()
        desktop.enter(studio) { [weak self] in self?.leavePlay() }
        schedule()
        updateSound()
    }

    private func leavePlay() {
        guard studio.frame.playing else { return }
        desktop.leave(studio)
        save()
        schedule()
        updateSound()
    }

    func select(_ world: WorldID) {
        studio.select(world)
        selected = world
        desktop.redraw(studio)
        message = ""
        updateSound()
        save()
    }

    private func refreshArt() {
        art = Dictionary(uniqueKeysWithValues: WorldID.allCases.map {
            ($0, thumbnail($0, progress: studio.progress($0), night: studio.frame.night))
        })
    }

    func startFocus(_ minutes: Int) {
        studio.start(minutes: minutes, now: Date())
        message = ""
        heartbeat()
        save()
    }

    func cancelFocus() {
        studio.cancel(now: Date())
        heartbeat()
        save()
    }

    private func save() {
        let current = studio.snapshot()
        guard current != lastSaved else { return }
        do {
            try current.save(to: saveURL)
            lastSaved = current
            if saveURL.lastPathComponent == "Journal.json" { saveWarning = "" }
        } catch {
            saveWarning = "Still couldn’t save your progress. \(error.localizedDescription)"
        }
    }

    @objc private func clockFired(_ timer: Timer) { heartbeat() }

    private func heartbeat() {
        let now = Date()
        if let rewarded = studio.settle(now) {
            studio.advance(0, now: now)
            message = "\(rewarded.title) earned a focus reward."
            if panel.isShown { refreshArt() }
            desktop.redraw(studio)
            save()
        }
        if let deadline = studio.deadline, let id = studio.focusWorld {
            let seconds = max(0, Int(ceil(deadline.timeIntervalSince(now))))
            let timer = String(format: "%02d:%02d", seconds / 60, seconds % 60)
            focus = "\(id.title)    \(timer)"
            status.button?.title = " \(timer)"
        } else if !focus.isEmpty {
            focus = ""
            status.button?.title = ""
        }
        if now >= nextSave {
            save()
            nextSave = now.addingTimeInterval(8)
        }
        guard !sleeping else { return }
        if !location.isEmpty && now >= nextLookup { lookup(location) }
        if light == .automatic { applySky() }
        schedule()
    }

    private func schedule() {
        let playing = studio.frame.playing
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let low = economical || ProcessInfo.processInfo.isLowPowerModeEnabled
        let fps = playing ? (low ? 24 : 40) : (low ? 5 : 12)
        let stopped = sleeping || !desktop.visible || (!playing && (paused || reduce))
        let interval = 1.0 / Double(fps)
        if !stopped, animation?.timeInterval == interval { return }
        animation?.invalidate()
        animation = nil
        guard !stopped else { return }
        lastTick = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: interval, target: self, selector: #selector(tick),
                          userInfo: nil, repeats: true)
        timer.tolerance = playing ? 0.001 : interval * 0.15
        RunLoop.main.add(timer, forMode: .common)
        animation = timer
    }

    @objc private func tick(_ timer: Timer) {
        let now = ProcessInfo.processInfo.systemUptime
        studio.advance(now - lastTick, now: Date())
        lastTick = now
        desktop.redraw(studio)
    }

    private func applySky() {
        let amount = light == .automatic ? Atmosphere.night(at: Date()) : (light == .night ? 1.0 : 0.0)
        guard studio.frame.night != amount || studio.frame.weather != weather else { return }
        studio.setSky(night: amount, weather: weather)
        desktop.redraw(studio)
    }

    private func updateSound() {
        if sleeping || (paused && !studio.frame.playing) { sound.stop(); return }
        sound.update(world: selected, weather: weather, volume: volume)
    }

    private func setWeather(_ value: Weather) {
        weather = value
        UserDefaults.standard.set(value.rawValue, forKey: "weather")
        applySky()
        updateSound()
    }

    func manual(_ value: Weather) {
        weatherTask?.cancel()
        location = ""
        weatherStatus = ""
        UserDefaults.standard.removeObject(forKey: "city")
        setWeather(value)
    }

    func lookup(_ city: String) {
        weatherTask?.cancel()
        location = city.trimmingCharacters(in: .whitespacesAndNewlines)
        nextLookup = Date().addingTimeInterval(1800)
        weatherStatus = "Looking up \(location)…"
        let query = location
        weatherTask = Task { [weak self] in
            do {
                let result = try await LocalWeather.lookup(city: query)
                guard let self, !Task.isCancelled else { return }
                UserDefaults.standard.set(query, forKey: "city")
                self.weatherStatus = "\(result.place) · \(result.weather.rawValue.capitalized)"
                self.setWeather(result.weather)
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.weatherStatus = error.localizedDescription
            }
        }
    }
}
