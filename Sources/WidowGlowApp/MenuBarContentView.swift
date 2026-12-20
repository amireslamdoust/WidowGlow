import AppKit
import SwiftUI
import WidowGlowCore

struct MenuBarContentView: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @State private var tab = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Circle()
                    .fill(model.connected ? Color.green : Color.orange)
                    .frame(width: 8, height: 8)
                Text(model.statusText)
                    .font(.caption)
                    .lineLimit(2)
                Spacer()
                Button("Refresh") { model.refreshConnection() }
            }

            Picker("Panel", selection: $tab) {
                Text("Lighting").tag(0)
                Text("Patterns").tag(1)
                Text("Diagnostics").tag(2)
            }
            .pickerStyle(.segmented)

            KeyboardPreviewView(matrix: model.preview, compact: true)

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
            }

            HStack {
                Button("Per-Key Editor") { openWindow(id: "per-key") }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
        }
        .padding(12)
        .frame(width: 460)
    }

    private var lightingPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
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

            Text("Hardware effects")
                .font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 6)], spacing: 6) {
                ForEach(HardwareEffect.allCases.filter { $0 != .custom }, id: \.self) { effect in
                    Button(effect.displayName) {
                        model.setHardwareEffect(effect)
                    }
                    .buttonStyle(.bordered)
                }
            }

            Text("Presets")
                .font(.headline)
            HStack {
                ForEach(LightingSettings.presets, id: \.presetName) { preset in
                    Button(preset.presetName) {
                        model.applyPreset(preset)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private var patternsPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !model.inputMonitoringGranted {
                HStack {
                    Text("Input Monitoring is off. Reactive patterns still animate, but key presses will not trigger lighting until permission is granted.")
                        .font(.caption)
                    Button("Grant") { model.requestInputMonitoring() }
                }
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 6)], spacing: 6) {
                ForEach(SoftwarePattern.allCases, id: \.self) { pattern in
                    Button(pattern.displayName) {
                        model.setSoftwarePattern(pattern)
                    }
                    .buttonStyle(.bordered)
                }
            }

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
    }
}
