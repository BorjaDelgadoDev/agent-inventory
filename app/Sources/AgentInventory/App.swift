import SwiftUI

@main
struct AgentInventoryApp: App {
    @StateObject private var store = Store()
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .system

    var body: some Scene {
        MenuBarExtra {
            ContentView(store: store)
        } label: {
            Label { Text(store.inventory.map { "\($0.claudeSkillCount)" } ?? "–") }
                icon: { Image(nsImage: AppIcon.menuBar(description: menuBarDescription)) }
                // Without this the menu bar shows only the icon.
                .labelStyle(.titleAndIcon)
                .task { store.start() }
        }
        .menuBarExtraStyle(.window)
    }

    /// The menu bar shows a bare number; this tells VoiceOver what it counts. It travels in the image because
    /// MenuBarExtra does not pass `accessibilityLabel` on to the menu bar button.
    private var menuBarDescription: String {
        guard let count = store.inventory?.claudeSkillCount else { return "Agent Inventory" }
        let tr = Tr(spanish: language.isSpanish)
        return "Agent Inventory, " + tr("\(count) Claude Code skill\(count == 1 ? "" : "s")",
                                        "\(count) skill\(count == 1 ? "" : "s") de Claude Code")
    }
}
