import AppKit
import SwiftUI
import Worlds

@MainActor
struct Library: View {
    @ObservedObject var model: StillApp
    @State private var settings = false
    @State private var minutes = 25
    @State private var city = ""
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Still").font(.system(size: 25, weight: .medium, design: .serif))
                Spacer()
                Button { model.paused.toggle() } label: {
                    Image(systemName: model.paused ? "play.fill" : "pause.fill")
                }
                .help(model.paused ? "Resume wallpaper" : "Pause wallpaper and sound")
                .accessibilityLabel(model.paused ? "Resume wallpaper" : "Pause wallpaper")
                Button {
                    city = model.location
                    settings.toggle()
                } label: {
                    Image(systemName: settings ? "square.grid.2x2" : "slider.horizontal.3")
                }
                .help(settings ? "Worlds" : "Settings")
                .accessibilityLabel(settings ? "Worlds" : "Settings")
                Button("Quit") { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
            .controlSize(.large)

            if settings {
                preferences
            } else {
                gallery
            }
            Divider()
            if !model.saveWarning.isEmpty {
                Text(model.saveWarning).font(.caption).foregroundStyle(.orange)
            }
            focusRow
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.selected.title).font(.headline)
                    Text(model.shortcutReady ? "⌥⌘P to play · Esc to leave" : "Shortcut unavailable · Esc to leave")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Play") { model.togglePlay() }
                    .buttonStyle(.borderedProminent).controlSize(.large)
            }
        }
        .padding(18)
        .frame(width: 428)
        .tint(Color(red: 0.15, green: 0.48, blue: 0.44))
    }

    private var gallery: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 13) {
                ForEach(WorldID.allCases, id: \.self) { id in
                    Button { model.select(id) } label: {
                        VStack(spacing: 6) {
                            Group {
                                if let image = model.art[id] {
                                    Image(nsImage: image).resizable()
                                } else {
                                    Color.secondary.opacity(0.15)
                                }
                            }
                            .aspectRatio(1.6, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                            .overlay {
                                if model.selected == id {
                                    RoundedRectangle(cornerRadius: 11).stroke(.tint, lineWidth: 2).padding(-3)
                                }
                            }
                            Text(id.title)
                                .font(.system(size: 12, weight: model.selected == id ? .semibold : .regular))
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(id.title)
                    .accessibilityAddTraits(model.selected == id ? .isSelected : [])
                }
            }
            .padding(4)
        }
        .frame(height: 334)
        .scrollIndicators(.automatic)
    }

    private var focusRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            if model.focus.isEmpty {
                HStack {
                    Picker("Focus", selection: $minutes) {
                        ForEach([5, 15, 25, 45, 60], id: \.self) { Text("\($0) min").tag($0) }
                    }
                    .fixedSize()
                    Spacer()
                    Button("Start focus") { model.startFocus(minutes) }
                }
                Text(model.message.isEmpty ? "Finish a session to grow this world." : model.message)
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                HStack {
                    Text(model.focus).monospacedDigit().font(.headline)
                    Spacer()
                    Button("End early") { model.cancelFocus() }
                }
                Text("Focus in progress").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var preferences: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 13) {
                Picker("Light", selection: $model.light) {
                    ForEach(Light.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                Picker("Weather", selection: Binding(
                    get: { model.location.isEmpty ? model.weather.rawValue : "city" },
                    set: { if let value = Weather(rawValue: $0) { model.manual(value) } }
                )) {
                    ForEach(Weather.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0.rawValue) }
                    if !model.location.isEmpty { Text("Follow city").tag("city") }
                }
                HStack {
                    TextField("City for live weather", text: $city)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { if !city.isEmpty { model.lookup(city) } }
                    Button("Use city") { model.lookup(city) }
                        .disabled(city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if !model.weatherStatus.isEmpty {
                    Text(model.weatherStatus).font(.callout)
                }
                Text("Use city sends a city name and its coordinates to [Open-Meteo](https://open-meteo.com/) every 30 minutes. Choose a weather preset to stop.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Divider()
                HStack {
                    Text("Sound")
                    Slider(value: $model.volume, in: 0...1).accessibilityLabel("Sound volume")
                    Button(model.volume > 0 ? "Mute" : "Enable") {
                        model.volume = model.volume > 0 ? 0 : 0.35
                    }
                }
                Toggle("Save energy with fewer frames", isOn: $model.economical)
                Text("Low Power Mode lowers the frame rate automatically. Reduce Motion freezes ambient animation.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(4)
        }
        .frame(height: 334)
    }
}
