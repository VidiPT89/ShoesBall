import Foundation

/// What is written to disk: the payload plus what is needed to list, check and migrate it.
struct SaveEnvelope<Payload: Codable>: Codable {
    var version: Int
    var kind: String
    var savedAt: Date
    /// Short texts for the list of saves (club, season, date…), readable without the payload.
    var summary: [String: String]
    var payload: Payload
}

/// The envelope without its payload.
struct SaveHeader: Codable, Hashable {
    var version: Int
    var kind: String
    var savedAt: Date
    var summary: [String: String]

    init(version: Int, kind: String, savedAt: Date, summary: [String: String]) {
        self.version = version
        self.kind = kind
        self.savedAt = savedAt
        self.summary = summary
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(Int.self, forKey: .version)
        kind = try c.decode(String.self, forKey: .kind)
        savedAt = try c.decodeIfPresent(Date.self, forKey: .savedAt) ?? Date(timeIntervalSince1970: 0)
        summary = try c.decodeIfPresent([String: String].self, forKey: .summary) ?? [:]
    }
}

struct SlotSummary: Hashable, Identifiable {
    enum State: Hashable {
        case empty
        case ready(SaveHeader)
        /// The file is damaged but the previous save can still be loaded.
        case recoverable(SaveHeader)
        case unreadable
    }

    var kind: String
    var slot: Int
    var state: State

    var id: String { "\(kind)-\(slot)" }
}

enum SaveError: Error, Equatable {
    case invalidSlot
    case unreadable
    case wrongKind(found: String)
    /// Written by a later version of the game.
    case newerVersion(Int)
    case missingMigration(from: Int)
    case nothingToExport
}

enum LoadOutcome<Payload> {
    /// There is no save in this slot.
    case missing
    case loaded(Payload, SaveHeader)
    /// The save was damaged; this is the one before it. The damaged file was set aside, not deleted.
    case recoveredFromBackup(Payload, SaveHeader)
    /// Neither the save nor its backup could be read. Nothing was changed on disk.
    case unreadable(SaveError)

    var payload: Payload? {
        switch self {
        case .loaded(let payload, _), .recoveredFromBackup(let payload, _): return payload
        case .missing, .unreadable: return nil
        }
    }
}

/// Versioned JSON saves in numbered slots, in a directory chosen by the caller.
/// Every write is atomic and keeps the previous save as a backup; a file that cannot be read
/// is renamed, never overwritten or deleted.
struct SaveStore {
    static let slotCount = 3
    static let exportExtension = "shoesball"

    let directory: URL
    let currentVersion: Int
    /// Step `n` turns the payload JSON of version `n` into that of version `n + 1`.
    let migrations: [Int: (Data) throws -> Data]

    init(directory: URL, currentVersion: Int, migrations: [Int: (Data) throws -> Data] = [:]) {
        self.directory = directory
        self.currentVersion = currentVersion
        self.migrations = migrations
    }

    private var files: FileManager { FileManager.default }

    // MARK: Paths

    func url(kind: String, slot: Int) -> URL {
        let safe = String(kind.map { $0.isLetter || $0.isNumber ? $0 : "-" })
        return directory.appendingPathComponent("\(safe)-\(slot).json")
    }

    func backupURL(kind: String, slot: Int) -> URL {
        url(kind: kind, slot: slot).appendingPathExtension("bak")
    }

    /// Moves a file nobody could read out of the way, under the first free `.corrupt-<n>` name.
    @discardableResult
    private func quarantine(_ file: URL) throws -> URL {
        var n = 1
        while files.fileExists(atPath: file.path + ".corrupt-\(n)") { n += 1 }
        let target = URL(fileURLWithPath: file.path + ".corrupt-\(n)")
        try files.moveItem(at: file, to: target)
        return target
    }

    // MARK: Coding

    private func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    private func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }

    func header(of data: Data) -> SaveHeader? {
        try? decoder().decode(SaveHeader.self, from: data)
    }

    func encode<Payload: Codable>(_ payload: Payload, kind: String, summary: [String: String], savedAt: Date) throws -> Data {
        try encoder().encode(SaveEnvelope(version: currentVersion, kind: kind, savedAt: savedAt, summary: summary, payload: payload))
    }

    /// Reads an envelope, bringing an older payload up to the current version first.
    func decode<Payload: Codable>(_ type: Payload.Type, from data: Data, kind: String) throws -> (Payload, SaveHeader) {
        guard let header = header(of: data) else { throw SaveError.unreadable }
        guard header.kind == kind else { throw SaveError.wrongKind(found: header.kind) }
        guard header.version <= currentVersion else { throw SaveError.newerVersion(header.version) }
        do {
            if header.version == currentVersion {
                return (try decoder().decode(SaveEnvelope<Payload>.self, from: data).payload, header)
            }
            let migrated = try migratedPayload(from: data, version: header.version)
            return (try decoder().decode(Payload.self, from: migrated), header)
        } catch let error as SaveError {
            throw error
        } catch {
            throw SaveError.unreadable
        }
    }

    private func migratedPayload(from data: Data, version: Int) throws -> Data {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any], let payload = root["payload"] else {
            throw SaveError.unreadable
        }
        var json = try JSONSerialization.data(withJSONObject: payload, options: [.fragmentsAllowed])
        for step in version..<currentVersion {
            guard let migrate = migrations[step] else { throw SaveError.missingMigration(from: step) }
            json = try migrate(json)
        }
        return json
    }

    // MARK: Saving and loading

    func save<Payload: Codable>(_ payload: Payload, kind: String, slot: Int, summary: [String: String] = [:],
                                savedAt: Date = Date()) throws {
        guard (0..<SaveStore.slotCount).contains(slot) else { throw SaveError.invalidSlot }
        try BackgroundWork.run {
            try write(encode(payload, kind: kind, summary: summary, savedAt: savedAt), kind: kind, slot: slot)
        }
    }

    /// Writes to a temporary file, turns the current save into the backup, then moves the new file in.
    private func write(_ data: Data, kind: String, slot: Int) throws {
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        let main = url(kind: kind, slot: slot)
        let backup = backupURL(kind: kind, slot: slot)
        let temporary = main.appendingPathExtension("tmp")
        try data.write(to: temporary, options: .atomic)
        if files.fileExists(atPath: main.path) {
            let readable = (try? Data(contentsOf: main)).flatMap { header(of: $0) } != nil
            if readable {
                // The old backup has just been superseded by a newer good save.
                if files.fileExists(atPath: backup.path) { try files.removeItem(at: backup) }
                try files.moveItem(at: main, to: backup)
            } else {
                try quarantine(main)
            }
        }
        try files.moveItem(at: temporary, to: main)
    }

    func load<Payload: Codable>(_ type: Payload.Type, kind: String, slot: Int) -> LoadOutcome<Payload> {
        let main = url(kind: kind, slot: slot)
        let backup = backupURL(kind: kind, slot: slot)
        let hasMain = files.fileExists(atPath: main.path)
        let hasBackup = files.fileExists(atPath: backup.path)
        guard hasMain || hasBackup else { return .missing }

        var failure = SaveError.unreadable
        if hasMain {
            do {
                let (payload, header) = try decode(type, from: Data(contentsOf: main), kind: kind)
                return .loaded(payload, header)
            } catch let error as SaveError {
                failure = error
            } catch {
                failure = .unreadable
            }
            // A save from a newer version is intact; falling back to the backup would silently lose progress.
            if case .newerVersion = failure { return .unreadable(failure) }
        }
        guard hasBackup, let data = try? Data(contentsOf: backup),
              let (payload, header) = try? decode(type, from: data, kind: kind) else {
            return .unreadable(failure)
        }
        // The good copy becomes the save again; the damaged file is kept under another name.
        if hasMain { _ = try? quarantine(main) }
        try? files.copyItem(at: backup, to: main)
        return .recoveredFromBackup(payload, header)
    }

    func delete(kind: String, slot: Int) throws {
        for file in [url(kind: kind, slot: slot), backupURL(kind: kind, slot: slot)] where files.fileExists(atPath: file.path) {
            try files.removeItem(at: file)
        }
    }

    // MARK: Listing

    /// One entry per slot, read from the envelope alone.
    func summaries(kind: String) -> [SlotSummary] {
        (0..<SaveStore.slotCount).map { slot in
            let main = url(kind: kind, slot: slot)
            let backup = backupURL(kind: kind, slot: slot)
            let mainHeader = (try? Data(contentsOf: main)).flatMap { header(of: $0) }
            if let mainHeader { return SlotSummary(kind: kind, slot: slot, state: .ready(mainHeader)) }
            let backupHeader = (try? Data(contentsOf: backup)).flatMap { header(of: $0) }
            if let backupHeader { return SlotSummary(kind: kind, slot: slot, state: .recoverable(backupHeader)) }
            let exists = files.fileExists(atPath: main.path) || files.fileExists(atPath: backup.path)
            return SlotSummary(kind: kind, slot: slot, state: exists ? .unreadable : .empty)
        }
    }

    // MARK: Export and import

    /// Copies a save to `<name>.shoesball` in the given folder and returns where it went.
    @discardableResult
    func export(kind: String, slot: Int, to folder: URL, name: String? = nil) throws -> URL {
        let main = url(kind: kind, slot: slot)
        guard let data = try? Data(contentsOf: main), header(of: data) != nil else { throw SaveError.nothingToExport }
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appendingPathComponent(name ?? "\(kind)-\(slot + 1)").appendingPathExtension(SaveStore.exportExtension)
        try data.write(to: target, options: .atomic)
        return target
    }

    /// Checks that an exported file holds a save of this kind that this version can read,
    /// then stores it in the slot. Whatever was there becomes the backup.
    @discardableResult
    func importSave<Payload: Codable>(_ type: Payload.Type, from file: URL, kind: String, slot: Int) throws -> Payload {
        guard (0..<SaveStore.slotCount).contains(slot) else { throw SaveError.invalidSlot }
        guard let data = try? Data(contentsOf: file) else { throw SaveError.unreadable }
        let (payload, header) = try decode(type, from: data, kind: kind)
        // Stored at the current version, so that an old export is migrated once and for all.
        try write(encode(payload, kind: kind, summary: header.summary, savedAt: header.savedAt), kind: kind, slot: slot)
        return payload
    }
}

/// Helpers for writing migration steps.
enum SaveMigration {
    /// A step that edits the payload's top-level JSON object.
    static func object(_ change: @escaping (inout [String: Any]) throws -> Void) -> (Data) throws -> Data {
        { data in
            guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw SaveError.unreadable }
            try change(&object)
            return try JSONSerialization.data(withJSONObject: object)
        }
    }
}
