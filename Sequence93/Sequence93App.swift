import SwiftUI
import SwiftData
import UniformTypeIdentifiers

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
                    let panel = NSOpenPanel()
                    panel.allowedContentTypes = [UTType(filenameExtension: "mod")!]
                    panel.allowsMultipleSelection = false
                    guard panel.runModal() == .OK, let url = panel.url else { return }
                    try? playerSession.load(url)
                }
                .keyboardShortcut("o", modifiers: .command)
            }
        }
    }
}
