import SwiftUI

private enum Section: String, CaseIterable, Identifiable {
    case summary = "Summary", duplicates = "Duplicates", changes = "Changes"
    var id: String { rawValue }
}

struct ContentView: View {
    @ObservedObject var store: Store
    @State private var section: Section = .summary

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("", selection: $section) {
                ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if let inventory = store.inventory {
                ScrollView {
                    switch section {
                    case .summary: SummaryView(inventory: inventory)
                    case .duplicates: DuplicatesView(inventory: inventory)
                    case .changes: ChangesView(inventory: inventory)
                    }
                }
                .frame(height: 280)
                Text("Scanned \(inventory.generated)").font(.caption).foregroundStyle(.secondary)
            } else {
                Text("No data yet.").foregroundStyle(.secondary).frame(height: 280)
            }

            if !store.status.isEmpty {
                Text(store.status).font(.caption).foregroundStyle(.orange)
            }
            HStack {
                Button(store.isScanning ? "Scanning…" : "Refresh") { store.refresh() }
                    .disabled(store.isScanning)
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
        }
        .padding(12)
        .frame(width: 360)
    }
}

private struct SummaryView: View {
    let inventory: Inventory

    var body: some View {
        let installed = inventory.tools.filter(\.installed).count
        VStack(alignment: .leading, spacing: 8) {
            row("Skills in Claude Code", "\(inventory.claudeSkillCount)")
            row("Skill descriptions (~tokens)", "\(inventory.claudeSkillTokens)")
            row("Agents and subagents", "\(inventory.agents.count)")
            row("Plugins", "\(inventory.plugins.count)")
            row("Hooks", "\(inventory.hooks.count)")
            row("MCP servers", "\(inventory.mcp.count)")
            row("Duplicated skills", "\(inventory.duplicates.count)")
            row("CLI tools found", "\(installed)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack { Text(title); Spacer(); Text(value).monospacedDigit().bold() }
    }
}

private struct DuplicatesView: View {
    let inventory: Inventory

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if inventory.duplicates.isEmpty { Text("No duplicated skills.").foregroundStyle(.secondary) }
            ForEach(inventory.duplicates, id: \.name) { group in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(group.name).bold()
                        Text(group.identical ? "identical" : "different")
                            .font(.caption)
                            .foregroundStyle(group.identical ? .green : .orange)
                    }
                    Text(group.places.map(\.where).joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ChangesView: View {
    let inventory: Inventory

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(inventory.changes.prefix(10), id: \.when) { change in
                VStack(alignment: .leading, spacing: 2) {
                    Text(change.when).bold()
                    if let note = change.note { Text(note).font(.caption).foregroundStyle(.secondary) }
                    ForEach(change.added, id: \.self) { Text("+ \($0)").font(.caption).foregroundStyle(.green) }
                    ForEach(change.removed, id: \.self) { Text("− \($0)").font(.caption).foregroundStyle(.orange) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
