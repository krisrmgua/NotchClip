import AppKit
import NotchCore
import SwiftUI

/// One clipboard item: preview, time, kind badge and the app it was copied from.
struct ClipCard: View {
    let item: ClipItem
    @ObservedObject var model: AppModel

    private var selected: Bool { model.selection.contains(item.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            preview
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(relativeTime)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    if let name = item.sourceName {
                        HStack(spacing: 4) {
                            SourceIcon(bundleID: item.sourceBundle)
                            Text(name)
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                    }
                }
                Spacer()
                badge
            }
        }
        .padding(12)
        .frame(width: 176, height: 168)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(white: 0.11))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(selected ? Color.accentColor : Color.white.opacity(0.06), lineWidth: selected ? 2 : 1)
        )
        .overlay(alignment: .topTrailing) {
            if item.pinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(10)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onTapGesture {
            if NSEvent.modifierFlags.contains(.command) {
                model.toggleSelect(item)
            } else {
                model.paste(item)
            }
        }
        .onDrag { model.dragProvider(for: item) }
        .contextMenu {
            Button(item.pinned ? "Unpin" : "Pin") { model.togglePin(item) }
            Menu("Move to") {
                ForEach(model.collections, id: \.self) { name in
                    Button(name) { model.move(item, to: name) }
                }
                if item.collection != nil {
                    Divider()
                    Button("Remove from collection") { model.move(item, to: nil) }
                }
            }
            Divider()
            Button("Delete", role: .destructive) { model.delete([item.id]) }
        }
    }

    @ViewBuilder
    private var preview: some View {
        switch item.kind {
        case .screenshot:
            if let data = item.thumbnail, let image = NSImage(data: data) {
                // Color.clear takes the card's size, and the image is fitted inside it and clipped,
                // so a tall or wide screenshot cannot spill over neighbouring cards.
                Color.clear
                    .overlay {
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFill()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                Image(systemName: "photo").font(.title).foregroundStyle(.secondary)
            }
        case .color:
            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(swatch)
                    .frame(height: 70)
                Text(item.preview)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
        case .file, .folder:
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: item.kind == .folder ? "folder.fill" : "doc.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(Color(red: 0.15, green: 0.6, blue: 0.95))
                Text(item.preview)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(2)
            }
        case .link:
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "link")
                    .font(.system(size: 20))
                    .foregroundStyle(Color(red: 0.13, green: 0.77, blue: 0.37))
                Text(item.preview)
                    .font(.system(size: 13))
                    .foregroundStyle(.white)
                    .lineLimit(3)
            }
        case .text, .email:
            Text(item.preview)
                .font(.system(size: 13))
                .foregroundStyle(.white)
                .lineLimit(5)
                .multilineTextAlignment(.leading)
        }
    }

    private var badge: some View {
        Image(systemName: badgeSymbol)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 24, height: 24)
            .background(Circle().fill(badgeColor))
    }

    private var badgeSymbol: String {
        switch item.kind {
        case .screenshot: return "photo"
        case .link: return "link"
        case .file, .folder: return "folder.fill"
        case .email: return "envelope"
        case .color: return "paintpalette"
        case .text: return "text.alignleft"
        }
    }

    private var badgeColor: Color { item.kind.tint }

    private var swatch: Color {
        let hex = item.preview.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard item.preview.hasPrefix("#"), [3, 6].contains(hex.count), let value = UInt32(hex, radix: 16) else {
            return Color(white: 0.3)
        }
        let full = hex.count == 3 ? hex.map { "\($0)\($0)" }.joined() : hex
        let v = UInt32(full, radix: 16) ?? value
        return Color(
            red: Double((v >> 16) & 0xFF) / 255,
            green: Double((v >> 8) & 0xFF) / 255,
            blue: Double(v & 0xFF) / 255
        )
    }

    private var relativeTime: String {
        RelativeFormatter.shared.localizedString(for: item.createdAt, relativeTo: Date())
    }
}

/// The icon of the app a copy came from, looked up once per bundle ID.
struct SourceIcon: View {
    let bundleID: String?

    var body: some View {
        if let image = SourceIconCache.icon(for: bundleID) {
            Image(nsImage: image)
                .resizable()
                .frame(width: 12, height: 12)
        }
    }
}

@MainActor
enum SourceIconCache {
    private static var cache: [String: NSImage] = [:]

    static func icon(for bundleID: String?) -> NSImage? {
        guard let bundleID, !bundleID.isEmpty else { return nil }
        if let cached = cache[bundleID] { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        cache[bundleID] = image
        return image
    }
}

enum RelativeFormatter {
    @MainActor static let shared: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()
}
