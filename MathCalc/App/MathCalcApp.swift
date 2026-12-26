import SwiftUI

@main
struct MathCalcApp: App {
    init() {
        AIConfig.registerDefaults()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .defaultSize(width: 1240, height: 800)
        .windowResizability(.contentMinSize)
        .commands {
            // 单窗口计算器：去掉「新建窗口」
            CommandGroup(replacing: .newItem) {}
        }

        Settings {
            SettingsView()
        }
    }
}
