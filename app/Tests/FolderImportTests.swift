import Foundation

// Checks of the import from the Files app (FolderImport, GamePaths), without the app and
// without game files:
//
//   xcrun swiftc -parse-as-library app/Sources/App/GamePaths.swift app/Sources/App/FolderImport.swift \
//       app/Tests/FolderImportTests.swift -o build/folder-import-tests && build/folder-import-tests
@main
struct FolderImportTests {
    static var failures = 0
    static var checks = 0

    static func check(_ ok: Bool, _ what: String) {
        checks += 1
        if !ok {
            failures += 1
            print("FAIL: \(what)")
        }
    }

    static func names(_ folder: URL) -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
    }

    static func main() {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("fsn-import-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        let source = root.appendingPathComponent("picked/Fate Game", isDirectory: true)
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        try! fm.createDirectory(at: source, withIntermediateDirectories: true)
        try! fm.createDirectory(at: documents, withIntermediateDirectories: true)
        // A game folder as the patch's installer leaves it, in small: what the app uses, what it
        // leaves out, and files that are no archives.
        let files = ["data.xp3", "patch.xp3", "Voice.XP3", "patch_vita_ost.xp3", "patch_h.xp3",
                     "patch_lang_english.xp3", "patch_lang_english-retrans.xp3", "patch_hd.xp3", "patch_hd_1600.xp3",
                     "patch_op.xp3", "Fate.exe", "README-patch.html"]
        for (index, name) in files.enumerated() {
            try! Data(repeating: UInt8(index), count: 100 + index).write(to: source.appendingPathComponent(name))
        }

        var told: [String] = []
        var last = -1.0
        var rising = true
        do {
            try FolderImport.copy(source, into: documents) { name, fraction in
                if !name.isEmpty { told.append(name) }
                if fraction < last { rising = false }
                last = fraction
            }
        } catch {
            check(false, "the folder is imported: \(error.localizedDescription)")
        }
        let target = documents.appendingPathComponent("Fate Game", isDirectory: true)
        check(names(target) == ["data.xp3", "patch.xp3", "voice.xp3", "patch_vita_ost.xp3", "patch_h.xp3", "patch_hd.xp3"],
              "the archives the app uses are copied, in small letters, and nothing else: \(names(target).sorted())")
        check((try? Data(contentsOf: target.appendingPathComponent("voice.xp3")))?.count == 102, "a file arrives whole")
        check(told.count == 6 && rising && last == 1, "the progress names every file and ends at the whole: \(told) \(last)")
        check(names(documents) == ["Fate Game"], "nothing of the staging is left: \(names(documents).sorted())")
        check(GamePaths.isUsed("bgimage.xp3") && !GamePaths.isUsed("PATCH_LANG_ENGLISH.XP3") && !GamePaths.isUsed("patch_hd_2400.xp3")
                  && GamePaths.isUsed("Patch_HD.xp3") && !GamePaths.isUsed("patch_op.xp3") && !GamePaths.isUsed("Fate.exe"),
              "the English archives, the larger HD picture sets and the newer films are not used; the first HD set is")
        check(GamePaths.missingArchives(in: target).sorted() == ["bgimage.xp3", "bgm.xp3", "etc.xp3", "fgimage.xp3", "image.xp3",
                                                                "rule.xp3", "sound.xp3", "video.xp3"],
              "a folder that lacks archives names them: \(GamePaths.missingArchives(in: target))")

        // The same folder again: the installation that is there stays untouched.
        do {
            try FolderImport.copy(source, into: documents) { _, _ in }
            check(false, "a second folder of the same name is refused")
        } catch FolderImport.ImportError.alreadyExists {
            check(names(target).count == 6, "and the first stays as it is")
        } catch {
            check(false, "a second folder of the same name is refused for its name: \(error)")
        }

        // A folder that is not the game.
        let other = root.appendingPathComponent("picked/Photos", isDirectory: true)
        try! fm.createDirectory(at: other, withIntermediateDirectories: true)
        try! Data([1, 2, 3]).write(to: other.appendingPathComponent("patch.xp3"))
        do {
            try FolderImport.copy(other, into: documents) { _, _ in }
            check(false, "a folder without data.xp3 is refused")
        } catch FolderImport.ImportError.noGame {
            check(names(documents) == ["Fate Game"], "and leaves nothing behind")
        } catch {
            check(false, "a folder without data.xp3 is refused as no game: \(error)")
        }

        // A folder in iCloud Drive whose files are not on the device yet: placeholders stand for them.
        let cloud = root.appendingPathComponent("picked/Cloud", isDirectory: true)
        try! fm.createDirectory(at: cloud, withIntermediateDirectories: true)
        for name in ["data.xp3", ".voice.xp3.icloud", ".patch_lang_english.xp3.icloud", ".DS_Store", ".notes.txt.icloud"] {
            try! Data([1]).write(to: cloud.appendingPathComponent(name))
        }
        check((try? FolderImport.usedNames(in: cloud)) == ["data.xp3", "voice.xp3"],
              "a file that is still in iCloud counts under its own name: \((try? FolderImport.usedNames(in: cloud)) ?? [])")

        print(failures == 0 ? "ok: \(checks) checks" : "FAILED: \(failures) of \(checks) checks")
        exit(failures == 0 ? 0 : 1)
    }
}
