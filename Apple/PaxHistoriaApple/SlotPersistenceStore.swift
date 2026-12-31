import Foundation

/// Shared, slot-aware atomic file persistence with primary/backup rotation and
/// automatic backup fallback recovery. Used across simulation modes so save
/// durability rules live in one place.
struct SlotPersistenceStore<State: Codable & Sendable>: Sendable {
    let primaryFileName: String
    let backupFileName: String

    static func slotFileName(_ base: String, slot: Int) -> String {
        let clamped = max(1, min(3, slot))
        return clamped <= 1 ? base : base.replacingOccurrences(of: ".json", with: "-slot\(clamped).json")
    }

    func primaryURL(slot: Int, directory: URL) -> URL {
        directory.appendingPathComponent(Self.slotFileName(primaryFileName, slot: slot))
    }

    func backupURL(slot: Int, directory: URL) -> URL {
        directory.appendingPathComponent(Self.slotFileName(backupFileName, slot: slot))
    }

    /// Writes `state` atomically, rotating any prior valid primary file into
    /// the backup path before replacing primary so crashes always leave a
    /// decodable file on disk.
    @discardableResult
    func save(_ state: State, slot: Int, directory: URL) -> Data? {
        let encoder = JSONEncoder()
        guard let encoded = try? encoder.encode(state) else {
            return nil
        }
        let primaryTarget = primaryURL(slot: slot, directory: directory)
        let backupTarget = backupURL(slot: slot, directory: directory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let previous = try? Data(contentsOf: primaryTarget) {
            try? previous.write(to: backupTarget, options: [.atomic])
        }
        do {
            try encoded.write(to: primaryTarget, options: [.atomic])
            return encoded
        } catch {
            return nil
        }
    }

    /// Loads `state` from primary, falling back to the rotated backup if the
    /// primary file is missing or corrupted.
    func load(slot: Int, directory: URL) -> State? {
        let decoder = JSONDecoder()
        let primary = primaryURL(slot: slot, directory: directory)
        if let data = try? Data(contentsOf: primary),
           let decoded = try? decoder.decode(State.self, from: data)
        {
            return decoded
        }
        let backup = backupURL(slot: slot, directory: directory)
        if let data = try? Data(contentsOf: backup),
           let decoded = try? decoder.decode(State.self, from: data)
        {
            return decoded
        }
        return nil
    }

    func hasSave(slot: Int, directory: URL) -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: primaryURL(slot: slot, directory: directory).path) ||
            fm.fileExists(atPath: backupURL(slot: slot, directory: directory).path)
    }

    func delete(slot: Int, directory: URL) {
        try? FileManager.default.removeItem(at: primaryURL(slot: slot, directory: directory))
        try? FileManager.default.removeItem(at: backupURL(slot: slot, directory: directory))
    }
}
