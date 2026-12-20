import AppKit
import SwiftUI
import WidowGlowCore

@main
struct WidowGlowApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra("WidowGlow", systemImage: "keyboard.fill") {
            MenuBarContentView(model: model)
        }
        .menuBarExtraStyle(.window)

        Window("Per-Key Editor", id: "per-key") {
            PerKeyEditorWindow(model: model)
        }
        .defaultSize(width: 700, height: 340)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}
