import SwiftUI

@main
struct AgentInventoryApp: App {
    @StateObject private var store = Store()

    var body: some Scene {
        MenuBarExtra {
            ContentView(store: store)
        } label: {
            Label(store.inventory.map { "\($0.claudeSkillCount)" } ?? "–",
                  systemImage: "square.stack.3d.up")
                .task { store.start() }
        }
        .menuBarExtraStyle(.window)
    }
}
