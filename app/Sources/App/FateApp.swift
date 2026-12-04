import SwiftUI

@main
struct FateApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                // AnkiMobile's way back after a card or its lists (docs/ANKI_APPS.md).
                .onOpenURL { link in ore_app_opened_with(link.absoluteString) }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if model.playing, let game = model.gameFolder {
            GameView(gameFolder: game) { error in
                model.stop(error: error)
            }
            .ignoresSafeArea()
            .persistentSystemOverlays(.hidden)
        } else {
            LauncherView()
        }
    }
}

/// Hosts the game's view controller.
struct GameView: UIViewControllerRepresentable {
    let gameFolder: URL
    let onExit: (String?) -> Void

    func makeUIViewController(context: Context) -> GameViewController {
        GameViewController(gameFolder: gameFolder, onExit: onExit)
    }

    func updateUIViewController(_ controller: GameViewController, context: Context) {}
}
