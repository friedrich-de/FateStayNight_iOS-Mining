import SwiftUI
import UniformTypeIdentifiers

/// The first screen: whether the game files are there, how to bring them onto
/// this device, and the mining setup.
struct LauncherView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingImporter = false
    @State private var showingMining = false
    @AppStorage(GamePaths.keepsPlaceKey) private var keepsPlace = true
    @AppStorage(GamePaths.savesChoicesKey) private var savesChoices = true
    @State private var hdPictures = GamePaths.wantsHD
    @StateObject private var mining = MiningSettingsModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Fate/stay night").font(.largeTitle.bold())
                    Text("Réalta Nua Ultimate Edition · Japanese, with mining").foregroundStyle(.secondary)
                }
                statusCard
                if model.canStart {
                    Button {
                        model.start()
                    } label: {
                        Text(keepsPlace && GamePaths.hasAutosave ? "Continue" : "Start game")
                            .font(.title2.bold()).frame(maxWidth: .infinity).padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                }
                if let error = model.errorMessage {
                    Text(error).foregroundStyle(.red)
                }
                // Without a game the way to bring one in comes first; with one it is the last card.
                if model.gameFolder == nil { importCard }
                keepPlaceCard
                controlsHelp
                miningCard
                if model.gameFolder != nil { importCard }
            }
            .padding(.horizontal, 40)
            .padding(.vertical, 36)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            model.refresh()
            #if DEBUG
            // For checks in the Simulator (docs/DEVELOPING.md): the folder picker at once.
            if ProcessInfo.processInfo.environment["FSN_PICK"] != nil { showingImporter = true }
            #endif
        }
        .task {
            await mining.load()
            await mining.updateByItself()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await mining.updateByItself() } }
        }
        // The settings are long: they get the whole screen, not a sheet's part of it.
        .fullScreenCover(isPresented: $showingMining) { MiningSettingsView(model: mining) }
        .sheet(isPresented: $showingImporter) {
            FolderPicker { url, lent in
                showingImporter = false
                if let url { model.importFolder(url, lent: lent) }
            }
            .ignoresSafeArea()
        }
    }

    private var statusCard: some View {
        GroupBox("Game files") {
            VStack(alignment: .leading, spacing: 8) {
                if let folder = model.gameFolder {
                    if model.missing.isEmpty {
                        Label("Game files found", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Label("The game folder is not whole: \(model.missing.joined(separator: ", ")) missing",
                              systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    Text(folder.path).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                    if GamePaths.hasHD(in: folder) {
                        Toggle("High-resolution pictures (1280x960)", isOn: $hdPictures)
                            .onChange(of: hdPictures) { _, on in GamePaths.wantsHD = on }
                    } else {
                        Text("For the patch's high-resolution pictures, add its patch_hd.xp3 to this folder (1.6 GB).")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } else {
                    Label("No game files found yet", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text("Bring in the folder of your own installed game, Fate/stay night [Réalta Nua] with the Ultimate Edition patch: the folder with data.xp3, patch.xp3, voice.xp3 and the other archives.")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Auto save and continue (docs/AUTOSAVE.md).
    private var keepPlaceCard: some View {
        GroupBox("Your place in the story") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Auto save and continue", isOn: $keepsPlace)
                Text("Saves without a sound at every page you read and when you leave the app, into a slot of its own that the game's menus do not show and that none of your saves is in. The next start goes on at the beginning of the page you were reading. The title is still there: the game's menu leads to it.")
                    .font(.footnote).foregroundStyle(.secondary)
                if let saved = GamePaths.autosaveDate {
                    Text("Your place was last saved \(saved.formatted(date: .abbreviated, time: .shortened)).")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Divider()
                Toggle("Save at every choice", isOn: $savesChoices)
                Text("Whenever the story asks you to choose, the game writes a save of its own, so you can go back to any choice: Load in the game's menu, pages 6 to 15. Only empty places are taken; when those pages are full, the oldest of these saves makes room, so the last 200 choices are kept (the story has 111). Your own saves are never written over. A save you lock in the game stays for good.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Mining in the game (docs/MINING.md): a dictionary over the text, and cards for Anki.
    private var miningCard: some View {
        GroupBox("Mining in the game") {
            VStack(alignment: .leading, spacing: 8) {
                if mining.kit == nil {
                    Label(MiningKit.problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                } else {
                    Text("Look words up and make Anki cards without leaving the game: a tap on a word of the text shows a dictionary.")
                        .foregroundStyle(.secondary)
                    if !mining.summary.isEmpty {
                        Label(mining.summary, systemImage: "character.book.closed")
                            .foregroundStyle(mining.direct ? Color.green : Color.secondary)
                    }
                    Button("Set up…") { showingMining = true }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var importCard: some View {
        GroupBox(model.gameFolder == nil ? "Import the game files" : "Manage files") {
            VStack(alignment: .leading, spacing: 12) {
                Text("Option 1: connect this device to a computer with a cable, open its files (on a Mac: select it in the Finder, then Files › Fate/stay night) and drag the game folder in.")
                Text("Option 2: save the game folder to the Files app first (on this device or in iCloud Drive), then press the button below, open that folder in the picker and press Open. Only the Japanese game is copied, about 5 GB, and 1.6 GB more when the folder has the high-resolution pictures (patch_hd.xp3); the English archives and the larger picture sets are left out.")
                Text("Option 3: in the Files app itself, copy the game folder into On My iPhone › Fate/stay night, then press Check again here.")
                Button("Import a folder from Files…") { showingImporter = true }
                    .disabled(model.importing)
                if model.importing {
                    ProgressView(model.importProgress, value: model.importFraction)
                    Text("A file that is still in iCloud is fetched first, which takes as long as the download does. Keep the app open.")
                        .font(.footnote).foregroundStyle(.secondary)
                } else if let result = model.importResult {
                    Label(result, systemImage: model.importFailed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(model.importFailed ? Color.orange : Color.green)
                }
                Button("Check again") { model.refresh() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// What the fingers do in the game (GameViewController).
    private var controlsHelp: some View {
        GroupBox("Controls") {
            VStack(alignment: .leading, spacing: 8) {
                control("Tap", "Read on, press a button.")
                control("Hold with one finger", "The game's menu: save, load, settings, back to the title. A tap with two fingers does the same.")
                control("Hold with two fingers", "Skip, for as long as both fingers stay down.")
                control("Swipe down or up", "The lines read before, and back.")
                control("Tap a word", "With mining on: the dictionary. Tap beside the text to read on.")
                Text("A mouse, trackpad, keyboard or game controller works as on the PC: left button, right button, wheel, Ctrl to skip.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func control(_ gesture: String, _ what: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(gesture).font(.subheadline.weight(.semibold))
            Text(what).font(.subheadline).foregroundStyle(.secondary)
        }
    }
}
