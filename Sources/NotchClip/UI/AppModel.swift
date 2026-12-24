import AppKit
import NotchCore
import SwiftUI

/// Shared state for the notch: what is shown, the active chip and collection, search, selection and pin.
@MainActor
final class AppModel: ObservableObject {
    let store: ClipStore

    @Published var kind: ClipKind? = nil { didSet { reload() } }
    @Published var collection: String? = nil { didSet { reload() } }
    @Published var query: String = "" { didSet { reload() } }
    @Published private(set) var items: [ClipItem] = []
    @Published var selection: Set<Int64> = []
    @Published var pinned = false
    /// The clock button: show the oldest copies first instead of the newest. Pinned items stay on top.
    @Published var oldestFirst = false { didSet { reload() } }
    @Published var isEditing = false
    @Published var collections: [String] = NotchSettings.collections {
        didSet { NotchSettings.collections = collections }
    }

    /// Set by the controller so the panel can close after a paste.
    var onClose: (() -> Void)?
    /// Set by the app so the monitor ignores the paste it is about to make.
    var onWillWrite: (() -> Void)?
    /// Opens the Settings window from the panel's settings button.
    var onOpenSettings: (() -> Void)?
    /// Bumped to move the cursor into the search field.
    @Published var searchFocusRequest = 0
    /// Bumped each time the notch panel opens so the card row can scroll to the latest clip.
    @Published private(set) var openGeneration = 0

    init(store: ClipStore) {
        self.store = store
    }

    /// Called when the notch panel is shown.
    func noteOpened() {
        openGeneration &+= 1
        reload()
    }

    func reload() {
        items = (try? store.items(kind: kind, collection: collection, query: query)) ?? []
        if oldestFirst {
            items.sort { a, b in
                if a.pinned != b.pinned { return a.pinned }
                return a.createdAt < b.createdAt
            }
        }
        selection = selection.intersection(Set(items.map(\.id)))
    }

    /// Item to bring into view when the panel opens (newest copy in the current sort).
    var latestScrollTargetID: Int64? {
        oldestFirst ? items.last?.id : items.first?.id
    }

    /// Plain click: put the item back on the clipboard and close the panel.
    func paste(_ item: ClipItem) {
        guard let payload = try? store.payload(id: item.id) else { return }
        onWillWrite?()
        PasteboardWriter.write(kind: item.kind, payload: payload)
        try? store.touch(item.id)
        reload()
        onClose?()
        if NotchSettings.autoPaste {
            if AXIsProcessTrusted() {
                // Give the panel a moment to close so the app underneath has focus again.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { Self.sendCommandV() }
            } else {
                Self.promptForAccessibilityIfNeeded()
            }
        }
    }

    /// Presses Command-V in the frontmost app.
    static func sendCommandV() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let vKey: CGKeyCode = 9
        let down = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cgSessionEventTap)
        up?.post(tap: .cgSessionEventTap)
    }

    /// Shows macOS's own prompt, which has an "Open System Settings" button and adds NotchClip to the list.
    /// Does nothing when permission is already granted.
    @discardableResult
    static func requestAccessibility() -> Bool {
        if AXIsProcessTrusted() { return true }
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// Opens Privacy & Security > Accessibility directly.
    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Prompts at most once per launch, and only when auto-paste is on but permission is missing.
    private static var askedForAccessibilityThisLaunch = false

    static func promptForAccessibilityIfNeeded() {
        guard NotchSettings.autoPaste, !askedForAccessibilityThisLaunch, !AXIsProcessTrusted() else { return }
        askedForAccessibilityThisLaunch = true
        requestAccessibility()
    }

    /// Command click: add or remove from the selection.
    func toggleSelect(_ item: ClipItem) {
        if selection.contains(item.id) { selection.remove(item.id) } else { selection.insert(item.id) }
    }

    func clearSelection() {
        selection.removeAll()
    }

    func togglePin(_ item: ClipItem) {
        try? store.setPinned(item.id, !item.pinned)
        reload()
    }

    func move(_ item: ClipItem, to name: String?) {
        try? store.setCollection(item.id, name)
        reload()
    }

    func delete(_ ids: Set<Int64>) {
        try? store.delete(Array(ids))
        selection.subtract(ids)
        reload()
    }

    func deleteSelected() {
        delete(selection)
    }

    func addCollection(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !collections.contains(trimmed) else { return }
        collections.append(trimmed)
        collection = trimmed
    }

    /// Dragging a text-like card into another app gives it the text.
    func dragProvider(for item: ClipItem) -> NSItemProvider {
        guard item.kind != .screenshot, item.kind != .file, item.kind != .folder,
              let payload = try? store.payload(id: item.id) else {
            return NSItemProvider()
        }
        return NSItemProvider(object: NSString(string: String(decoding: payload, as: UTF8.self)))
    }
}
