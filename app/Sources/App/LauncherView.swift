import SwiftUI
import UniformTypeIdentifiers

/// The first screen: whether the game files are there, how to bring them onto
/// this device, and the mining setup.
struct LauncherView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showingImporter = false
    @State private var showingMining = false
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
                        Text("Start game")
                            .font(.title2.bold()).frame(maxWidth: .infinity).padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                }
                miningCard
                importCard
                if let error = model.errorMessage {
                    Text(error).foregroundStyle(.red)
                }
                controlsHelp
            }
            .padding(.horizontal, 40)
            .padding(.vertical, 36)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .onAppear { model.refresh() }
        .task { await mining.load() }
        // The settings are long: they get the whole screen, not a sheet's part of it.
        .fullScreenCover(isPresented: $showingMining) { MiningSettingsView(model: mining) }
        .fileImporter(isPresented: $showingImporter,
                      allowedContentTypes: [.folder]) { result in
            guard case .success(let url) = result else { return }
            model.importFolder(url)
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
                } else {
                    Label("No game files found yet", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text("Bring in the folder of your own installed game, Fate/stay night [Réalta Nua] with the Ultimate Edition patch: the folder with data.xp3, patch.xp3, voice.xp3 and the other archives.")
                        .foregroundStyle(.secondary)
                }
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
                Text("Option 2: save the game folder to the Files app first, then import it with the button below. Only the Japanese game is copied, about 5 GB; the English archives and the high-resolution pictures are left out.")
                Button("Import a folder from Files…") { showingImporter = true }
                    .disabled(model.importing)
                if model.importing {
                    ProgressView(model.importProgress, value: model.importFraction)
                }
                Button("Check again") { model.refresh() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var controlsHelp: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Controls: tap = left button · tap with two fingers = right button (menu) · swipe up or down = wheel (history) · long press = skip.")
            Text("With mining on, a tap on a word looks it up; tap beside the text to read on.")
            Text("A mouse, trackpad or keyboard works too, as on the PC.")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}
