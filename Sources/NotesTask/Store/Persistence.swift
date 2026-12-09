import Foundation
import NotesTaskCore

/// Reads and writes `~/Library/Application Support/NotesTask/`:
///
///     data.json           cards and the resume list
///     resumes/            resume files, named by a hash of their content
///     backups/            one copy of data.json per day, the last 7 kept
struct Persistence: Sendable {
    let root: URL
    static let backupsToKeep = 7

    var dataURL: URL { root.appendingPathComponent("data.json") }
    var resumesDir: URL { root.appendingPathComponent("resumes", isDirectory: true) }
    var backupsDir: URL { root.appendingPathComponent("backups", isDirectory: true) }

    static func standard() -> Persistence {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return Persistence(root: support.appendingPathComponent("NotesTask", isDirectory: true))
    }

    struct LoadResult {
        var data: LibraryData
        /// Set when data.json was unreadable and something else was loaded instead.
        var warning: String?
    }

    func prepare() throws {
        let fm = FileManager.default
        for dir in [root, resumesDir, backupsDir] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    /// Loads data.json. A damaged file is never overwritten: it is moved aside and
    /// the newest readable backup is used instead.
    func load() -> LoadResult {
        let fm = FileManager.default
        guard fm.fileExists(atPath: dataURL.path) else { return LoadResult(data: LibraryData()) }
        do {
            return LoadResult(data: try Self.decode(Data(contentsOf: dataURL)))
        } catch {
            let stamp = Int(Date().timeIntervalSince1970)
            let broken = root.appendingPathComponent("data.broken-\(stamp).json")
            try? fm.moveItem(at: dataURL, to: broken)
            for backup in backupFiles().reversed() {
                if let data = try? Self.decode(Data(contentsOf: backup)) {
                    return LoadResult(data: data, warning: "Your data file could not be read, so NotesTask restored the backup \(backup.lastPathComponent). The damaged file was kept as \(broken.lastPathComponent).")
                }
            }
            return LoadResult(data: LibraryData(), warning: "Your data file could not be read and no backup was found. The damaged file was kept as \(broken.lastPathComponent).")
        }
    }

    /// Atomic write: the old file stays intact until the new one is complete.
    func save(_ data: LibraryData) throws {
        try Self.encode(data).write(to: dataURL, options: .atomic)
    }

    /// Copies data.json to backups/data-YYYY-MM-DD.json once a day and keeps the last 7.
    func backupIfNeeded(now: Date = Date()) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: dataURL.path) else { return }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        let today = backupsDir.appendingPathComponent("data-\(f.string(from: now)).json")
        guard !fm.fileExists(atPath: today.path) else { return }
        try? fm.copyItem(at: dataURL, to: today)

        let all = backupFiles()
        for old in all.dropLast(Self.backupsToKeep) {
            try? fm.removeItem(at: old)
        }
    }

    /// Backups, oldest first (the date in the name sorts correctly).
    private func backupFiles() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: backupsDir, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.lastPathComponent.hasPrefix("data-") && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func encode(_ data: LibraryData) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(data)
    }

    static func decode(_ data: Data) throws -> LibraryData {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(LibraryData.self, from: data)
    }
}
