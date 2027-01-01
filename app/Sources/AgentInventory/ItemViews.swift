import SwiftUI

/// The lists that have no skill folder.
enum ItemKind: CaseIterable, Hashable {
    case agents, commands, plugins, hooks, mcp, tools

    /// The ones an agent's detail previews, in the same order for all. Only Claude Code has the last two.
    static let inDetail: [ItemKind] = [.agents, .mcp, .hooks, .commands, .plugins]

    /// Whether the items say which agent they belong to.
    var hasHosts: Bool { self == .agents || self == .mcp || self == .hooks }

    func title(_ tr: Tr) -> String {
        switch self {
        case .agents: return tr("Agents and subagents", "Agentes y subagentes")
        case .commands: return tr("Commands", "Comandos")
        case .plugins: return "Plugins"
        case .hooks: return "Hooks"
        case .mcp: return tr("MCP servers", "Servidores MCP")
        case .tools: return tr("CLI tools", "Herramientas CLI")
        }
    }

    /// The title in lower case, but for acronyms such as MCP.
    func titleInSentence(_ tr: Tr) -> String {
        title(tr).split(separator: " ").map { $0 == $0.uppercased() ? String($0) : $0.lowercased() }
            .joined(separator: " ")
    }

    /// Where the items come from, for the list's subtitle.
    func owner(_ tr: Tr) -> String {
        switch self {
        case .commands, .plugins: return "Claude Code"
        case .agents, .mcp, .hooks: return tr("All agents", "Todos los agentes")
        case .tools: return tr("Found on this Mac", "Encontradas en este Mac")
        }
    }
}

/// The file an item comes from, to group a list by it.
struct ItemPlace: Hashable {
    let title: String
    let scope: String
    /// Short form of `path`: from the home folder, or from the project.
    let file: String
    let path: String
    let isProject: Bool
}

/// One row of those lists.
struct Item: Identifiable {
    let id: String
    let name: String
    let tag: String
    let trailing: String
    let detail: String
    var place: ItemPlace? = nil

    /// Without a place, the source at the start of the id says it.
    var isFromProject: Bool { place?.isProject ?? id.hasPrefix("project: ") }

    func matches(_ query: String) -> Bool {
        let text = query.trimmingCharacters(in: .whitespaces)
        return text.isEmpty || [name, tag, detail].contains { $0.localizedCaseInsensitiveContains(text) }
    }
}

extension Inventory {
    /// `host` limits agents, MCP servers and hooks to that host's; the other lists have a single owner.
    func items(_ kind: ItemKind, _ tr: Tr, host: String? = nil) -> [Item] {
        let rows: [Item]
        switch kind {
        case .agents:
            rows = (host.map(agents(of:)) ?? agents).map { a in
                let tools = (a.tools ?? "").split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                let toolLine = tools.isEmpty ? tr("Tools: all", "Herramientas: todas")
                    : tr("Tools: ", "Herramientas: ") + tools.joined(separator: ", ")
                // Grok Build and OpenCode have permissions instead of a list of tools.
                let hasTools = a.agent == nil || a.agent == "Gemini CLI"
                return Item(id: "\(a.source)|\(a.name)", name: a.name, tag: tr.value(a.source),
                            trailing: tr.value(a.model),
                            detail: [a.desc ?? "", hasTools ? toolLine : ""].filter { !$0.isEmpty }.joined(separator: "\n"))
            }
        case .commands:
            rows = (commands ?? []).map { c in
                Item(id: "\(c.source)|\(c.name)", name: "/\(c.name)", tag: tr.value(c.source), trailing: "", detail: c.desc ?? "")
            }
        case .plugins:
            rows = plugins.map { p in
                let parts = [("skills", p.skills), (tr("agents", "agentes"), p.agents),
                             (tr("commands", "comandos"), p.commands),
                             ("hooks", p.hooks), ("MCP", p.mcp)]
                    .compactMap { label, n in (n ?? 0) > 0 ? "\(n ?? 0) \(label)" : nil }
                let on = p.enabled.lowercased() != "no"
                return Item(id: p.name, name: p.name,
                            tag: on ? tr("enabled", "activado") : tr("off", "desactivado"), trailing: p.version,
                            detail: parts.isEmpty ? tr("No skills, agents or hooks", "Sin skills, agentes ni hooks")
                                : parts.joined(separator: " · "))
            }
        case .hooks:
            rows = (host.map(hooks(of:)) ?? hooks).map { h in
                let off = h.enabled == false ? tr("off", "desactivado") : nil
                let project = h.project.flatMap { $0.isEmpty ? nil : $0 }
                let source = h.source ?? ""
                return Item(id: "\(source)|\(h.event)|\(h.matcher ?? "")", name: h.event,
                            tag: off ?? project ?? (source.hasPrefix("plugin: ") ? tr.value(source) : "general"),
                            trailing: h.type ?? "",
                            // "*" is every tool, the same as no matcher.
                            detail: h.matcher == "*" ? "" : h.matcher ?? "",
                            place: h.file.map { place(host ?? displayName(of: h.agent ?? "Claude Code"), file: $0, project: project, tr) })
            }
        case .mcp:
            rows = (host.map(mcp(of:)) ?? mcp).map { m in
                let off = m.enabled == false ? tr("off", "desactivado") : nil
                let project = m.project.flatMap { $0.isEmpty ? nil : $0 }
                return Item(id: "\(m.source ?? "")|\(m.name)", name: m.name,
                            tag: off ?? project ?? "general",
                            trailing: m.type ?? "", detail: m.summary,
                            place: place(host ?? displayName(of: m.agent ?? "Claude Code"), file: m.file ?? "", project: project, tr))
            }
        case .tools:
            rows = tools.filter(\.installed).map { t in
                Item(id: t.name, name: t.name, tag: "", trailing: t.versionNumber, detail: "")
            }
        }
        // Two projects with the same name, or a plugin installed in two scopes, can repeat an id.
        var seen: [String: Int] = [:]
        return rows.map { row in
            seen[row.id, default: 0] += 1
            guard let copy = seen[row.id], copy > 1 else { return row }
            return Item(id: "\(row.id)#\(copy)", name: row.name, tag: row.tag, trailing: row.trailing,
                        detail: row.detail, place: row.place)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

extension Inventory {
    private func place(_ host: String, file path: String, project: String?, _ tr: Tr) -> ItemPlace {
        var file = (path as NSString).abbreviatingWithTildeInPath
        // Inside the project's folder only what follows it matters; ~/.claude.json also holds project servers.
        if let project, let range = path.range(of: "/\(project)/", options: .backwards) {
            file = String(path[range.upperBound...])
        }
        return ItemPlace(title: "\(host) · \(project ?? "General")",
                         scope: project == nil ? tr("In every session", "En todas las sesiones")
                             : tr("Only inside this project", "Solo dentro de este proyecto"),
                         file: file, path: path, isProject: project != nil)
    }
}

extension Inventory.Mcp {
    /// Only the target's name and how many env vars, as the scanner promises.
    var summary: String {
        var parts: [String] = []
        if let target, !target.isEmpty { parts.append(target) }
        if let envVars, envVars > 0 { parts.append("\(envVars) env") }
        return parts.joined(separator: " · ")
    }
}

extension Inventory.Tool {
    /// The version in a `--version` line, or nothing: some tools answer with an error or a dated log line.
    var versionNumber: String {
        let number = (version ?? "").split(whereSeparator: \.isWhitespace).map(String.init).first {
            $0.range(of: #"^v?\d+(\.\d+)*([-+_][A-Za-z0-9.]+)?$"#, options: .regularExpression) != nil
        }
        return String((number ?? "").drop { $0 == "v" })
    }
}

/// A card in an agent's detail with the first few items and a way to the full list.
struct ItemsPreview: View {
    @Environment(\.tr) private var tr
    let kind: ItemKind
    let items: [Item]
    let host: String
    @Binding var route: Route

    var body: some View {
        Card(padding: EdgeInsets(top: 12, leading: 8, bottom: 6, trailing: 8)) {
            SectionTitle(title: kind.title(tr)) {
                if items.count > 3 {
                    Button(tr("Show all \(items.count)", "Ver los \(items.count)")) {
                        route = .items(kind, host: host)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.accent)
                }
            }
            ForEach(firstItems) { item in
                RowButton { route = .items(kind, host: host) } label: { ItemContent(item: item, lines: 1) }
            }
        }
    }

    /// The ones loaded in every session go first: a project's only load inside it.
    private var firstItems: [Item] {
        Array((items.filter { !$0.isFromProject } + items.filter(\.isFromProject)).prefix(3))
    }
}

/// Every item of one kind, filterable; a row opens to its full description.
struct ItemsView: View {
    @Environment(\.tr) private var tr
    let inventory: Inventory
    let kind: ItemKind
    /// The host whose detail opened the list, to go back to it; nil from the overview.
    let host: String?
    @Binding var route: Route
    @State private var query = ""
    @State private var open: Set<String> = []
    @FocusState private var searching: Bool

    var body: some View {
        let all = inventory.items(kind, tr, host: host)
        let rows = all.filter { $0.matches(query) }
        DetailHeader(title: kind.title(tr), subtitle: "\(kind.hasHosts ? host ?? kind.owner(tr) : kind.owner(tr)) · \(all.count)",
                     back: { route = host.map(Route.host) ?? .tab(.overview) }) { EmptyView() }
        SearchField(text: $query, prompt: tr("Filter", "Filtrar") + " " + kind.titleInSentence(tr),
                    focus: $searching)
        ScrollView {
            VStack(spacing: 10) {
                let loose = rows.filter { $0.place == nil }
                if rows.isEmpty || !loose.isEmpty {
                    Card(padding: EdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8)) {
                        if rows.isEmpty {
                            Text(tr("Nothing matches.", "Nada coincide."))
                                .font(.system(size: 13)).foregroundStyle(Theme.secondary).padding(8)
                        }
                        list(loose)
                    }
                }
                ForEach(places(of: rows), id: \.self) { place in
                    Card(padding: EdgeInsets(top: 12, leading: 8, bottom: 6, trailing: 8)) {
                        GroupHeader(title: place.title, scope: place.scope, file: place.file, path: place.path)
                        list(rows.filter { $0.place == place })
                    }
                }
            }
        }
        .scrollIndicators(.never)
        PanelFooter(text: tr("Showing \(rows.count) of \(all.count)", "Mostrando \(rows.count) de \(all.count)"))
    }

    private func list(_ rows: [Item]) -> some View {
        ForEach(rows) { item in
            ItemRow(item: item, expanded: open.contains(item.id)) { open.formSymmetricDifference([item.id]) }
        }
    }

    /// General files first, then the projects' by name.
    private func places(of rows: [Item]) -> [ItemPlace] {
        Set(rows.compactMap(\.place)).sorted {
            $0.isProject != $1.isProject ? $1.isProject : ($0.title, $0.path) < ($1.title, $1.path)
        }
    }
}

/// An item with its tag and the start of its description; a click shows the rest.
struct ItemRow: View {
    @Environment(\.tr) private var tr
    let item: Item
    let expanded: Bool
    let toggle: () -> Void

    var body: some View {
        if item.detail.isEmpty {
            ItemContent(item: item, lines: 1).padding(8)
        } else {
            RowButton(action: toggle) { ItemContent(item: item, lines: expanded ? nil : 2) }
                .help(expanded ? tr("Click to collapse", "Pulsa para plegar")
                      : tr("Click to show the full text", "Pulsa para ver el texto completo"))
        }
    }
}

/// What a row of an item shows, with its description cut to a number of lines.
struct ItemContent: View {
    let item: Item
    let lines: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Text(item.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                Spacer()
                if !item.tag.isEmpty { Tag(text: item.tag) }
                if !item.trailing.isEmpty {
                    Text(item.trailing)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.secondary)
                }
            }
            if !item.detail.isEmpty {
                Text(item.detail)
                    .font(.system(size: 12)).foregroundStyle(Theme.secondary)
                    .lineLimit(lines)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
