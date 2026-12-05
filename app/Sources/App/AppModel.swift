import Foundation
import SwiftUI

/// The app's state: where the files are and whether the game is running.
@MainActor
final class AppModel: ObservableObject {
    @Published var gameFolder: URL?
    /// Archives the game needs that the folder lacks.
    @Published var missing: [String] = []
    @Published var playing = false
    @Published var errorMessage: String?
    @Published var importing = false
    @Published var importProgress = ""
    @Published var importFraction = 0.0
    /// How the last import ended, for the place where it was begun.
    @Published var importResult: String?
    @Published var importFailed = false

    init() {
        refresh()
        #if DEBUG
        // For checks in the Simulator (docs/DEVELOPING.md).
        AppModel.runKitCalls()
        if ProcessInfo.processInfo.environment["FSN_AUTOSTART"] != nil, canStart {
            playing = true
        }
        // FSN_IMPORT names a folder to import as if it had been picked.
        if let folder = ProcessInfo.processInfo.environment["FSN_IMPORT"] {
            importFolder(URL(fileURLWithPath: folder, isDirectory: true), lent: false)
        }
        #endif
    }

    #if DEBUG
    /// FSN_KIT_CALLS names a file in Documents that holds [[method, params], ...]: each is put
    /// to the mining kit in turn, and what the kit answered is written beside it as "<name>.out".
    /// That sets mining up without a hand on the screen: a dictionary, the address of an Anki.
    private static func runKitCalls() {
        guard let name = ProcessInfo.processInfo.environment["FSN_KIT_CALLS"], let kit = MiningKit.shared else { return }
        let file = GamePaths.documents.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: file),
              let calls = (try? JSONSerialization.jsonObject(with: data)) as? [[Any]] else { return }
        DispatchQueue.global().async {
            var lines: [String] = []
            for call in calls {
                guard let method = call.first as? String else { continue }
                let params = call.count > 1 ? MiningKit.jsonText(call[1]) : "{}"
                lines.append("\(method) \(kit.callRaw(method, json: params))")
                // A dictionary's import runs beside its call: the next call waits for its end.
                if method == "dict.import" || method == "dict.download" {
                    for _ in 0..<600 {
                        Thread.sleep(forTimeInterval: 0.2)
                        let list = kit.callRaw("dict.list", json: "{}")
                        if !list.contains("\"state\":\"running\"") && !list.contains("\"state\":\"importing\"")
                            && !list.contains("\"state\":\"downloading\"") {
                            lines.append("dict.list \(list)")
                            break
                        }
                    }
                }
            }
            try? lines.joined(separator: "\n").write(to: file.appendingPathExtension("out"), atomically: true, encoding: .utf8)
        }
    }
    #endif

    var canStart: Bool { gameFolder != nil && missing.isEmpty }

    func refresh() {
        gameFolder = GamePaths.findGameFolder()
        missing = gameFolder.map(GamePaths.missingArchives) ?? []
    }

    func start() {
        errorMessage = nil
        guard canStart else { return }
        playing = true
    }

    func stop(error: String?) {
        playing = false
        errorMessage = error
    }

    /// Copies the game's archives out of a folder picked in the Files app into Documents.
    /// `lent` says that the picker's answer opened the folder for this app
    /// (`startAccessingSecurityScopedResource`); it is given back when the copy has ended.
    func importFolder(_ url: URL, lent: Bool) {
        importing = true
        importFraction = 0
        importResult = nil
        importFailed = false
        importProgress = "Reading \(url.lastPathComponent)…"
        let documents = GamePaths.documents
        Task.detached {
            defer { if lent { url.stopAccessingSecurityScopedResource() } }
            let failure: String?
            do {
                try FolderImport.copy(url, into: documents) { name, fraction in
                    Task { @MainActor in
                        self.importFraction = fraction
                        if !name.isEmpty { self.importProgress = "Copying \(name)…" }
                    }
                }
                failure = nil
            } catch {
                failure = "Copying failed: \(error.localizedDescription)"
            }
            await MainActor.run {
                self.importing = false
                self.importProgress = ""
                self.importFailed = failure != nil
                self.importResult = failure ?? "The game files of \(url.lastPathComponent) are in."
                self.refresh()
            }
        }
    }
}
