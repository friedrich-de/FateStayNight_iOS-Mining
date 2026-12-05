import Foundation

/// Copies the game's archives out of a folder picked in the Files app (on the
/// device or in iCloud Drive). Only what the app uses is copied
/// (GamePaths.isUsed): the whole patched game is 20 GB, the Japanese game 5.
/// The copy is published only once it is whole; an installation that is there
/// already remains untouched.
enum FolderImport {
    enum ImportError: LocalizedError {
        case alreadyExists
        case noGame

        var errorDescription: String? {
            switch self {
            case .alreadyExists:
                return "A folder with this name is already there. Rename the new folder in the Files app first, then import it."
            case .noGame:
                return "There is no data.xp3 in the chosen folder. Choose the folder of the installed game, the one with data.xp3, patch.xp3 and voice.xp3."
            }
        }
    }

    /// `progress` is told the file being copied and how far the whole copy is (0...1).
    static func copy(_ source: URL, into documents: URL, progress: @escaping (String, Double) -> Void) throws {
        let fm = FileManager.default
        let target = documents.appendingPathComponent(source.lastPathComponent, isDirectory: true)
        if source.resolvingSymlinksInPath().standardizedFileURL == target.resolvingSymlinksInPath().standardizedFileURL {
            return
        }
        var names: [String] = []
        try coordinated(source) { folder in names = try usedNames(in: folder) }
        guard names.contains(where: { $0.lowercased() == "data.xp3" }) else { throw ImportError.noGame }
        guard !fm.fileExists(atPath: target.path) else { throw ImportError.alreadyExists }
        let staging = documents.appendingPathComponent(".import-\(UUID().uuidString)", isDirectory: true)
        defer {
            if fm.fileExists(atPath: staging.path) {
                do { try fm.removeItem(at: staging) }
                catch { NSLog("Import staging cleanup failed: %@", error.localizedDescription) }
            }
        }
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        var sizes = names.map { name -> Int64 in
            let values = try? source.appendingPathComponent(name).resourceValues(forKeys: [.fileSizeKey])
            return Int64(values?.fileSize ?? 0)
        }
        // A file that is not on the device yet may not tell its size: then every file counts the same.
        if sizes.contains(0) { sizes = sizes.map { _ in 1 } }
        let total = max(sizes.reduce(0, +), 1)
        var done: Int64 = 0
        for (index, name) in names.enumerated() {
            progress(name, Double(done) / Double(total))
            try copyCoordinated(source.appendingPathComponent(name), to: staging.appendingPathComponent(name.lowercased()))
            done += sizes[index]
        }
        progress("", 1)
        try fm.moveItem(at: staging, to: target)
    }

    /// The names of a folder's files that the app uses. A file iCloud Drive has not fetched yet
    /// can be listed as a placeholder (".voice.xp3.icloud"): it counts under its own name, and
    /// the copy fetches it.
    static func usedNames(in folder: URL) throws -> [String] {
        var names = Set<String>()
        for listed in try FileManager.default.contentsOfDirectory(atPath: folder.path) {
            var name = listed
            if name.hasPrefix("."), name.hasSuffix(".icloud") {
                name = String(name.dropFirst().dropLast(".icloud".count))
            }
            if GamePaths.isUsed(name) { names.insert(name) }
        }
        return names.sorted()
    }

    /// One file, read the way a file provider wants it: a file in iCloud Drive that is not on
    /// the device yet is fetched first, and the copy waits for it.
    private static func copyCoordinated(_ file: URL, to target: URL) throws {
        try coordinated(file) { readable in try FileManager.default.copyItem(at: readable, to: target) }
    }

    /// Reads a file or folder under a file coordinator.
    private static func coordinated(_ item: URL, _ read: (URL) throws -> Void) throws {
        var coordination: NSError?
        var reading: Error?
        NSFileCoordinator().coordinate(readingItemAt: item, options: .withoutChanges, error: &coordination) { readable in
            do { try read(readable) }
            catch { reading = error }
        }
        if let coordination { throw coordination }
        if let reading { throw reading }
    }
}
