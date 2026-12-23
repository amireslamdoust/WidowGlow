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
    private var watchdog: Process?
    private var applyCoordinator: LightingApplyCoordinator?

    init(controller: KeyboardController = KeyboardController()) {
        self.controller = controller
        self.settings = SettingsStore.shared.load()
        controller.onConnectionChange = { [weak self] connected in
            DispatchQueue.main.async {
                self?.connected = connected
                self?.statusText = self?.controller.statusSummary() ?? ""
                self?.refreshPreviewFrame()
            }
        }
        controller.onFrame = { [weak self] frame in
            DispatchQueue.main.async {
                guard let self, self.settings.softwarePatternEnabled else { return }
                self.preview = frame
            }
        }
        applyCoordinator = LightingApplyCoordinator(
            apply: { [weak self] settings, sendBrightness in
                guard let self else { return }
                if sendBrightness {
                    try self.controller.setBrightness(percent: max(settings.brightnessPercent, 1))
                }
                if settings.softwarePatternEnabled {
                    self.controller.startPattern(settings.pattern)
                } else {
                    self.controller.stopPattern()
                    try self.controller.applyHardwareEffect(settings.hardwareEffect, color: settings.staticColor)
                }
            },
            completion: { [weak self] outcome in
                DispatchQueue.main.async {
                    self?.finishApply(outcome)
                }
            }
        )
        refreshPreviewFrame()
        applyPersistedLighting()
        startPreviewLoop()
        observeWakeAndQuit()
        watchdog = ProcessGuard.startWatchdog()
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
                self.selectStaticColor(WidowGlowCore.RGBColor(newValue))
            }
        )
    }

    func refreshConnection() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let connected = self.controller.reconnect()
            DispatchQueue.main.async {
                self.connected = connected
                self.statusText = self.controller.statusSummary()
                self.inputMonitoringGranted = self.controller.inputMonitoringGranted
                if connected {
                    self.lastMessage = "Keyboard reconnected and lighting restored."
                    self.applyPersistedLighting(forceBrightness: true)
                }
            }
        }
    }

    func persistAndApply() {
        SettingsStore.shared.save(settings)
        applyPersistedLighting()
    }

    func applyPersistedLighting(forceBrightness: Bool = false) {
        let settings = self.settings.sanitizedForLaunch()
        self.settings = settings
        applyCoordinator?.submit(settings, forceBrightness: forceBrightness)
        inputMonitoringGranted = controller.inputMonitoringGranted
    }

    func selectStaticColor(_ color: WidowGlowCore.RGBColor) {
        settings.selectStaticColor(color)
        persistAndApply()
        refreshPreviewFrame(force: true)
    }

    private func finishApply(_ outcome: LightingApplyCoordinator.Outcome) {
        guard outcome.settings == settings else { return }
        connected = controller.isConnected
        statusText = controller.statusSummary()
        if let errorDescription = outcome.errorDescription {
            lastMessage = errorDescription
        } else {
            lastMessage = ""
        }
        refreshPreviewFrame(force: true)
    }

    func applyPreset(_ preset: LightingSettings) {
        settings = preset
        persistAndApply()
    }

    func setHardwareEffect(_ effect: HardwareEffect) {
        settings.selectHardwareEffect(effect)
        persistAndApply()
    }

    func setSoftwarePattern(_ pattern: SoftwarePattern) {
        settings.selectSoftwarePattern(pattern)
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
        previewTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 12.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshPreviewFrame()
            }
        }
    }

    func refreshPreviewNow() {
        refreshPreviewFrame()
    }

    private func refreshPreviewFrame(force: Bool = false) {
        guard previewSurfaceVisible else { return }
        if !force && NSColorPanel.shared.isVisible { return }
        if settings.softwarePatternEnabled {
            preview = controller.lastFrame
            return
        }
        preview = HardwarePreview.render(
            effect: settings.hardwareEffect,
            color: settings.staticColor,
            time: Date().timeIntervalSince1970,
            dimmed: !connected
        )
    }

    private var previewSurfaceVisible: Bool {
        NSApp.windows.contains { $0.isVisible }
    }
}

extension WidowGlowCore.RGBColor {
    init(_ color: Color) {
        let converted = NSColor(color).usingColorSpace(.sRGB) ?? NSColor.red
        self.init(
            red: Double(converted.redComponent),
            green: Double(converted.greenComponent),
            blue: Double(converted.blueComponent)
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
