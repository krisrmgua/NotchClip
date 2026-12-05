import Foundation

/// What a clipboard item is. The filter chips in the notch map onto these.
public enum ClipKind: String, CaseIterable, Codable, Sendable {
    case text
    case screenshot
    case link
    case file
    case folder
    case email
    case color

    public var label: String {
        switch self {
        case .text: return "Text"
        case .screenshot: return "Screenshots"
        case .link: return "Links"
        case .file, .folder: return "Files"
        case .email: return "Email"
        case .color: return "Colors"
        }
    }

    /// Files and folders share the Files chip.
    public var chip: ClipKind {
        self == .folder ? .file : self
    }
}

/// One history entry as the UI sees it. The preview and thumbnail are decrypted; the full payload is loaded on paste.
public struct ClipItem: Identifiable, Equatable, Sendable {
    public let id: Int64
    public let kind: ClipKind
    public let preview: String
    public let thumbnail: Data?
    public let sourceName: String?
    public let sourceBundle: String?
    public let createdAt: Date
    public let usedAt: Date
    public let pinned: Bool
    public let collection: String?

    public init(
        id: Int64, kind: ClipKind, preview: String, thumbnail: Data?, sourceName: String?,
        sourceBundle: String?, createdAt: Date, usedAt: Date, pinned: Bool, collection: String?
    ) {
        self.id = id
        self.kind = kind
        self.preview = preview
        self.thumbnail = thumbnail
        self.sourceName = sourceName
        self.sourceBundle = sourceBundle
        self.createdAt = createdAt
        self.usedAt = usedAt
        self.pinned = pinned
        self.collection = collection
    }
}

/// A clipboard item ready to be stored.
public struct ClipDraft: Equatable, Sendable {
    public let kind: ClipKind
    public let preview: String
    public let thumbnail: Data?
    public let payload: Data
    public let sourceName: String?
    public let sourceBundle: String?

    public init(
        kind: ClipKind, preview: String, thumbnail: Data?, payload: Data,
        sourceName: String? = nil, sourceBundle: String? = nil
    ) {
        self.kind = kind
        self.preview = preview
        self.thumbnail = thumbnail
        self.payload = payload
        self.sourceName = sourceName
        self.sourceBundle = sourceBundle
    }

    /// Identical content gets the same hash, so copying the same thing twice moves it to the top instead of duplicating it.
    public var hash: String { ClipHasher.hash(kind: kind, payload: payload) }
}
