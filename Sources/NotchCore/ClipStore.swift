import Foundation
import SQLite3

public enum StoreError: Error {
    case open(String)
    case sql(String)
}

/// SQLite history. Previews, thumbnails and payloads are encrypted with the vault before they are written.
/// Only kind, hash, timestamps and pin state are readable, so sorting and filtering stay fast.
/// Source app and collection names are encrypted too.
public final class ClipStore {
    private var db: OpaquePointer?
    private let vault: Vault

    public init(path: String, vault: Vault) throws {
        self.vault = vault
        let dir = (path as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        guard sqlite3_open(path, &db) == SQLITE_OK else {
            throw StoreError.open(String(cString: sqlite3_errmsg(db)))
        }
        // Owner-only, so other accounts on this Mac cannot read even the encrypted file.
        chmod(path, 0o600)
        try exec("""
            CREATE TABLE IF NOT EXISTS clips (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                kind TEXT NOT NULL,
                hash TEXT NOT NULL UNIQUE,
                preview BLOB NOT NULL,
                thumb BLOB,
                payload BLOB NOT NULL,
                source_name TEXT,
                source_bundle TEXT,
                created REAL NOT NULL,
                used REAL NOT NULL,
                pinned INTEGER NOT NULL DEFAULT 0,
                collection TEXT
            );
            CREATE INDEX IF NOT EXISTS clips_used ON clips(used);
            """)
    }

    deinit {
        sqlite3_close(db)
    }

    /// Stores a draft. If the same content is already here, it moves to the top instead of being stored twice.
    @discardableResult
    public func insert(_ draft: ClipDraft, now: Date = Date()) throws -> Int64 {
        let hash = draft.hash
        if let existing = try idForHash(hash) {
            try run("UPDATE clips SET used = ?, source_name = ?, source_bundle = ? WHERE id = ?",
                    [.double(now.timeIntervalSince1970), .blobOptional(try sealText(draft.sourceName)),
                     .blobOptional(try sealText(draft.sourceBundle)), .int(existing)])
            return existing
        }
        let preview = try vault.seal(Data(draft.preview.utf8))
        let thumb = try draft.thumbnail.map { try vault.seal($0) }
        let payload = try vault.seal(draft.payload)
        let sourceName = try sealText(draft.sourceName)
        let sourceBundle = try sealText(draft.sourceBundle)
        try run("""
            INSERT INTO clips (kind, hash, preview, thumb, payload, source_name, source_bundle, created, used)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            [.text(draft.kind.rawValue), .text(hash), .blob(preview), .blobOptional(thumb), .blob(payload),
             .blobOptional(sourceName), .blobOptional(sourceBundle), .double(now.timeIntervalSince1970), .double(now.timeIntervalSince1970)])
        return sqlite3_last_insert_rowid(db)
    }

    /// Items newest-used first, pinned first. Search runs over the decrypted previews in memory.
    public func items(kind: ClipKind? = nil, collection: String? = nil, query: String = "", limit: Int = 1000) throws -> [ClipItem] {
        var result: [ClipItem] = []
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        try rows("""
            SELECT id, kind, preview, thumb, source_name, source_bundle, created, used, pinned, collection
            FROM clips ORDER BY pinned DESC, used DESC LIMIT ?
            """, [.int(Int64(limit))]) { stmt in
            guard let kind = ClipKind(rawValue: text(stmt, 1) ?? "") else { return }
            let item = ClipItem(
                id: sqlite3_column_int64(stmt, 0),
                kind: kind,
                preview: try decryptText(stmt, column: 2),
                thumbnail: try decryptBlob(stmt, column: 3),
                sourceName: try decryptText(stmt, column: 4, optional: true),
                sourceBundle: try decryptText(stmt, column: 5, optional: true),
                createdAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 6)),
                usedAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 7)),
                pinned: sqlite3_column_int(stmt, 8) != 0,
                collection: try decryptText(stmt, column: 9, optional: true)
            )
            result.append(item)
        }
        return result.filter { item in
            if let kind, item.kind.chip != kind.chip { return false }
            if let collection, item.collection != collection { return false }
            if !needle.isEmpty, !item.preview.lowercased().contains(needle) { return false }
            return true
        }
    }

    /// The full payload, for copying back to the clipboard.
    public func payload(id: Int64) throws -> Data? {
        var out: Data?
        try rows("SELECT payload FROM clips WHERE id = ?", [.int(id)]) { stmt in
            out = try decryptBlob(stmt, column: 0)
        }
        return out
    }

    /// Marks an item as just used, so it moves to the top.
    public func touch(_ id: Int64, now: Date = Date()) throws {
        try run("UPDATE clips SET used = ? WHERE id = ?", [.double(now.timeIntervalSince1970), .int(id)])
    }

    public func setPinned(_ id: Int64, _ pinned: Bool) throws {
        try run("UPDATE clips SET pinned = ? WHERE id = ?", [.int(pinned ? 1 : 0), .int(id)])
    }

    public func setCollection(_ id: Int64, _ collection: String?) throws {
        try run("UPDATE clips SET collection = ? WHERE id = ?", [.blobOptional(try collection.map { try vault.seal(Data($0.utf8)) }), .int(id)])
    }

    public func delete(_ ids: [Int64]) throws {
        for id in ids {
            try run("DELETE FROM clips WHERE id = ?", [.int(id)])
        }
    }

    /// Removes everything except pinned items.
    public func clearUnpinned() throws {
        try exec("DELETE FROM clips WHERE pinned = 0")
    }

    /// Keeps the newest `maxItems` unpinned items and drops older ones. Pinned items are never removed.
    public func enforceRetention(maxItems: Int, olderThan cutoff: Date? = nil) throws {
        try run("""
            DELETE FROM clips WHERE pinned = 0 AND id NOT IN (
                SELECT id FROM clips WHERE pinned = 0 ORDER BY used DESC LIMIT ?)
            """, [.int(Int64(maxItems))])
        if let cutoff {
            try run("DELETE FROM clips WHERE pinned = 0 AND used < ?", [.double(cutoff.timeIntervalSince1970)])
        }
    }

    public func count() throws -> Int {
        var n = 0
        try rows("SELECT COUNT(*) FROM clips", []) { stmt in n = Int(sqlite3_column_int(stmt, 0)) }
        return n
    }

    // MARK: - Helpers

    private enum Value {
        case text(String?)
        case int(Int64)
        case double(Double)
        case blob(Data)
        case blobOptional(Data?)
    }

    private func idForHash(_ hash: String) throws -> Int64? {
        var found: Int64?
        try rows("SELECT id FROM clips WHERE hash = ?", [.text(hash)]) { stmt in
            found = sqlite3_column_int64(stmt, 0)
        }
        return found
    }

    private func exec(_ sql: String) throws {
        var err: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(db, sql, nil, nil, &err) == SQLITE_OK else {
            let message = err.map { String(cString: $0) } ?? "exec failed"
            sqlite3_free(err)
            throw StoreError.sql(message)
        }
    }

    private func run(_ sql: String, _ values: [Value]) throws {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw StoreError.sql(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }
        try bind(stmt, values)
        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw StoreError.sql(String(cString: sqlite3_errmsg(db)))
        }
    }

    private func rows(_ sql: String, _ values: [Value], _ each: (OpaquePointer?) throws -> Void) throws {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw StoreError.sql(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }
        try bind(stmt, values)
        while sqlite3_step(stmt) == SQLITE_ROW {
            try each(stmt)
        }
    }

    private func bind(_ stmt: OpaquePointer?, _ values: [Value]) throws {
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (i, value) in values.enumerated() {
            let idx = Int32(i + 1)
            switch value {
            case .text(let s):
                if let s { sqlite3_bind_text(stmt, idx, s, -1, transient) } else { sqlite3_bind_null(stmt, idx) }
            case .int(let n):
                sqlite3_bind_int64(stmt, idx, n)
            case .double(let d):
                sqlite3_bind_double(stmt, idx, d)
            case .blob(let data):
                data.withUnsafeBytes { raw in
                    _ = sqlite3_bind_blob(stmt, idx, raw.baseAddress, Int32(data.count), transient)
                }
            case .blobOptional(let data):
                if let data {
                    data.withUnsafeBytes { raw in
                        _ = sqlite3_bind_blob(stmt, idx, raw.baseAddress, Int32(data.count), transient)
                    }
                } else {
                    sqlite3_bind_null(stmt, idx)
                }
            }
        }
    }

    private func text(_ stmt: OpaquePointer?, _ column: Int32) -> String? {
        guard let c = sqlite3_column_text(stmt, column) else { return nil }
        return String(cString: c)
    }

    private func decryptBlob(_ stmt: OpaquePointer?, column: Int32) throws -> Data? {
        guard sqlite3_column_type(stmt, column) != SQLITE_NULL,
              let raw = sqlite3_column_blob(stmt, column) else { return nil }
        let count = Int(sqlite3_column_bytes(stmt, column))
        return try vault.open(Data(bytes: raw, count: count))
    }

    private func decryptText(_ stmt: OpaquePointer?, column: Int32) throws -> String {
        let data = try decryptBlob(stmt, column: column) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    private func decryptText(_ stmt: OpaquePointer?, column: Int32, optional: Bool) throws -> String? {
        guard let data = try decryptBlob(stmt, column: column) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    private func sealText(_ text: String?) throws -> Data? {
        try text.map { try vault.seal(Data($0.utf8)) }
    }
}
