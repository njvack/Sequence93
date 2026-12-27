import SwiftUI
import SwiftData

@main
struct Sequence93App: App {
    var sharedModelContainer: ModelContainer = {
        do {
            return try ModelContainer.appContainer()
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    @State private var playerSession = PlayerSession()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(playerSession)
        }
        .modelContainer(sharedModelContainer)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open…") {
                    guard let url = ModuleFile.chooseWithOpenPanel() else { return }
                    playerSession.open(url)
                }
                .keyboardShortcut("o", modifiers: .command)
            }
            PatternViewCommands()
        }
    }
}
