import SwiftUI

@main
struct MathCalcApp: App {
    @StateObject private var library: NotebookLibrary

    init() {
        AIConfig.registerDefaults()
        _library = StateObject(wrappedValue: NotebookLibrary())
    }

    var body: some Scene {
        WindowGroup("MathCalc", id: "main") {
            ContentView(library: library)
        }
        .defaultSize(width: 1240, height: 800)
        .windowResizability(.contentMinSize)
        .commands {
            NotebookCommands()
        }

        Settings {
            SettingsView()
        }
    }
}
