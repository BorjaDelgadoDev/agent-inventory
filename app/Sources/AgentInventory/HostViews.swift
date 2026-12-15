import SwiftUI

/// One host: its numbers, heaviest skills and, for Claude Code, MCP servers, hooks and plugins.
struct HostDetailView: View {
    let inventory: Inventory
    let host: Host
    @Binding var route: Route

    var body: some View {
        DetailHeader(title: host.name, subtitle: subtitle, back: { route = .tab(.overview) }) {
            HostTile(name: host.name, size: 40)
        }
        ScrollView {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    StatTile(value: "\(host.allSkills.count)", label: "Skills")
                    if host.isClaudeCode {
                        StatTile(value: "\(inventory.agents.count)", label: "Agents")
                    } else {
                        StatTile(value: "\(host.builtInCount)", label: "Built-in")
                    }
                    StatTile(value: tokenText(host.tokens), label: "Tokens loaded", accent: true)
                }
                if !host.allSkills.isEmpty { heaviest }
                if host.isClaudeCode {
                    if !inventory.mcp.isEmpty { servers }
                    if !inventory.hooks.isEmpty || !inventory.plugins.isEmpty { hooksAndPlugins }
                }
            }
        }
        .scrollIndicators(.never)
        PanelFooter(text: "Tokens: skill descriptions loaded in every session")
    }

    private var subtitle: String {
        [host.version.map { "v\($0)" }, host.isClaudeCode ? "~/.claude" : nil]
            .compactMap { $0 }.joined(separator: " · ")
            .ifEmpty("Skills only")
    }

    private var heaviest: some View {
        Card(padding: EdgeInsets(top: 12, leading: 8, bottom: 6, trailing: 8)) {
            SectionTitle(title: "Heaviest skills") {
                Button("Show all \(host.allSkills.count)") { route = .skills(host.name) }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.accent)
            }
            ForEach(host.allSkills.sorted { $0.tokens > $1.tokens }.prefix(3), id: \.key) { skill in
                RowButton { revealInFinder(skill.path) } label: {
                    HStack(spacing: 10) {
                        Text(skill.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        Spacer()
                        Tag(text: skill.origin)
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
            SectionTitle("MCP servers")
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
            SectionTitle("Hooks and plugins")
            FlowLayout(spacing: 6) {
                ForEach(hookCounts, id: \.event) { item in
                    Chip(text: item.count > 1 ? "\(item.event) ×\(item.count)" : item.event)
                }
                ForEach(Array(inventory.plugins.enumerated()), id: \.offset) { _, plugin in
                    let on = plugin.enabled.lowercased() != "no"
                    Chip(text: on ? "\(plugin.name) \(plugin.version)" : "\(plugin.name) · off",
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
    enum Order: String, CaseIterable { case tokens = "Tokens", name = "Name" }

    let host: Host
    @Binding var route: Route
    @State private var query = ""
    @State private var order: Order = .tokens
    @FocusState private var searching: Bool

    var body: some View {
        DetailHeader(title: "Skills",
                     subtitle: "\(host.name) · \(host.allSkills.count) skills · \(tokenText(host.tokens)) tokens",
                     back: { route = .host(host.name) }) { EmptyView() }
        HStack(spacing: 8) {
            SearchField(text: $query, prompt: "Filter skills", focus: $searching)
            HStack(spacing: 2) {
                ForEach(Order.allCases, id: \.self) { item in
                    Button(item.rawValue) { order = item }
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
            .accessibilityLabel("Sort by")
        }
        let rows = visible
        let maxTokens = max(host.allSkills.map(\.tokens).max() ?? 1, 1)
        ScrollView {
            Card(padding: EdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8)) {
                if rows.isEmpty {
                    Text("No skills match.").font(.system(size: 13)).foregroundStyle(Theme.secondary).padding(8)
                }
                ForEach(rows, id: \.key) { skill in
                    RowButton { revealInFinder(skill.path) } label: {
                        VStack(spacing: 6) {
                            HStack(spacing: 10) {
                                Text(skill.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                Spacer()
                                Tag(text: skill.origin)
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
                    .help("Reveal in Finder")
                }
            }
        }
        .scrollIndicators(.never)
        PanelFooter(text: "Showing \(rows.count) of \(host.allSkills.count)")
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

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 18, weight: .bold)).foregroundStyle(accent ? Theme.accent : Theme.text)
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
