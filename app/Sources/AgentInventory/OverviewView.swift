import SwiftUI

struct OverviewView: View {
    @Environment(\.tr) private var tr
    let inventory: Inventory
    @Binding var route: Route
    @State private var query = ""
    @FocusState private var searching: Bool

    var body: some View {
        SearchField(text: $query, prompt: tr("Filter skills, agents, MCP…", "Filtrar skills, agentes, MCP…"),
                    focus: $searching)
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
            SectionTitle(tr("Installed agents", "Agentes instalados"))
            ForEach(inventory.hosts) { host in
                RowButton { route = .host(host.name) } label: {
                    HStack(spacing: 12) {
                        HostTile(name: host.name)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                Text(tr.value(host.name)).font(.system(size: 14, weight: .semibold))
                                if let version = host.version {
                                    Text("v\(version)").font(.system(size: 12)).foregroundStyle(Theme.secondary)
                                }
                            }
                            Text(summary(of: host)).font(.system(size: 12)).foregroundStyle(Theme.secondary)
                        }
                        Spacer(minLength: 8)
                        if host.tokens > 0 {
                            let budget = host.isClaudeCode ? inventory.skillBudget : nil
                            Text(budget.map { "\(tokenText(host.tokens))/\(tokenText($0)) tok" }
                                 ?? "\(tokenText(host.tokens)) tok")
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(budget.map { Theme.budget(host.tokens, of: $0) } ?? Theme.mono)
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
                Text(tr("No coding agents found.", "No se encontraron agentes de código."))
                    .font(.system(size: 13)).foregroundStyle(Theme.secondary).padding(8)
            }
        }
    }

    private var glance: some View {
        Card(padding: EdgeInsets(top: 12, leading: 8, bottom: 14, trailing: 8)) {
            SectionTitle(tr("At a glance", "De un vistazo"))
            HStack(alignment: .top, spacing: 8) {
                stat("\(inventory.plugins.count)", "Plugins")
                stat("\(inventory.hooks.count)", "Hooks")
                stat("\(inventory.mcp.count)", "MCP")
                stat("\(inventory.installedToolCount)", tr("CLI tools", "Herramientas CLI"), of: inventory.tools.count)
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
            SectionTitle(tr("Needs a look", "Para revisar"))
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
        let clashing = inventory.clashingSkillCount
        if clashing > 0 {
            items.append((tr("\(clashing) duplicated skill\(clashing == 1 ? "" : "s")",
                             "\(clashing) skill\(clashing == 1 ? "" : "s") duplicada\(clashing == 1 ? "" : "s")"),
                          inventory.clashes.map { " · " + Inventory.clashPlaces($0, tr) } ?? "",
                          Theme.warning, .duplicates))
        }
        // Only recent changes need a look; older ones stay in the Changes tab.
        if let change = inventory.changes.first, !(change.added.isEmpty && change.removed.isEmpty),
           let date = Inventory.parse(change.when), Date().timeIntervalSince(date) < 7 * 24 * 3600 {
            items.append((tr("\(change.added.count) added, \(change.removed.count) removed",
                             "\(change.added.count) añadidos, \(change.removed.count) quitados"),
                          " · \(changeTitle(change.when, tr))", Theme.accent, .changes))
        }
        return items.map { (text: $0.0, detail: $0.1, color: $0.2, tab: $0.3) }
    }

    private func summary(of host: Host) -> String {
        var parts: [String] = []
        let own = host.skills.count - host.builtInCount
        if own > 0 { parts.append("\(own) skill\(own == 1 ? "" : "s")") }
        if host.builtInCount > 0 { parts.append(tr("\(host.builtInCount) built-in", "\(host.builtInCount) integradas")) }
        if !host.isClaudeCode, !host.projectSkills.isEmpty {
            parts.append(tr("\(host.projectSkills.count) in projects", "\(host.projectSkills.count) en proyectos"))
        }
        if host.isClaudeCode {
            if !inventory.agents.isEmpty {
                parts.append(tr("\(inventory.agents.count) agents", "\(inventory.agents.count) agentes"))
            }
            if !inventory.mcp.isEmpty { parts.append("\(inventory.mcp.count) MCP") }
        }
        return parts.isEmpty ? tr("No skills", "Sin skills") : parts.joined(separator: " · ")
    }
}

/// Text field with a magnifier, focused with ⌘F.
struct SearchField: View {
    @Environment(\.tr) private var tr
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
                    .accessibilityLabel(tr("Clear filter", "Borrar filtro"))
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
    @Environment(\.tr) private var tr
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
            EmptyState(symbol: "magnifyingglass", title: tr("No matches", "Sin resultados"),
                       message: tr("Nothing installed is called “\(query)”.",
                                   "No hay nada instalado que se llame «\(query)»."))
                .frame(height: 260)
        }
        if !skills.isEmpty {
            Card {
                SectionTitle("Skills · \(skills.count)")
                ForEach(skills.prefix(30), id: \.id) { item in
                    RowButton { revealInFinder(item.skill.path) } label: {
                        ResultRow(name: item.skill.name, detail: "\(item.host) · \(tr.value(item.skill.origin))",
                                  trailing: tokenText(item.skill.tokens))
                    }
                }
            }
        }
        if !agents.isEmpty {
            Card {
                SectionTitle(tr("Agents · \(agents.count)", "Agentes · \(agents.count)"))
                ForEach(Array(agents.enumerated()), id: \.offset) { _, agent in
                    ResultRow(name: agent.name, detail: tr.value(agent.source), trailing: tr.value(agent.model))
                        .padding(8)
                }
            }
        }
        if !servers.isEmpty {
            Card {
                SectionTitle(tr("MCP servers · \(servers.count)", "Servidores MCP · \(servers.count)"))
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
