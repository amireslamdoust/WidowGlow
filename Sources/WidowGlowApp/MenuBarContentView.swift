import AppKit
import SwiftUI
import WidowGlowCore

struct MenuBarContentView: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow
    var isPopover: Bool = true
    @State private var tab = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            Picker("Panel", selection: $tab) {
                Text("Lighting").tag(0)
                Text("Patterns").tag(1)
                Text("Diagnostics").tag(2)
            }
            .pickerStyle(.segmented)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Live Keyboard Preview")
                            .font(.headline)
                        KeyboardPreviewView(
                            matrix: model.preview,
                            selected: tab == 2 ? USQWERTYLayout.key(named: model.diagnosticKeyName) : nil,
                            onSelect: tab == 2 ? { key in model.diagnosticKeyName = key.label } : nil
                        )
                        .onAppear { model.refreshPreviewNow() }
                    }
                    .glowCard()
                    if tab == 0 {
                        lightingPanel
                    } else if tab == 1 {
                        patternsPanel
                    } else {
                        DiagnosticsPanel(model: model)
                    }
                    if showsLastMessage {
                        Text(model.lastMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: isPopover ? 560 : nil)
            .frame(maxHeight: isPopover ? 560 : .infinity)

            HStack {
                Button("Per-Key Editor") { openWindow(id: "per-key") }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: isPopover ? 620 : nil)
        .frame(
            minWidth: 620,
            maxWidth: isPopover ? 620 : .infinity,
            minHeight: isPopover ? nil : 620,
            maxHeight: isPopover ? nil : .infinity
        )
        .clipped()
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(model.connected ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
                .padding(.top, 4)
            Text(model.statusText)
                .font(.caption)
                .lineLimit(model.connected ? 1 : 8)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button("Reconnect") { model.refreshConnection() }
            if isPopover {
                Button("Open Window") { openWindow(id: "main") }
            }
        }
    }

    private var lightingPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Brightness & Colour")
                    .font(.headline)
                HStack {
                    Text("Brightness")
                    Slider(
                        value: Binding(
                            get: { Double(model.settings.brightnessPercent) },
                            set: { model.settings.brightnessPercent = Int($0.rounded()) }
                        ),
                        in: 0...100,
                        step: 1
                    ) { editing in
                        if !editing { model.persistAndApply() }
                    }
                    Text("\(model.settings.brightnessPercent)%")
                        .monospacedDigit()
                        .frame(width: 40, alignment: .trailing)
                }
                ColorPicker("Static colour", selection: model.staticColorBinding, supportsOpacity: false)
                staticSwatches
            }
            .glowCard()

            VStack(alignment: .leading, spacing: 8) {
                Text("Hardware effects")
                    .font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(HardwareEffect.allCases.filter { $0 != .custom }, id: \.self) { effect in
                        activeButton(
                            effect.displayName,
                            active: !model.settings.softwarePatternEnabled && model.settings.hardwareEffect == effect
                        ) {
                            model.setHardwareEffect(effect)
                        }
                    }
                }
            }
            .glowCard()

            VStack(alignment: .leading, spacing: 8) {
                Text("Presets")
                    .font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(LightingSettings.presets, id: \.presetName) { preset in
                        activeButton(
                            preset.presetName,
                            active: model.settings.matches(preset)
                        ) {
                            model.applyPreset(preset)
                        }
                    }
                }
            }
            .glowCard()
        }
    }

    private var patternsPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Now playing: \(nowPlayingName)")
                .font(.subheadline.weight(.semibold))
            if !model.inputMonitoringGranted && model.settings.pattern.pattern.isReactive {
                HStack(alignment: .top) {
                    Text("Tip: grant Input Monitoring to trigger reactive lighting from live key presses. Patterns and hardware controls still work without it.")
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Grant") { model.requestInputMonitoring() }
                }
            }

            patternGroup(
                title: "When you press a key",
                patterns: SoftwarePattern.allCases.filter(\.isReactive)
            )
            patternGroup(
                title: "Runs by itself",
                patterns: SoftwarePattern.allCases.filter { !$0.isReactive }
            )

            VStack(alignment: .leading, spacing: 8) {
                Text("Pattern controls")
                    .font(.headline)
                ColorPicker("Base colour", selection: model.baseColorBinding, supportsOpacity: false)
                ColorPicker("Accent colour", selection: model.accentColorBinding, supportsOpacity: false)
                Toggle("Rainbow", isOn: Binding(
                    get: { model.settings.pattern.rainbow },
                    set: { model.settings.pattern.rainbow = $0; model.persistAndApply() }
                ))

                HStack {
                    Text("Speed")
                    Slider(
                        value: Binding(
                            get: { model.settings.pattern.speed },
                            set: { model.settings.pattern.speed = $0 }
                        ),
                        in: 0.05...1
                    ) { editing in
                        if !editing { model.persistAndApply() }
                    }
                }

                HStack {
                    Text("FPS cap")
                    Slider(
                        value: Binding(
                            get: { Double(model.settings.pattern.fpsCap) },
                            set: { model.settings.pattern.fpsCap = Int($0.rounded()) }
                        ),
                        in: 8...60,
                        step: 1
                    ) { editing in
                        if !editing { model.persistAndApply() }
                    }
                    Text("\(model.settings.pattern.fpsCap)")
                        .monospacedDigit()
                        .frame(width: 28, alignment: .trailing)
                }
            }
            .glowCard()
        }
    }

    private var staticSwatches: some View {
        let colours: [(String, WidowGlowCore.RGBColor)] = [
            ("Red", .red),
            ("Orange", .orange),
            ("Yellow", .yellow),
            ("Green", .green),
            ("Cyan", .cyan),
            ("Blue", .blue),
            ("Purple", WidowGlowCore.RGBColor(r: 160, g: 64, b: 255)),
            ("Pink", WidowGlowCore.RGBColor(r: 255, g: 64, b: 160)),
            ("White", .white)
        ]
        return HStack(spacing: 6) {
            ForEach(colours, id: \.0) { name, colour in
                Button {
                    model.selectStaticColor(colour)
                } label: {
                    Circle()
                        .fill(Color(colour))
                        .frame(width: 18, height: 18)
                        .overlay(
                            Circle().stroke(
                                model.settings.hardwareEffect == .static && !model.settings.softwarePatternEnabled && model.settings.staticColor == colour
                                    ? Color.primary
                                    : Color.primary.opacity(0.25),
                                lineWidth: 2
                            )
                        )
                }
                .buttonStyle(.plain)
                .help(name)
                .accessibilityLabel(name)
            }
        }
    }

    private var showsLastMessage: Bool {
        let message = model.lastMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else { return false }
        return !model.statusText.contains(message)
    }

    private var nowPlayingName: String {
        if model.settings.softwarePatternEnabled {
            return model.settings.pattern.pattern.displayName
        }
        return model.settings.hardwareEffect.displayName
    }

    private func patternGroup(title: String, patterns: [SoftwarePattern]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            ForEach(patterns, id: \.self) { pattern in
                let active = model.settings.softwarePatternEnabled && model.settings.pattern.pattern == pattern
                Button {
                    model.setSoftwarePattern(pattern)
                } label: {
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(pattern.displayName)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(pattern.summary)
                                .font(.caption)
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        if active {
                            Text("ON")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.2), in: Capsule())
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .buttonStyle(.plain)
                .padding(8)
                .background(active ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .glowCard()
    }

    @ViewBuilder
    private func activeButton(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Group {
            if active {
                Button(action: action) {
                    Text(title)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button(action: action) {
                    Text(title)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

extension View {
    func glowCard() -> some View {
        padding(10)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
    }
}
