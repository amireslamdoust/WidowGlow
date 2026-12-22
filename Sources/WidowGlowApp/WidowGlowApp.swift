import AppKit
import SwiftUI
import WidowGlowCore

@main
struct WidowGlowApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra("WidowGlow", systemImage: "keyboard.fill") {
            MenuBarContentView(model: model, isPopover: true)
        }
        .menuBarExtraStyle(.window)

        Window("WidowGlow", id: "main") {
            MenuBarContentView(model: model, isPopover: false)
                .frame(minWidth: 620, minHeight: 680)
        }
        .defaultSize(width: 760, height: 760)

        Window("Per-Key Editor", id: "per-key") {
            PerKeyEditorWindow(model: model)
        }
        .defaultSize(width: 760, height: 380)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}
