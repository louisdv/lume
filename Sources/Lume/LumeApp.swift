import SwiftUI

@main
struct LumeApp: App {
    var body: some Scene {
        WindowGroup {
            MainWindow()
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 800, height: 500)
    }
}
