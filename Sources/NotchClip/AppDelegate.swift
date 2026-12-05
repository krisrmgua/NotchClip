import AppKit
import NotchCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel?
    private var monitor: ClipboardMonitor?
    private var notch: NotchController?
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let key = try KeychainKey.loadOrCreate(service: Self.keychainService)
            let store = try ClipStore(path: Self.databasePath, vault: Vault(key: key))
            let model = AppModel(store: store)
            let monitor = ClipboardMonitor(store: store)
            monitor.onChange = { [weak model] in model?.reload() }
            model.onWillWrite = { [weak monitor] in monitor?.markWritten() }
            model.onOpenSettings = { [weak self] in self?.openSettings() }
            let notch = NotchController(model: model)

            self.model = model
            self.monitor = monitor
            self.notch = notch
            model.reload()
            monitor.start()
            notch.start()
            AppModel.promptForAccessibilityIfNeeded()
        } catch {
            let alert = NSAlert()
            alert.messageText = "NotchClip could not start"
            alert.informativeText = "\(error)"
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        installStatusItem()
    }

    /// NOTCHCLIP_DATA_DIR and NOTCHCLIP_KEYCHAIN_SERVICE let you run a separate instance with its own
    /// history and key, for example to take screenshots without showing your own clipboard.
    private static var databasePath: String {
        if let dir = ProcessInfo.processInfo.environment["NOTCHCLIP_DATA_DIR"], !dir.isEmpty {
            return (dir as NSString).appendingPathComponent("clips.sqlite")
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("NotchClip/clips.sqlite").path
    }

    private static var keychainService: String {
        if let service = ProcessInfo.processInfo.environment["NOTCHCLIP_KEYCHAIN_SERVICE"], !service.isEmpty {
            return service
        }
        return "com.krisrmgua.notchclip"
    }

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "NotchClip")
        let menu = NSMenu()
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "unknown"
        let build = info?["CFBundleVersion"] as? String ?? "unknown"
        let versionItem = NSMenuItem(title: "NotchClip \(version) (\(build))", action: nil, keyEquivalent: "")
        versionItem.isEnabled = false
        menu.addItem(versionItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Show History", action: #selector(showHistory), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(withTitle: "Clear History (keeps pinned)", action: #selector(clearHistory), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit NotchClip", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for entry in menu.items { entry.target = entry.action == #selector(NSApplication.terminate(_:)) ? nil : self }
        item.menu = menu
        statusItem = item
    }

    @objc private func showHistory() {
        model?.reload()
        notch?.show()
    }

    @objc private func clearHistory() {
        guard let model else { return }
        try? model.store.clearUnpinned()
        model.reload()
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let host = NSHostingController(rootView: SettingsView(onClear: { [weak self] in self?.clearHistory() }))
            let window = NSWindow(contentViewController: host)
            window.title = "NotchClip Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.center()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
