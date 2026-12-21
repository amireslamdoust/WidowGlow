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
                        KeyboardPreviewView(matrix: model.preview)
                    }
                    .glowCard()
                    if tab == 0 {
                        lightingPanel
                    } else if tab == 1 {
                        patternsPanel
                    } else {
                        DiagnosticsPanel(model: model)
                    }
                    if !model.lastMessage.isEmpty {
                        Text(model.lastMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: isPopover ? 500 : nil)
            .frame(maxHeight: isPopover ? 500 : .infinity)

            HStack {
                Button("Per-Key Editor") { openWindow(id: "per-key") }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: isPopover ? 560 : nil)
        .frame(
            minWidth: 560,
            maxWidth: isPopover ? 560 : .infinity,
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
            Button("Refresh") { model.refreshConnection() }
            Button("Reconnect") { model.reconnectKeyboard() }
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
            }
            .glowCard()

            VStack(alignment: .leading, spacing: 8) {
                Text("Hardware effects")
                    .font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 6)], spacing: 6) {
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
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 6)], spacing: 6) {
                    ForEach(LightingSettings.presets, id: \.presetName) { preset in
                        activeButton(
                            preset.presetName,
                            active: model.settings.presetName == preset.presetName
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
            if !model.inputMonitoringGranted && model.settings.pattern.pattern.isReactive {
                HStack(alignment: .top) {
                    Text("Tip: grant Input Monitoring to trigger reactive lighting from live key presses. Patterns and hardware controls still work without it.")
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Grant") { model.requestInputMonitoring() }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Patterns")
                    .font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 6)], spacing: 6) {
                    ForEach(SoftwarePattern.allCases, id: \.self) { pattern in
                        activeButton(
                            pattern.displayName,
                            active: model.settings.softwarePatternEnabled && model.settings.pattern.pattern == pattern
                        ) {
                            model.setSoftwarePattern(pattern)
                        }
                    }
                }
            }
            .glowCard()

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

    @ViewBuilder
    private func activeButton(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        if active {
            Button(title, action: action)
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
        } else {
            Button(title, action: action)
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
        }
    }
}

extension View {
    func glowCard() -> some View {
        padding(10)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
    }
}
