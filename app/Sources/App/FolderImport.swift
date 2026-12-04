import Foundation

/// Copies the game's archives out of a folder picked in the Files app. Only
/// what the app uses is copied (GamePaths.isUsed): the whole patched game is
/// 20 GB, the Japanese game 5. The copy is published only once it is whole;
/// an installation that is there already remains untouched.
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
        let names = try fm.contentsOfDirectory(atPath: source.path).filter(GamePaths.isUsed).sorted()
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
        let sizes = names.map { name -> Int64 in
            let values = try? source.appendingPathComponent(name).resourceValues(forKeys: [.fileSizeKey])
            return Int64(values?.fileSize ?? 0)
        }
        let total = max(sizes.reduce(0, +), 1)
        var done: Int64 = 0
        for (index, name) in names.enumerated() {
            progress(name, Double(done) / Double(total))
            try fm.copyItem(at: source.appendingPathComponent(name), to: staging.appendingPathComponent(name.lowercased()))
            done += sizes[index]
        }
        progress("", 1)
        try fm.moveItem(at: staging, to: target)
    }
}
