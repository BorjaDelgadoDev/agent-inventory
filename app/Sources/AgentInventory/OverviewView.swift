import SwiftUI

struct OverviewView: View {
    let inventory: Inventory
    @Binding var route: Route
    @State private var query = ""
    @FocusState private var searching: Bool

    var body: some View {
        SearchField(text: $query, prompt: "Filter skills, agents, MCP…", focus: $searching)
        ScrollView {
            VStack(spacing: 10) {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    if !attention.isEmpty { sinceLastScan }
                    agents
                    glance
                } else {
                    SearchResults(inventory: inventory, query: query, route: $route)
                }
            }
        }
        .scrollIndicators(.never)
    }

    // MARK: Sections

    private var agents: some View {
        Card {
            SectionTitle("Installed agents")
            ForEach(inventory.hosts) { host in
                RowButton { route = .host(host.name) } label: {
                    HStack(spacing: 12) {
                        HostTile(name: host.name)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                Text(host.name).font(.system(size: 14, weight: .semibold))
                                if let version = host.version {
                                    Text("v\(version)").font(.system(size: 12)).foregroundStyle(Theme.secondary)
                                }
                            }
                            Text(summary(of: host)).font(.system(size: 12)).foregroundStyle(Theme.secondary)
                        }
                        Spacer(minLength: 8)
                        if host.tokens > 0 {
                            Text("\(tokenText(host.tokens)) tok")
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(Theme.mono)
                                .padding(.horizontal, 7).padding(.vertical, 3)
                                .background(Theme.background, in: RoundedRectangle(cornerRadius: 6))
                        }
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color(hex: 0x6B7080))
                    }
                }
            }
            if inventory.hosts.isEmpty {
                Text("No coding agents found.")
                    .font(.system(size: 13)).foregroundStyle(Theme.secondary).padding(8)
            }
        }
    }

    private var glance: some View {
        Card(padding: EdgeInsets(top: 12, leading: 8, bottom: 14, trailing: 8)) {
            SectionTitle("At a glance")
            HStack(alignment: .top, spacing: 8) {
                stat("\(inventory.plugins.count)", "Plugins")
                stat("\(inventory.hooks.count)", "Hooks")
                stat("\(inventory.mcp.count)", "MCP")
                stat("\(inventory.installedToolCount)", "CLI tools", of: inventory.tools.count)
            }
            .padding(.horizontal, 8)
        }
    }

    private func stat(_ value: String, _ label: String, of total: Int? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(value).font(.system(size: 18, weight: .bold))
                if let total {
                    Text("/\(total)").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.secondary)
                }
            }
            Text(label).font(.system(size: 12)).foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// What needs a look: duplicates and the latest change. Shown above everything else.
    private var sinceLastScan: some View {
        Card {
            SectionTitle("Needs a look")
            ForEach(attention, id: \.text) { item in
                RowButton { route = .tab(item.tab) } label: {
                    HStack(spacing: 12) {
                        Circle().fill(item.color).frame(width: 8, height: 8).padding(.horizontal, 4)
                        Text(item.text).font(.system(size: 13))
                        + Text(item.detail).font(.system(size: 13)).foregroundColor(Theme.secondary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color(hex: 0x6B7080))
                    }
                }
            }
        }
    }

    private var attention: [(text: String, detail: String, color: Color, tab: Tab)] {
        var items: [(String, String, Color, Tab)] = []
        let dups = inventory.duplicates
        if !dups.isEmpty {
            let differing = dups.filter { !$0.identical }.count
            items.append(("\(dups.count) duplicated skill\(dups.count == 1 ? "" : "s")",
                          differing == 0 ? " · all identical" : differing == dups.count ? " · all differ" : " · \(differing) differ",
                          Theme.warning, .duplicates))
        }
        // Only recent changes need a look; older ones stay in the Changes tab.
        if let change = inventory.changes.first, !(change.added.isEmpty && change.removed.isEmpty),
           let date = Inventory.parse(change.when), Date().timeIntervalSince(date) < 7 * 24 * 3600 {
            items.append(("\(change.added.count) added, \(change.removed.count) removed",
                          " · \(changeTitle(change.when))", Theme.accent, .changes))
        }
        return items.map { (text: $0.0, detail: $0.1, color: $0.2, tab: $0.3) }
    }

    private func summary(of host: Host) -> String {
        var parts: [String] = []
        let own = host.skills.count - host.builtInCount
        if own > 0 { parts.append("\(own) skill\(own == 1 ? "" : "s")") }
        if host.builtInCount > 0 { parts.append("\(host.builtInCount) built-in") }
        if !host.isClaudeCode, !host.projectSkills.isEmpty { parts.append("\(host.projectSkills.count) in projects") }
        if host.isClaudeCode {
            if !inventory.agents.isEmpty { parts.append("\(inventory.agents.count) agents") }
            if !inventory.mcp.isEmpty { parts.append("\(inventory.mcp.count) MCP") }
        }
        return parts.isEmpty ? "No skills" : parts.joined(separator: " · ")
    }
}

/// Text field with a magnifier, focused with ⌘F.
struct SearchField: View {
    @Binding var text: String
    let prompt: String
    var focus: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.label)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused(focus)
            if text.isEmpty {
                Text("⌘F")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.label)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.line))
            } else {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.label)
                    .accessibilityLabel("Clear filter")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.cardBorder))
        .background(
            Button("") { focus.wrappedValue = true }
                .keyboardShortcut("f", modifiers: .command)
                .opacity(0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        )
    }
}

/// Everything whose name contains the query, grouped by kind.
struct SearchResults: View {
    let inventory: Inventory
    let query: String
    @Binding var route: Route

    var body: some View {
        let skills = inventory.hosts.flatMap { host in
            host.allSkills.filter(matches).map { (id: "\(host.name)|\($0.key)", host: host.name, skill: $0) }
        }
        let agents = inventory.agents.filter { matches($0.name) }
        let servers = inventory.mcp.filter { matches($0.name) }

        if skills.isEmpty && agents.isEmpty && servers.isEmpty {
            EmptyState(symbol: "magnifyingglass", title: "No matches",
                       message: "Nothing installed is called “\(query)”.")
                .frame(height: 260)
        }
        if !skills.isEmpty {
            Card {
                SectionTitle("Skills · \(skills.count)")
                ForEach(skills.prefix(30), id: \.id) { item in
                    RowButton { revealInFinder(item.skill.path) } label: {
                        ResultRow(name: item.skill.name, detail: "\(item.host) · \(item.skill.origin)",
                                  trailing: tokenText(item.skill.tokens))
                    }
                }
            }
        }
        if !agents.isEmpty {
            Card {
                SectionTitle("Agents · \(agents.count)")
                ForEach(Array(agents.enumerated()), id: \.offset) { _, agent in
                    ResultRow(name: agent.name, detail: agent.source, trailing: agent.model).padding(8)
                }
            }
        }
        if !servers.isEmpty {
            Card {
                SectionTitle("MCP servers · \(servers.count)")
                ForEach(Array(servers.enumerated()), id: \.offset) { _, server in
                    ResultRow(name: server.name, detail: server.target ?? "", trailing: server.type ?? "").padding(8)
                }
            }
        }
    }

    private func matches(_ skill: Inventory.Skill) -> Bool { matches(skill.name) }
    private func matches(_ name: String) -> Bool {
        name.localizedCaseInsensitiveContains(query.trimmingCharacters(in: .whitespaces))
    }
}

struct ResultRow: View {
    let name: String
    let detail: String
    let trailing: String

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 13, weight: .medium))
                if !detail.isEmpty {
                    Text(detail).font(.system(size: 11)).foregroundStyle(Theme.secondary).lineLimit(1)
                }
            }
            Spacer()
            Text(trailing)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Theme.secondary)
        }
    }
}
