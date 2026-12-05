import Foundation

/// User settings, kept in UserDefaults. Read on the fly so changes apply without a restart.
enum NotchSettings {
    static let defaults = UserDefaults.standard

    static let defaultExcludedApps = [
        "com.1password.1password",
        "com.bitwarden.desktop",
        "com.apple.keychainaccess",
    ]

    static var retentionCount: Int {
        let n = defaults.integer(forKey: "retentionCount")
        return n > 0 ? n : 500
    }

    static var retentionDays: Int {
        let n = defaults.integer(forKey: "retentionDays")
        return n > 0 ? n : 30
    }

    /// Unpinned items not used for this long are removed.
    static var retentionCutoff: Date {
        Date().addingTimeInterval(-Double(retentionDays) * 86_400)
    }

    static var excludedApps: Set<String> {
        guard let stored = defaults.array(forKey: "excludedApps") as? [String] else {
            return Set(defaultExcludedApps)
        }
        return Set(stored)
    }

    static func setExcludedApps(_ apps: [String]) {
        defaults.set(apps, forKey: "excludedApps")
    }

    /// Seconds the mouse must stay in the notch before the panel opens.
    static var hoverDelay: Double {
        defaults.object(forKey: "hoverDelay") == nil ? 0.15 : defaults.double(forKey: "hoverDelay")
    }

    /// After a click, send Command-V to the app you were using. Needs Accessibility permission.
    static var autoPaste: Bool {
        defaults.object(forKey: "autoPaste") == nil ? true : defaults.bool(forKey: "autoPaste")
    }

    /// Also record screenshots saved to the screenshot folder, so Command-Shift-4 files show under Screenshots.
    static var watchScreenshots: Bool {
        defaults.object(forKey: "watchScreenshots") == nil ? true : defaults.bool(forKey: "watchScreenshots")
    }

    /// Where macOS saves screenshots: the screencapture location, or the Desktop.
    static var screenshotFolder: URL {
        if let custom = screencaptureLocation {
            return URL(fileURLWithPath: (custom as NSString).expandingTildeInPath, isDirectory: true)
        }
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
    }

    private static var screencaptureLocation: String? {
        UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location")
    }

    static var collections: [String] {
        get { (defaults.array(forKey: "collections") as? [String]) ?? ["Personal", "Work"] }
        set { defaults.set(newValue, forKey: "collections") }
    }
}
