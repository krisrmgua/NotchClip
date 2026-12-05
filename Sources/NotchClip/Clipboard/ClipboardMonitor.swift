import AppKit
import NotchCore

/// Watches the general pasteboard and stores each new copy. Polling `changeCount` is how macOS clipboard managers do it,
/// and it needs no special permission.
@MainActor
final class ClipboardMonitor {
    private let store: ClipStore
    private let pasteboard = NSPasteboard.general
    private var lastCount: Int
    private var timer: Timer?
    /// Called after a new item is stored, so the UI can reload.
    var onChange: (() -> Void)?

    /// Items larger than this are skipped, so a huge image copy cannot stall the app.
    private let maxPayloadBytes = 30_000_000

    init(store: ClipStore) {
        self.store = store
        self.lastCount = NSPasteboard.general.changeCount
    }

    /// Screenshot files already present when the app starts are not imported.
    private var seenScreenshots: Set<String> = []
    private var pollCount = 0

    func start() {
        seenScreenshots = Set(screenshotFiles().map(\.lastPathComponent))
        timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
    }

    private func screenshotFiles() -> [URL] {
        let folder = NotchSettings.screenshotFolder
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])) ?? []
        return files.filter { $0.pathExtension.lowercased() == "png" }
    }

    /// Imports screenshots saved to the screenshot folder since the last check. Runs about once a second.
    private func scanScreenshots() {
        guard NotchSettings.watchScreenshots else { return }
        for url in screenshotFiles() where !seenScreenshots.contains(url.lastPathComponent) {
            // Skip a file that macOS is still writing: it must be older than half a second and non-empty.
            let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
            let modified = (attrs?[.modificationDate] as? Date) ?? Date()
            let size = (attrs?[.size] as? NSNumber)?.intValue ?? 0
            guard Date().timeIntervalSince(modified) > 0.5, size > 0, size <= maxPayloadBytes else { continue }
            seenScreenshots.insert(url.lastPathComponent)
            guard let png = try? Data(contentsOf: url) else { continue }
            let draft = ClipDraft(kind: .screenshot, preview: "Screenshot", thumbnail: Thumbnail.make(png),
                                  payload: png, sourceName: "Screenshot", sourceBundle: "com.apple.screencapture")
            store(draft)
        }
    }

    private func store(_ draft: ClipDraft) {
        do {
            try self.store.insert(draft)
            try self.store.enforceRetention(maxItems: NotchSettings.retentionCount, olderThan: NotchSettings.retentionCutoff)
            onChange?()
        } catch {
            NSLog("NotchClip: could not store clip: \(error)")
        }
    }

    /// Call right after NotchClip writes to the pasteboard, so its own paste is not stored again.
    func markWritten() {
        lastCount = pasteboard.changeCount
    }

    private func poll() {
        pollCount += 1
        if pollCount % 3 == 0 { scanScreenshots() }
        let count = pasteboard.changeCount
        guard count != lastCount else { return }
        lastCount = count
        capture()
    }

    private func capture() {
        let front = NSWorkspace.shared.frontmostApplication
        let bundle = front?.bundleIdentifier
        if let bundle, NotchSettings.excludedApps.contains(bundle) { return }

        let types = pasteboard.types?.map(\.rawValue) ?? []
        let files = (pasteboard.readObjects(forClasses: [NSURL.self],
                                            options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        let text = pasteboard.string(forType: .string)
        let png = pastedImagePNG()
        if let png, png.count > maxPayloadBytes { return }
        let thumb = png.flatMap { Thumbnail.make($0) }

        guard let draft = ClipClassifier.classify(
            types: types, text: text, fileURLs: files, imagePNG: png, thumbnail: thumb,
            isDirectory: { url in
                var isDir: ObjCBool = false
                return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
            },
            sourceName: front?.localizedName,
            sourceBundle: bundle
        ) else { return }

        store(draft)
    }

    private func pastedImagePNG() -> Data? {
        if let png = pasteboard.data(forType: .png) { return png }
        guard let tiff = pasteboard.data(forType: .tiff), let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}

/// Puts a stored item back on the pasteboard in the form it was copied.
@MainActor
enum PasteboardWriter {
    static func write(kind: ClipKind, payload: Data) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch kind {
        case .screenshot:
            pb.setData(payload, forType: .png)
        case .file, .folder:
            if let s = String(data: payload, encoding: .utf8), let url = URL(string: s) {
                pb.writeObjects([url as NSURL])
            }
        case .text, .link, .email, .color:
            pb.setString(String(decoding: payload, as: UTF8.self), forType: .string)
        }
    }
}

/// Small preview images for the cards.
enum Thumbnail {
    static func make(_ png: Data, maxSide: CGFloat = 240) -> Data? {
        guard let image = NSImage(data: png), image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let target = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        let out = NSImage(size: target)
        out.lockFocus()
        image.draw(in: NSRect(origin: .zero, size: target), from: .zero, operation: .copy, fraction: 1)
        out.unlockFocus()
        guard let tiff = out.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}
