import SwiftUI

/// One host: its numbers, heaviest skills and, for Claude Code, MCP servers, hooks and plugins.
struct HostDetailView: View {
    @Environment(\.tr) private var tr
    let inventory: Inventory
    let host: Host
    @Binding var route: Route

    var body: some View {
        DetailHeader(title: tr.value(host.name), subtitle: subtitle, back: { route = .tab(.overview) }) {
            HostTile(name: host.name, size: 40)
        }
        ScrollView {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    StatTile(value: "\(host.allSkills.count)", label: "Skills")
                    if host.isClaudeCode {
                        StatTile(value: "\(inventory.agents.count)", label: tr("Agents", "Agentes"))
                    } else {
                        StatTile(value: "\(host.builtInCount)", label: tr("Built-in", "Integradas"))
                    }
                    if host.isClaudeCode, let budget = inventory.skillBudget {
                        StatTile(value: "\(tokenText(host.tokens)) / \(tokenText(budget))", label: tr("Skill list budget", "Presupuesto de skills"),
                                 color: Theme.budget(host.tokens, of: budget))
                            .help(budgetHelp(budget))
                    } else {
                        StatTile(value: tokenText(host.tokens), label: tr("Tokens loaded", "Tokens cargados"), accent: true)
                    }
                }
                if !host.allSkills.isEmpty { heaviest }
                if host.isClaudeCode {
                    ForEach(ItemKind.allCases, id: \.self) { kind in
                        let items = inventory.items(kind, tr)
                        if !items.isEmpty { ItemsPreview(kind: kind, items: items, route: $route) }
                    }
                    if !inventory.mcp.isEmpty { servers }
                    if !inventory.hooks.isEmpty || !inventory.plugins.isEmpty { hooksAndPlugins }
                }
            }
        }
        .scrollIndicators(.never)
        PanelFooter(text: tr("Tokens: skill descriptions loaded in every session",
                             "Tokens: descripciones de skills cargadas en cada sesión"))
    }

    private func budgetHelp(_ budget: Int) -> String {
        let window = (inventory.config?.contextWindow ?? 0) / 1000
        return tr("Names and descriptions of these skills load in every session (about 4 characters per token). "
                  + "The budget is skillListingBudgetFraction of a \(window)k context (\(budget) tokens); past it, "
                  + "descriptions get cut and a skill may not be used when it should.",
                  "Los nombres y descripciones de estas skills se cargan en cada sesión (unos 4 caracteres por "
                  + "token). El presupuesto es skillListingBudgetFraction de un contexto de \(window)k "
                  + "(\(budget) tokens); si se supera, las descripciones se recortan y una skill puede no usarse "
                  + "cuando debería.")
    }

    private var subtitle: String {
        [host.version.map { "v\($0)" }, host.isClaudeCode ? "~/.claude" : nil]
            .compactMap { $0 }.joined(separator: " · ")
            .ifEmpty(tr("Skills only", "Solo skills"))
    }

    private var heaviest: some View {
        Card(padding: EdgeInsets(top: 12, leading: 8, bottom: 6, trailing: 8)) {
            SectionTitle(title: tr("Heaviest skills", "Skills más pesadas")) {
                Button(tr("Show all \(host.allSkills.count)", "Ver las \(host.allSkills.count)")) {
                    route = .skills(host.name)
                }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.accent)
            }
            ForEach(host.allSkills.sorted { $0.tokens > $1.tokens }.prefix(3), id: \.key) { skill in
                RowButton { revealInFinder(skill.path) } label: {
                    HStack(spacing: 10) {
                        Text(skill.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        Spacer()
                        Tag(text: tr.value(skill.origin))
                        Text("\(skill.tokens)")
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(Theme.mono)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
            }
        }
    }

    private var servers: some View {
        Card(padding: EdgeInsets(top: 12, leading: 8, bottom: 6, trailing: 8)) {
            SectionTitle(tr("MCP servers", "Servidores MCP"))
            ForEach(Array(inventory.mcp.enumerated()), id: \.offset) { _, server in
                HStack(spacing: 10) {
                    Circle().fill(Theme.accent).frame(width: 8, height: 8)
                    Text(server.name).font(.system(size: 13, weight: .medium))
                    + Text(serverDetail(server)).font(.system(size: 13)).foregroundColor(Theme.secondary)
                    Spacer()
                    Text(server.type ?? "")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.secondary)
                }
                .lineLimit(1)
                .padding(8)
            }
        }
    }

    /// Only the target's name and how many env vars, as the scanner promises.
    private func serverDetail(_ server: Inventory.Mcp) -> String {
        var parts: [String] = []
        if let target = server.target, !target.isEmpty { parts.append(target) }
        if let env = server.envVars, env > 0 { parts.append("\(env) env") }
        return parts.isEmpty ? "" : " · " + parts.joined(separator: " · ")
    }

    private var hooksAndPlugins: some View {
        Card(padding: EdgeInsets(top: 12, leading: 8, bottom: 14, trailing: 8)) {
            SectionTitle(tr("Hooks and plugins", "Hooks y plugins"))
            FlowLayout(spacing: 6) {
                ForEach(hookCounts, id: \.event) { item in
                    Chip(text: item.count > 1 ? "\(item.event) ×\(item.count)" : item.event)
                }
                ForEach(Array(inventory.plugins.enumerated()), id: \.offset) { _, plugin in
                    let on = plugin.enabled.lowercased() != "no"
                    Chip(text: on ? "\(plugin.name) \(plugin.version)" : "\(plugin.name) · \(tr("off", "desactivado"))",
                         kind: on ? .accent : .muted)
                }
            }
            .padding(.horizontal, 8)
        }
    }

    private var hookCounts: [(event: String, count: Int)] {
        Dictionary(grouping: inventory.hooks, by: \.event)
            .map { (event: $0.key, count: $0.value.count) }
            .sorted { $0.event < $1.event }
    }
}

/// Every skill of a host, filterable and sortable. A row shows the skill in Finder.
struct SkillsView: View {
    @Environment(\.tr) private var tr
    enum Order: CaseIterable {
        case tokens, name

        func title(_ tr: Tr) -> String { self == .tokens ? "Tokens" : tr("Name", "Nombre") }
    }

    let host: Host
    @Binding var route: Route
    @State private var query = ""
    @State private var order: Order = .tokens
    @FocusState private var searching: Bool

    var body: some View {
        DetailHeader(title: "Skills",
                     subtitle: "\(tr.value(host.name)) · \(host.allSkills.count) skills · \(tokenText(host.tokens)) tokens",
                     back: { route = .host(host.name) }) { EmptyView() }
        HStack(spacing: 8) {
            SearchField(text: $query, prompt: tr("Filter skills", "Filtrar skills"), focus: $searching)
            HStack(spacing: 2) {
                ForEach(Order.allCases, id: \.self) { item in
                    Button(item.title(tr)) { order = item }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: order == item ? .semibold : .medium))
                        .foregroundStyle(order == item ? Theme.strong : Theme.secondary)
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(order == item ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: 7))
                }
            }
            .padding(3)
            .background(Theme.well, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(hex: 0x23252F)))
            .accessibilityLabel(tr("Sort by", "Ordenar por"))
        }
        let rows = visible
        let maxTokens = max(host.allSkills.map(\.tokens).max() ?? 1, 1)
        ScrollView {
            Card(padding: EdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8)) {
                if rows.isEmpty {
                    Text(tr("No skills match.", "Ninguna skill coincide.")).font(.system(size: 13)).foregroundStyle(Theme.secondary).padding(8)
                }
                ForEach(rows, id: \.key) { skill in
                    RowButton { revealInFinder(skill.path) } label: {
                        VStack(spacing: 6) {
                            HStack(spacing: 10) {
                                Text(skill.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                Spacer()
                                Tag(text: tr.value(skill.origin))
                                Text("\(skill.tokens)")
                                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                                    .foregroundStyle(Theme.mono)
                                    .frame(width: 40, alignment: .trailing)
                            }
                            GeometryReader { geo in
                                Capsule().fill(Theme.raised)
                                    .overlay(alignment: .leading) {
                                        Capsule().fill(Theme.accent.opacity(0.8))
                                            .frame(width: geo.size.width * CGFloat(skill.tokens) / CGFloat(maxTokens))
                                    }
                            }
                            .frame(height: 3)
                        }
                    }
                    .help(tr("Reveal in Finder", "Mostrar en Finder"))
                }
            }
        }
        .scrollIndicators(.never)
        PanelFooter(text: tr("Showing \(rows.count) of \(host.allSkills.count)",
                             "Mostrando \(rows.count) de \(host.allSkills.count)"))
    }

    private var visible: [Inventory.Skill] {
        let text = query.trimmingCharacters(in: .whitespaces)
        let list = text.isEmpty ? host.allSkills : host.allSkills.filter { $0.name.localizedCaseInsensitiveContains(text) }
        switch order {
        case .tokens: return list.sorted { $0.tokens != $1.tokens ? $0.tokens > $1.tokens : $0.name < $1.name }
        case .name: return list.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }
}

struct StatTile: View {
    let value: String
    let label: String
    var accent = false
    var color: Color? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 18, weight: .bold))
                .foregroundStyle(color ?? (accent ? Theme.accent : Theme.text))
            Text(label).font(.system(size: 12)).foregroundStyle(Theme.secondary).lineLimit(1)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.cardBorder))
    }
}

struct Chip: View {
    enum Kind { case neutral, accent, muted }
    let text: String
    var kind: Kind = .neutral

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(kind == .accent ? Theme.accent : kind == .muted ? Theme.secondary : Theme.text)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(Capsule().fill(kind == .accent ? Theme.accentWell : Theme.raised).overlay(Capsule().strokeBorder(kind == .accent ? Color(hex: 0x24443A) : Theme.line)))
    }
}

/// Lays its children out in rows, wrapping when a row is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [(items: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(items: [Int], width: CGFloat, height: CGFloat)] = []
        var current: (items: [Int], width: CGFloat, height: CGFloat) = ([], 0, 0)
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.items.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width, !current.items.isEmpty {
                rows.append(current)
                current = ([index], size.width, size.height)
            } else {
                current = (current.items + [index], needed, max(current.height, size.height))
            }
        }
        if !current.items.isEmpty { rows.append(current) }
        return rows
    }
}

extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}
