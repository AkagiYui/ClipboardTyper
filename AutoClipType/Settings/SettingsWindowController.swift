import AppKit
import SwiftUI

enum SettingsWindowLayout {
    static let defaultContentSize = NSSize(width: 560, height: 540)
    static let minimumContentSize = NSSize(width: 520, height: 420)
}

@MainActor
final class SettingsWindowController {
    private let services: AppServices
    private var window: NSWindow?

    init(services: AppServices) {
        self.services = services
    }

    func show() {
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let rootView = SettingsView()
            .environment(\.settingsStore, services.settingsStore)
            .environment(services.appState)

        let hostingController = NSHostingController(rootView: rootView)
        // Let SwiftUI's fitting size drive the window height so it always shows
        // the full content instead of a hardcoded height that can clip rows.
        hostingController.sizingOptions = [.preferredContentSize]

        let window = NSWindow(contentViewController: hostingController)
        window.title = String(localized: "settings.title")
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.isReleasedWhenClosed = false
        window.contentMinSize = SettingsWindowLayout.minimumContentSize
        window.center()

        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}