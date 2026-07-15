import AppKit
import ApplicationServices

struct PermissionService {
    static var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Asks the system for accessibility access.
    ///
    /// Unlike `isAccessibilityTrusted`, this uses the prompting API, which both
    /// shows the native "允许控制此电脑" dialog and registers the app in
    /// 系统设置 > 隐私与安全性 > 辅助功能. Without ever calling this, the app never
    /// appears in that list and users have to add it manually with the "+" button.
    @discardableResult
    static func requestAccessibility() -> Bool {
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
    }

    static func openAccessibilitySettings() {
        let urls = [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
            "x-apple.systempreferences:com.apple.preference.universalaccess"
        ]

        for urlString in urls {
            guard let url = URL(string: urlString) else { continue }
            if NSWorkspace.shared.open(url) {
                return
            }
        }
    }
}