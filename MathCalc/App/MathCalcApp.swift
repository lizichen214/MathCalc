import SwiftUI

@main
struct MathCalcApp: App {
    init() {
        Self.migrateLegacyDefaultsIfNeeded()
        AIConfig.registerDefaults()
        Self.migrateLegacyLibraryIfNeeded()
    }

    var body: some Scene {
        WindowGroup("MathCalc", id: "main") {
            ContentView()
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

    /// v1.5.1 之前设置存在沙箱容器的 plist 里；去掉沙箱后把它搬到标准 UserDefaults（只搬 AI 配置）。
    private static func migrateLegacyDefaultsIfNeeded() {
        let defaults = UserDefaults.standard
        let marker = "workspace.migratedDefaultsV1"
        guard !defaults.bool(forKey: marker) else { return }
        let plistURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Containers/devplaceholder.TBPN5196.mathcalc/Data/Library/Preferences/devplaceholder.TBPN5196.mathcalc.plist")
        if let data = try? Data(contentsOf: plistURL),
           let dict = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] {
            for key in ["ai.baseURL", "ai.model", "ai.maxTokens", "ai.hasKey.cached"] {
                if defaults.object(forKey: key) == nil, let value = dict[key] {
                    defaults.set(value, forKey: key)
                }
            }
        }
        defaults.set(true, forKey: marker)
    }

    /// 首次启动新版本：把旧内部库（library.json）里的每本笔记本写成 ~/MathCalc/*.mcalc。
    private static func migrateLegacyLibraryIfNeeded() {
        let defaults = UserDefaults.standard
        let marker = "workspace.migratedLibraryV1"
        guard !defaults.bool(forKey: marker) else { return }
        let directory = NotebookFiles.defaultDirectory
        for url in NotebookFiles.legacyLibraryURLs() where FileManager.default.fileExists(atPath: url.path) {
            do {
                if let last = try NotebookFiles.migrateLegacyLibrary(contentsOf: url, into: directory) {
                    AILog.write("legacy library migrated into \(directory.path) (last=\(last.lastPathComponent))")
                    break
                }
            } catch {
                AILog.write("legacy migration failed: \(error.localizedDescription)")
            }
        }
        defaults.set(true, forKey: marker)
    }
}
