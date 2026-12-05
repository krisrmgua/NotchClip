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

    static var collections: [String] {
        get { (defaults.array(forKey: "collections") as? [String]) ?? ["Personal", "Work"] }
        set { defaults.set(newValue, forKey: "collections") }
    }
}
