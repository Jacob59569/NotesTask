import Foundation
import CryptoKit
import NotesTaskCore

/// Stores resume files inside the app's folder. Each file is named by the SHA-256
/// of its content, so adding the same file twice never stores a second copy.
struct ResumeStorage: Sendable {
    let dir: URL

    struct Imported {
        var fileName: String
        var byteSize: Int64
    }

    func importFile(at source: URL) throws -> Imported {
        let accessing = source.startAccessingSecurityScopedResource()
        defer { if accessing { source.stopAccessingSecurityScopedResource() } }

        let content = try Data(contentsOf: source)
        let hash = SHA256.hash(data: content).map { String(format: "%02x", $0) }.joined()
        let ext = source.pathExtension.lowercased()
        let fileName = ext.isEmpty ? hash : "\(hash).\(ext)"
        let target = dir.appendingPathComponent(fileName)

        if !FileManager.default.fileExists(atPath: target.path) {
            try content.write(to: target, options: .atomic)
        }
        return Imported(fileName: fileName, byteSize: Int64(content.count))
    }

    func url(for resume: Resume) -> URL {
        dir.appendingPathComponent(resume.fileName)
    }

    func deleteFile(named fileName: String) {
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(fileName))
    }
}
