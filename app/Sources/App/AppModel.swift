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

    init() {
        refresh()
        #if DEBUG
        // For checks in the Simulator (docs/DEVELOPING.md).
        AppModel.runKitCalls()
        if ProcessInfo.processInfo.environment["FSN_AUTOSTART"] != nil, canStart {
            playing = true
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
    func importFolder(_ url: URL) {
        importing = true
        importFraction = 0
        importProgress = "Copying from \(url.lastPathComponent)…"
        let documents = GamePaths.documents
        Task.detached {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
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
                self.errorMessage = failure
                self.refresh()
            }
        }
    }
}
