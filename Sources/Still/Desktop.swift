import AppKit
import Worlds

@MainActor
private final class CanvasView: NSView {
    let studio: Studio
    init(studio: Studio) {
        self.studio = studio
        super.init(frame: .zero)
        autoresizingMask = [.width, .height]
    }
    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    private var viewport: Viewport { Viewport(width: bounds.width, height: bounds.height) }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let transform = viewport
        context.saveGState()
        context.translateBy(x: transform.origin.x, y: transform.origin.y)
        context.scaleBy(x: transform.scale, y: transform.scale)
        studio.draw(QuartzPainter(context))
        context.restoreGState()
    }

    private func send(_ kind: Touch.Kind, _ event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        studio.input(Touch(kind, viewport.worldPoint(V(local.x, local.y))))
        needsDisplay = true
    }

    override func mouseMoved(with event: NSEvent) { send(.hover, event) }
    override func mouseDown(with event: NSEvent) { send(.down, event) }
    override func mouseDragged(with event: NSEvent) { send(.drag, event) }
    override func mouseUp(with event: NSEvent) { send(.up, event) }
}

@MainActor
private final class PlayWindow: NSWindow {
    var leave: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { leave?() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { leave?() } else { super.keyDown(with: event) }
    }
    override func resignKey() {
        super.resignKey()
        guard isVisible else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isKeyWindow else { return }
            self.leave?()
        }
    }
}

@MainActor
final class Desktop {
    private var wallpapers: [NSWindow] = []
    private var play: PlayWindow?
    private var caption: NSTextField?
    private var lastHint = ""
    private var changedAt = 0.0
    private var previousApp: NSRunningApplication?

    var visible: Bool {
        play != nil || wallpapers.contains { $0.occlusionState.contains(.visible) }
    }

    private func configure(_ window: NSWindow, studio: Studio, screen: NSScreen) -> CanvasView {
        window.isReleasedWhenClosed = false
        window.hasShadow = false
        window.isOpaque = true
        window.animationBehavior = .none
        window.isExcludedFromWindowsMenu = true
        window.setFrame(screen.frame, display: false)
        let view = CanvasView(studio: studio)
        view.frame = NSRect(origin: .zero, size: screen.frame.size)
        window.contentView = view
        return view
    }

    func rebuild(_ studio: Studio) {
        wallpapers.forEach { $0.orderOut(nil) }
        wallpapers = NSScreen.screens.map { screen in
            let window = NSWindow(contentRect: screen.frame, styleMask: .borderless,
                                  backing: .buffered, defer: false)
            _ = configure(window, studio: studio, screen: screen)
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            window.ignoresMouseEvents = true
            window.orderFrontRegardless()
            return window
        }
    }

    func rememberFrontmostApp() {
        if let app = NSWorkspace.shared.frontmostApplication,
           app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp = app
        }
    }

    func enter(_ studio: Studio, leave: @escaping () -> Void) {
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main,
              play == nil else { return }
        let window = PlayWindow(contentRect: screen.frame, styleMask: .borderless,
                                backing: .buffered, defer: false)
        let canvas = configure(window, studio: studio, screen: screen)
        window.leave = leave
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.level = .floating
        window.acceptsMouseMovedEvents = true

        let done = NSButton(title: "Done   esc", target: self, action: #selector(exitPlay))
        done.bezelStyle = .rounded
        done.translatesAutoresizingMaskIntoConstraints = false
        canvas.addSubview(done)
        let hint = NSTextField(wrappingLabelWithString: studio.hint)
        hint.font = .systemFont(ofSize: 14, weight: .medium)
        hint.alignment = .center
        hint.textColor = .white
        hint.translatesAutoresizingMaskIntoConstraints = false
        let panel = NSView()
        panel.wantsLayer = true
        panel.layer?.backgroundColor = NSColor(white: 0.08, alpha: 0.76).cgColor
        panel.layer?.cornerRadius = 14
        panel.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(hint)
        canvas.addSubview(panel)
        NSLayoutConstraint.activate([
            done.topAnchor.constraint(equalTo: canvas.topAnchor, constant: screen.safeAreaInsets.top + 36),
            done.trailingAnchor.constraint(equalTo: canvas.trailingAnchor, constant: -28),
            panel.centerXAnchor.constraint(equalTo: canvas.centerXAnchor),
            panel.bottomAnchor.constraint(equalTo: canvas.bottomAnchor, constant: -48),
            panel.widthAnchor.constraint(lessThanOrEqualTo: canvas.widthAnchor, multiplier: 0.78),
            hint.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 18),
            hint.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -18),
            hint.topAnchor.constraint(equalTo: panel.topAnchor, constant: 10),
            hint.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -10)
        ])
        caption = hint
        lastHint = ""
        play = window
        studio.setPlaying(true)
        rememberFrontmostApp()
        studio.advance(0, now: Date())
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(canvas)
        redraw(studio)
    }

    @objc private func exitPlay() { play?.leave?() }

    func leave(_ studio: Studio) {
        guard let window = play else { return }
        play = nil
        caption = nil
        studio.setPlaying(false)
        window.leave = nil
        window.orderOut(nil)
        if NSApp.isActive, previousApp?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp?.activate(options: [])
        }
        previousApp = nil
        redraw(studio)
    }

    func redraw(_ studio: Studio) {
        if let play {
            play.contentView?.needsDisplay = true
            if lastHint != studio.hint {
                lastHint = studio.hint
                changedAt = studio.frame.t
                caption?.stringValue = lastHint
            }
            caption?.superview?.isHidden = studio.frame.t - changedAt > 7
        } else {
            wallpapers.forEach { $0.contentView?.needsDisplay = true }
        }
    }
}
