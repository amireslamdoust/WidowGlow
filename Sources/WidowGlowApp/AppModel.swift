import AppKit
import Foundation
import SwiftUI
import WidowGlowCore

@MainActor
final class AppModel: ObservableObject {
    @Published var settings: LightingSettings
    @Published var connected = false
    @Published var statusText = "Looking for Razer BlackWidow V3…"
    @Published var preview = KeyboardMatrix()
    @Published var inputMonitoringGranted = false
    @Published var selectedEditorKey: KeyCap?
    @Published var editorColor = WidowGlowCore.RGBColor.red
    @Published var diagnosticKeyName = "W"
    @Published var diagnosticDim = true
    @Published var lastMessage = ""

    let controller: KeyboardController
    private var previewTimer: Timer?

    init(controller: KeyboardController = KeyboardController()) {
        self.controller = controller
        self.settings = SettingsStore.shared.load()
        controller.onConnectionChange = { [weak self] connected in
            DispatchQueue.main.async {
                self?.connected = connected
                self?.statusText = self?.controller.statusSummary() ?? ""
            }
        }
        refreshConnection()
        applyPersistedLighting()
        startPreviewLoop()
        observeWakeAndQuit()
    }

    var baseColorBinding: Binding<Color> {
        Binding(
            get: { Color(self.settings.pattern.baseColor) },
            set: { newValue in
                self.settings.pattern.baseColor = WidowGlowCore.RGBColor(newValue)
                self.persistAndApply()
            }
        )
    }

    var accentColorBinding: Binding<Color> {
        Binding(
            get: { Color(self.settings.pattern.accentColor) },
            set: { newValue in
                self.settings.pattern.accentColor = WidowGlowCore.RGBColor(newValue)
                self.persistAndApply()
            }
        )
    }

    var staticColorBinding: Binding<Color> {
        Binding(
            get: { Color(self.settings.staticColor) },
            set: { newValue in
                self.settings.staticColor = WidowGlowCore.RGBColor(newValue)
                self.persistAndApply()
            }
        )
    }

    func refreshConnection() {
        connected = controller.reconnect()
        statusText = controller.statusSummary()
        inputMonitoringGranted = controller.inputMonitoringGranted
    }

    func reconnectKeyboard() {
        refreshConnection()
        if connected {
            lastMessage = "Keyboard reconnected and lighting restored."
        }
    }

    func persistAndApply() {
        SettingsStore.shared.save(settings)
        applyPersistedLighting()
    }

    func applyPersistedLighting() {
        do {
            try controller.setBrightness(percent: settings.brightnessPercent)
            if settings.softwarePatternEnabled {
                controller.startPattern(settings.pattern)
            } else {
                controller.stopPattern()
                try controller.applyHardwareEffect(settings.hardwareEffect, color: settings.staticColor)
            }
            lastMessage = ""
        } catch {
            lastMessage = error.localizedDescription
            preview = controller.renderPreview()
        }
        connected = controller.isConnected
        statusText = controller.statusSummary()
    }

    func applyPreset(_ preset: LightingSettings) {
        settings = preset
        persistAndApply()
    }

    func setHardwareEffect(_ effect: HardwareEffect) {
        settings.hardwareEffect = effect
        settings.softwarePatternEnabled = false
        persistAndApply()
    }

    func setSoftwarePattern(_ pattern: SoftwarePattern) {
        settings.pattern.pattern = pattern
        settings.softwarePatternEnabled = true
        persistAndApply()
    }

    func requestInputMonitoring() {
        _ = KeyMonitor.requestListenPermission()
        inputMonitoringGranted = KeyMonitor.hasListenPermission()
        if settings.softwarePatternEnabled {
            controller.startPattern(settings.pattern)
        }
    }

    func applyEditorColor() {
        guard let key = selectedEditorKey else { return }
        do {
            controller.stopPattern()
            settings.softwarePatternEnabled = false
            try controller.setKey(named: key.label, color: editorColor, exclusive: false)
            preview = controller.lastFrame
        } catch {
            lastMessage = error.localizedDescription
        }
    }

    func runBoardDiagnostic(_ diagnostic: DiagnosticColor) {
        do {
            settings.softwarePatternEnabled = false
            try controller.runDiagnostic(diagnostic)
            preview = controller.lastFrame
            lastMessage = "Board diagnostic: \(diagnostic.displayName)"
        } catch {
            lastMessage = error.localizedDescription
        }
    }

    func runKeyDiagnostic(_ diagnostic: DiagnosticColor) {
        do {
            settings.softwarePatternEnabled = false
            try controller.runKeyDiagnostic(name: diagnosticKeyName, diagnostic: diagnostic, dimSurroundings: diagnosticDim)
            preview = controller.lastFrame
            lastMessage = "Isolated \(diagnosticKeyName) as \(diagnostic.displayName)"
        } catch {
            lastMessage = error.localizedDescription
        }
    }

    private func observeWakeAndQuit() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.controller.handleWake()
                self?.refreshConnection()
            }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.controller.prepareForQuit()
        }
    }

    private func startPreviewLoop() {
        controller.onFrame = { [weak self] frame in
            DispatchQueue.main.async {
                self?.preview = frame
            }
        }
        previewTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.settings.softwarePatternEnabled {
                    self.preview = self.controller.lastFrame.cells.contains(where: { $0 != .black })
                        ? self.controller.lastFrame
                        : self.controller.renderPreview()
                }
            }
        }
    }
}

extension WidowGlowCore.RGBColor {
    init(_ color: Color) {
        let converted = NSColor(color).usingColorSpace(.sRGB) ?? NSColor.red
        self.init(
            r: UInt8((converted.redComponent * 255).rounded()),
            g: UInt8((converted.greenComponent * 255).rounded()),
            b: UInt8((converted.blueComponent * 255).rounded())
        )
    }
}

extension Color {
    init(_ color: WidowGlowCore.RGBColor) {
        self.init(
            red: Double(color.r) / 255.0,
            green: Double(color.g) / 255.0,
            blue: Double(color.b) / 255.0
        )
    }
}
