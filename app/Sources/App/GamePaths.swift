import Foundation

/// Where the app finds the player's game files and keeps its own.
///
/// The game folder (the installed game's folder with data.xp3 and the other
/// archives) is copied into the app's Documents: with Finder's file sharing,
/// the Files app, or the import in the launcher. Saves live in Application
/// Support, and so does the folder the game is laid out in for the engine.
enum GamePaths {
    static let fileManager = FileManager.default

    static var documents: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var applicationSupport: URL {
        let url = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Saves and the game's settings.
    static var saves: URL {
        let url = applicationSupport.appendingPathComponent("Saves", isDirectory: true)
        try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Auto save and continue (docs/AUTOSAVE.md): the player's switch, on unless
    /// turned off, how many lines are read between two saves (1: every page
    /// is saved, and a save of this game holds the page that is being read),
    /// and the save itself, which the game writes into a slot of its own.
    static let keepsPlaceKey = "keepsPlace"
    static var keepsPlace: Bool { UserDefaults.standard.object(forKey: keepsPlaceKey) as? Bool ?? true }
    static let autosaveLines: Int32 = 1
    static var autosave: URL { saves.appendingPathComponent("data1200.ksd") }
    static var hasAutosave: Bool { fileManager.fileExists(atPath: autosave.path) }
    /// When the place was saved last.
    static var autosaveDate: Date? {
        (try? fileManager.attributesOfItem(atPath: autosave.path))?[.modificationDate] as? Date
    }

    /// A save at every choice (docs/AUTOSAVE.md): the player's switch, on unless
    /// turned off. The saves are the game's own, on its Save and Load screens.
    static let savesChoicesKey = "choiceSaves"
    static var savesChoices: Bool { UserDefaults.standard.object(forKey: savesChoicesKey) as? Bool ?? true }

    /// The folder the engine is given: links to the archives, the saves and the
    /// hook. Made anew at every start of the game.
    static var work: URL {
        applicationSupport.appendingPathComponent("Game", isDirectory: true)
    }

    /// The archives the Japanese game is made of. Without one of them the game
    /// does not run.
    static let neededArchives = ["data", "patch", "bgimage", "fgimage", "image", "etc", "rule", "sound", "bgm",
                                 "voice", "video"].map { $0 + ".xp3" }

    /// The patch's first set of high-resolution pictures (1280x960), 1.6 GB. The
    /// game runs without it; with it, and the player's word, it shows them.
    static let hdArchive = "patch_hd.xp3"

    /// Whether a file of the game folder is one the app uses: the archives,
    /// without the two English ones (this is the Japanese game), without the
    /// larger sets of high-resolution pictures, and without the newer opening
    /// films, which the engine cannot show yet.
    static func isUsed(_ name: String) -> Bool {
        let lower = name.lowercased()
        guard lower.hasSuffix(".xp3") else { return false }
        if lower.hasPrefix("patch_hd") { return lower == hdArchive }
        return !lower.hasPrefix("patch_lang_") && lower != "patch_op.xp3"
    }

    /// Whether a game folder has the high-resolution pictures.
    static func hasHD(in folder: URL) -> Bool {
        names(in: folder).contains(hdArchive)
    }

    /// The player's choice for them: on unless turned off.
    static var wantsHD: Bool {
        get { UserDefaults.standard.object(forKey: "hdPictures") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "hdPictures") }
    }

    /// The folder holding data.xp3, searched a few levels deep.
    static func findGameFolder() -> URL? {
        search(documents, depth: 3, where: { hasFile($0, named: "data.xp3") })
    }

    /// The needed archives a game folder lacks.
    static func missingArchives(in folder: URL) -> [String] {
        let there = names(in: folder)
        return neededArchives.filter { !there.contains($0) }
    }

    private static func search(_ dir: URL, depth: Int, where match: (URL) -> Bool) -> URL? {
        if match(dir) { return dir }
        guard depth > 0, let items = try? fileManager.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else { return nil }
        for item in items.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDir, let found = search(item, depth: depth - 1, where: match) { return found }
        }
        return nil
    }

    private static func names(in dir: URL) -> [String] {
        ((try? fileManager.contentsOfDirectory(atPath: dir.path)) ?? []).map { $0.lowercased() }
    }

    private static func hasFile(_ dir: URL, named name: String) -> Bool {
        names(in: dir).contains(name)
    }
}
