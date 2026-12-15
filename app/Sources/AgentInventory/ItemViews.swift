import SwiftUI

/// The Claude Code lists that have no skill folder: subagents, commands and plugins.
enum ItemKind: CaseIterable, Hashable {
    case agents, commands, plugins

    func title(_ tr: Tr) -> String {
        switch self {
        case .agents: return tr("Agents and subagents", "Agentes y subagentes")
        case .commands: return tr("Commands", "Comandos")
        case .plugins: return "Plugins"
        }
    }
}

/// One row of those lists.
struct Item: Identifiable {
    let id: String
    let name: String
    let tag: String
    let trailing: String
    let detail: String

    func matches(_ query: String) -> Bool {
        let text = query.trimmingCharacters(in: .whitespaces)
        return text.isEmpty || [name, tag, detail].contains { $0.localizedCaseInsensitiveContains(text) }
    }
}

extension Inventory {
    func items(_ kind: ItemKind, _ tr: Tr) -> [Item] {
        let rows: [Item]
        switch kind {
        case .agents:
            rows = agents.map { a in
                let tools = (a.tools ?? "").split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                let toolLine = tools.isEmpty ? tr("Tools: all", "Herramientas: todas")
                    : tr("Tools: ", "Herramientas: ") + tools.joined(separator: ", ")
                return Item(id: "\(a.source)|\(a.name)", name: a.name, tag: tr.value(a.source),
                            trailing: tr.value(a.model),
                            detail: [a.desc ?? "", toolLine].filter { !$0.isEmpty }.joined(separator: "\n"))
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
        }
        // Two projects with the same name, or a plugin installed in two scopes, can repeat an id.
        var seen: [String: Int] = [:]
        return rows.map { row in
            seen[row.id, default: 0] += 1
            guard let copy = seen[row.id], copy > 1 else { return row }
            return Item(id: "\(row.id)#\(copy)", name: row.name, tag: row.tag, trailing: row.trailing,
                        detail: row.detail)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

/// A card in the Claude Code detail with the first few items and a way to the full list.
struct ItemsPreview: View {
    @Environment(\.tr) private var tr
    let kind: ItemKind
    let items: [Item]
    @Binding var route: Route

    var body: some View {
        Card(padding: EdgeInsets(top: 12, leading: 8, bottom: 6, trailing: 8)) {
            SectionTitle(title: kind.title(tr)) {
                Button(tr("Show all \(items.count)", "Ver los \(items.count)")) { route = .items(kind) }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.accent)
            }
            ForEach(items.prefix(3)) { item in
                RowButton { route = .items(kind) } label: {
                    ResultRow(name: item.name, detail: item.detail.components(separatedBy: "\n").first ?? "",
                              trailing: item.trailing)
                }
            }
        }
    }
}

/// Every item of one kind, filterable; a row opens to its full description.
struct ItemsView: View {
    @Environment(\.tr) private var tr
    let inventory: Inventory
    let kind: ItemKind
    @Binding var route: Route
    @State private var query = ""
    @State private var open: Set<String> = []
    @FocusState private var searching: Bool

    var body: some View {
        let all = inventory.items(kind, tr)
        let rows = all.filter { $0.matches(query) }
        DetailHeader(title: kind.title(tr), subtitle: "Claude Code · \(all.count)",
                     back: { route = .host("Claude Code") }) { EmptyView() }
        SearchField(text: $query, prompt: tr("Filter", "Filtrar") + " " + kind.title(tr).lowercased(),
                    focus: $searching)
        ScrollView {
            Card(padding: EdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8)) {
                if rows.isEmpty {
                    Text(tr("Nothing matches.", "Nada coincide.")).font(.system(size: 13)).foregroundStyle(Theme.secondary).padding(8)
                }
                ForEach(rows) { item in
                    let expanded = open.contains(item.id)
                    RowButton {
                        if expanded { open.remove(item.id) } else { open.insert(item.id) }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 10) {
                                Text(item.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                Spacer()
                                Tag(text: item.tag)
                                if !item.trailing.isEmpty {
                                    Text(item.trailing)
                                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                                        .foregroundStyle(Theme.secondary)
                                }
                            }
                            if !item.detail.isEmpty {
                                Text(item.detail)
                                    .font(.system(size: 12)).foregroundStyle(Theme.secondary)
                                    .lineLimit(expanded ? nil : 2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .help(expanded ? tr("Click to collapse", "Pulsa para plegar")
                          : tr("Click to show the full text", "Pulsa para ver el texto completo"))
                }
            }
        }
        .scrollIndicators(.never)
        PanelFooter(text: tr("Showing \(rows.count) of \(all.count)", "Mostrando \(rows.count) de \(all.count)"))
    }
}
