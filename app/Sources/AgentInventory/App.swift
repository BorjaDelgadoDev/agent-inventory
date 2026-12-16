import SwiftUI

@main
struct AgentInventoryApp: App {
    @StateObject private var store = Store()

    var body: some Scene {
        MenuBarExtra {
            ContentView(store: store)
        } label: {
            Image(nsImage: AppIcon.menuBar)
                .task { store.start() }
        }
        .menuBarExtraStyle(.window)
    }
}
