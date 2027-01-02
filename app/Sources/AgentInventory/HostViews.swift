import SwiftUI

/// One host: the same four numbers for all, its heaviest skills, what it reads from others and its lists.
struct HostDetailView: View {
    @Environment(\.tr) private var tr
    let inventory: Inventory
    let host: Host
    @Binding var route: Route

    var body: some View {
        HStack(spacing: 8) {
            DetailHeader(title: tr.value(host.name), subtitle: subtitle, back: { route = .tab(.overview) }) {
                HostTile(name: host.name, size: 40)
            }
            TokenChip(inventory: inventory, host: host, fill: Theme.raised)
        }
        ScrollView {
            VStack(spacing: 10) {
                stats
                if !host.allSkills.isEmpty { heaviest }
                if !borrowed.isEmpty || !borrowedAgents.isEmpty || !borrowedHooks.isEmpty || !borrowedMcp.isEmpty
                    || !inventory.borrowedPlugins(of: host).isEmpty { alsoReads }
                ForEach(ItemKind.inDetail.filter { $0.hasHosts || host.isClaudeCode }, id: \.self) { kind in
                    let items = inventory.items(kind, tr, host: host.name)
                    if !items.isEmpty { ItemsPreview(kind: kind, items: items, host: host.name, route: $route) }
                }
            }
        }
        .scrollIndicators(.never)
        PanelFooter(text: tr("Tokens: skill descriptions loaded in every session",
                             "Tokens: lo que ocupan las skills en cada sesión"))
    }

    /// Everything within the agent's reach, its own or read from other folders, and how much of it loads always.
    var stats: some View {
        HStack(alignment: .top, spacing: 8) {
            countTile("Skills", inventory.skillCount(of: host), note: builtInNote)
            countTile(tr("Agents", "Agentes"), inventory.agentCount(of: host))
            countTile("MCP", inventory.mcpCount(of: host), note: mcpNote, help: mcpHelp)
            countTile("Hooks", inventory.hookCount(of: host))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Without a count, a dash: the scanner does not read those files, which is not the same as having none.
    private func countTile(_ title: String, _ count: ItemCount?, note: String? = nil, help: String? = nil) -> StatTile {
        let total = count?.total ?? 0
        return StatTile(title: title, value: count.map { "\($0.total)" } ?? "–", color: total > 0 ? Theme.text : Theme.label,
                        valueHelp: help ?? (count == nil
                            ? tr("Agent Inventory does not read them for this agent yet",
                                 "Agent Inventory todavía no los lee para este agente")
                            : tr("Total available, including what it reads from other folders",
                                 "Total disponible, contando lo que lee de otras carpetas")),
                        general: total > 0 ? count?.general : nil, note: note, inProjects: count?.inProjects ?? 0)
    }

    /// Where each agent keeps its global configuration.
    private static let folders = [
        "Claude Code": "~/.claude", "Cursor": "~/.cursor", "Grok Build": "~/.cursor", "Cursor CLI": "~/.cursor",
        "Grok Build CLI": "~/.grok",
        "Gemini CLI": "~/.gemini",
        "Antigravity CLI": "~/.gemini/config",
        "OpenCode": "~/.config/opencode", "Codex": "~/.codex",
    ]

    /// How many of the general skills come with the agent, if any do.
    private var builtInNote: String? {
        guard host.builtInCount > 0 else { return nil }
        return tr("(\(host.builtInCount) built-in)", "(\(host.builtInCount) integrada\(host.builtInCount == 1 ? "" : "s"))")
    }

    private var subtitle: String {
        [host.version.map { "v\($0)" }, Self.folders[host.name]]
            .compactMap { $0 }.joined(separator: " · ")
            .ifEmpty(tr("Skills only", "Solo skills"))
    }

    /// The skills the token count adds up, or the project ones if there are no others.
    private var loaded: [Inventory.Skill] { host.skills.isEmpty ? host.projectSkills : host.skills }

    private var borrowed: [BorrowedSkills] { inventory.borrowedSkills(of: host) }

    private var borrowedAgents: [Inventory.Agent] { inventory.borrowedAgents(of: host) }

    private var borrowedMcp: [Inventory.Mcp] { inventory.borrowedMcp(of: host) }

    /// Grok Build's CLI keeps its servers in a TOML file, which the scanner cannot read.
    private var mcpNote: String? { host.name == Inventory.grokCLI ? tr("+ its own", "+ los suyos") : nil }

    private var mcpHelp: String? {
        guard host.name == Inventory.grokCLI else { return nil }
        return tr("A name repeated in several files counts once. Agent Inventory does not read the servers in ~/.grok/config.toml yet",
                  "Un nombre repetido en varios archivos cuenta una vez. Agent Inventory todavía no lee los servidores de ~/.grok/config.toml")
    }

    private var borrowedHooks: [Inventory.Hook] { inventory.borrowedHooks(of: host) }

    /// Skills, agents and hooks this agent has without a copy of its own.
    private var alsoReads: some View {
        Card(padding: EdgeInsets(top: 12, leading: 8, bottom: 6, trailing: 8)) {
            SectionTitle(tr("Also reads", "También lee"))
            ForEach(borrowed) { group in
                let count = "\(group.skills.count) skill\(group.skills.count == 1 ? "" : "s")"
                let projects = Set(group.skills.map { $0.origin.replacingOccurrences(of: "project: ", with: "") }).sorted()
                ResultRow(name: group.folder,
                          detail: group.inProjects ? tr("In ", "En ") + projects.joined(separator: ", ")
                              : tr("In every session", "En todas las sesiones"),
                          trailing: count)
                    .padding(8)
                    .help(ownerHelp(group))
            }
            ForEach([nil, Inventory.grokCLI], id: \.self) { owner in
                let agents = borrowedAgents.filter { $0.agent == owner }
                let folder = owner == nil ? ".claude/agents" : ".grok/agents"
                agentsRow(agents.filter { !$0.isFromProject }, folder: "~/" + folder)
                agentsRow(agents.filter(\.isFromProject), folder: folder)
            }
            ForEach(["settings.json", "settings.local.json"], id: \.self) { file in
                hooksRow(borrowedHooks.filter { $0.source == file }, file: "~/.claude/" + file)
            }
            hooksRow(borrowedHooks.filter(\.isFromProject), file: ".claude/settings.json")
            ForEach(mcpFiles, id: \.name) { mcpRow($0.servers, file: $0.name) }
            ForEach(inventory.borrowedPlugins(of: host)) { pluginRow($0) }
        }
    }

    /// Its borrowed servers by file: "~/.claude.json", or ".mcp.json" inside projects.
    private var mcpFiles: [(name: String, servers: [Inventory.Mcp])] {
        Dictionary(grouping: borrowedMcp) { ($0.source ?? "").components(separatedBy: " · ").last ?? "" }
            .map { (name: $0.key.hasPrefix("project: ") ? ".mcp.json" : $0.key, servers: $0.value) }
            .reduce(into: [String: [Inventory.Mcp]]()) { $0[$1.name, default: []] += $1.servers }
            .sorted { $0.key > $1.key }.map { (name: $0.key, servers: $0.value) }
    }

    private func pluginRow(_ plugin: BorrowedPlugin) -> some View {
        let agents = plugin.agents.count == 1 ? tr("agent", "agente") : tr("agents", "agentes")
        let parts = [(plugin.skills.count == 1 ? "skill" : "skills", plugin.skills.count), (agents, plugin.agents.count),
                     (plugin.hooks.count == 1 ? "hook" : "hooks", plugin.hooks.count), ("MCP", plugin.mcp.count)]
        return ResultRow(name: "Plugin \(plugin.name)",
                         detail: parts.filter { $0.1 > 0 }.map { "\($0.1) \($0.0)" }.joined(separator: " · "),
                         trailing: "")
            .padding(8)
            .help(tr("Installed for Claude Code and turned on there", "Instalado para Claude Code y activado allí"))
    }

    private func mcpRow(_ servers: [Inventory.Mcp], file: String) -> some View {
        let projects = Set(servers.compactMap(\.project).filter { !$0.isEmpty }).sorted()
        return ResultRow(name: file,
                         detail: projects.isEmpty ? tr("In every session", "En todas las sesiones")
                             : tr("In ", "En ") + projects.joined(separator: ", "),
                         trailing: "\(servers.count) MCP")
            .padding(8)
            .help(servers.map(\.name).joined(separator: ", "))
    }

    private func ownerHelp(_ group: BorrowedSkills) -> String {
        // No agent lists the folder: only a skills.json names it, and the owner is its path.
        if group.owner.hasPrefix("~") || group.owner.hasPrefix("/") {
            return tr("Folder named in skills.json", "Carpeta indicada en skills.json")
        }
        // The owner is the same for ~/.agents and for the .agents of a project, so it cannot name either.
        if group.owner == "Shared folder ~/.agents" {
            return tr("Folder shared by several agents", "Carpeta compartida entre agentes")
        }
        return tr("Folder of ", "Carpeta de ") + tr.value(group.owner)
    }

    @ViewBuilder
    private func agentsRow(_ agents: [Inventory.Agent], folder: String) -> some View {
        if !agents.isEmpty {
            let projects = Set(agents.filter(\.isFromProject).map { String($0.source.dropFirst("project: ".count)) }).sorted()
            ResultRow(name: folder,
                      detail: projects.isEmpty ? tr("In every session", "En todas las sesiones")
                          : tr("In ", "En ") + projects.joined(separator: ", "),
                      trailing: agents.count == 1 ? tr("1 agent", "1 agente")
                          : tr("\(agents.count) agents", "\(agents.count) agentes"))
                .padding(8)
                .help(agents.map(\.name).joined(separator: ", "))
        }
    }

    @ViewBuilder
    private func hooksRow(_ hooks: [Inventory.Hook], file: String) -> some View {
        if !hooks.isEmpty {
            let projects = Set(hooks.compactMap(\.project).filter { !$0.isEmpty }).sorted()
            // Grok Build's app has a setting and its CLI a key; nothing says that Cursor CLI has either.
            let isGrokCLI = host.name == Inventory.grokCLI
            let canTurnOff = host.name != Inventory.cursorCLI
            ResultRow(name: file,
                      detail: (projects.isEmpty ? tr("In every session", "En todas las sesiones")
                          : tr("In ", "En ") + projects.joined(separator: ", "))
                          + (canTurnOff ? tr(" · can be turned off", " · se puede desactivar") : ""),
                      trailing: "\(hooks.count) hook\(hooks.count == 1 ? "" : "s")")
                .padding(8)
                .help(!canTurnOff ? "" : isGrokCLI
                    ? tr("On by default. To turn it off: hooks = false in the compat tables of ~/.grok/config.toml",
                         "Activado por defecto. Para quitarlo: hooks = false en las tablas compat de ~/.grok/config.toml")
                    : tr("On by default. To turn it off: Agents > Third-Party Imports, in its settings",
                                      "Activado por defecto. Para quitarlo: Agents > Third-Party Imports, en sus ajustes"))
        }
    }

    private var heaviest: some View {
        Card(padding: EdgeInsets(top: 12, leading: 8, bottom: 6, trailing: 8)) {
            SectionTitle(title: tr("Heaviest skills", "Skills más pesadas")) {
                Button(tr("Show all", "Ver todas")) {
                    route = .skills(host.name)
                }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.accent)
            }
            ForEach(loaded.sorted { $0.tokens > $1.tokens }.prefix(3), id: \.key) { skill in
                RowButton { revealInFinder(skill.path) } label: {
                    HStack(spacing: 10) {
                        Text(skill.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        Spacer()
                        Tag(text: tr.value(skill.origin))
                        Text("\(skill.tokens) tok")
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(Theme.mono)
                            .frame(width: 56, alignment: .trailing)
                    }
                }
                .help(tr("Reveal in Finder", "Mostrar en Finder"))
            }
        }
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
                     subtitle: subtitle,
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
        let groups = SkillGroup.groups(rows, tr)
        let maxTokens = max(host.allSkills.map(\.tokens).max() ?? 1, 1)
        ScrollView {
            VStack(spacing: 10) {
                if rows.isEmpty {
                    Card {
                        Text(tr("No skills match.", "Ninguna skill coincide."))
                            .font(.system(size: 13)).foregroundStyle(Theme.secondary).padding(8)
                    }
                }
                ForEach(groups) { group in
                    Card(padding: EdgeInsets(top: 12, leading: 8, bottom: 6, trailing: 8)) {
                        GroupHeader(title: "\(group.title) · \(group.skills.count)", scope: group.scope,
                                    file: group.folder, path: group.path)
                        ForEach(group.skills, id: \.key) { skill in
                            row(skill, showsOrigin: !group.isProject, maxTokens: maxTokens)
                        }
                    }
                }
            }
        }
        .scrollIndicators(.never)
        PanelFooter(text: rows.count == host.allSkills.count
                    ? tr("Click a skill to see it in Finder", "Pulsa una skill para verla en Finder")
                    : tr("Showing \(rows.count) of \(host.allSkills.count)",
                         "Mostrando \(rows.count) de \(host.allSkills.count)"))
    }

    private var subtitle: String {
        var parts = [tr.value(host.name)]
        if !host.skills.isEmpty { parts.append(tr("\(host.skills.count) always on", "\(host.skills.count) siempre activas")) }
        if !host.projectSkills.isEmpty {
            parts.append(tr("\(host.projectSkills.count) in projects", "\(host.projectSkills.count) en proyectos"))
        }
        return parts.joined(separator: " · ")
    }

    private func row(_ skill: Inventory.Skill, showsOrigin: Bool, maxTokens: Int) -> some View {
        RowButton { revealInFinder(skill.path) } label: {
            VStack(spacing: 6) {
                HStack(spacing: 10) {
                    Text(skill.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    Spacer()
                    if showsOrigin { Tag(text: tr.value(skill.origin)) }
                    Text("\(skill.tokens) tok")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.mono)
                        .frame(width: 56, alignment: .trailing)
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

    private var visible: [Inventory.Skill] {
        let text = query.trimmingCharacters(in: .whitespaces)
        let list = text.isEmpty ? host.allSkills : host.allSkills.filter { $0.name.localizedCaseInsensitiveContains(text) }
        switch order {
        case .tokens: return list.sorted { $0.tokens != $1.tokens ? $0.tokens > $1.tokens : $0.name < $1.name }
        case .name: return list.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }
}

/// Title of a group of a list: what it is, the file or folder it comes from and when it loads.
struct GroupHeader: View {
    let title: String
    let scope: String
    let file: String
    let path: String

    var body: some View {
        SectionTitle(title: title) {
            Text(file)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Theme.secondary)
                .lineLimit(1).truncationMode(.middle)
                .help(path)
        }
        Text(scope).font(.system(size: 12)).foregroundStyle(Theme.secondary)
            .padding(.horizontal, 8).padding(.bottom, 4)
    }
}

/// The skills of one folder, so the list says where each comes from and when it loads.
struct SkillGroup: Identifiable {
    let path: String
    let title: String
    let scope: String
    /// Short form of `path`: from the home folder, or from the project.
    let folder: String
    let isProject: Bool
    var skills: [Inventory.Skill]

    var id: String { path }

    /// Keeps the order of the skills; folders that load in every session go before the projects.
    static func groups(_ skills: [Inventory.Skill], _ tr: Tr) -> [SkillGroup] {
        var groups: [String: SkillGroup] = [:]
        for skill in skills {
            let path = skill.path.map { (($0 as NSString).deletingLastPathComponent as NSString).deletingLastPathComponent }
                ?? skill.origin
            groups[path, default: make(path, origin: skill.origin, tr)].skills.append(skill)
        }
        return groups.values.sorted {
            if $0.isProject != $1.isProject { return $1.isProject }
            if $0.skills.count != $1.skills.count { return $0.skills.count > $1.skills.count }
            return $0.path < $1.path
        }
    }

    private static func make(_ path: String, origin: String, _ tr: Tr) -> SkillGroup {
        let always = tr("Loaded in every session", "Se cargan en todas las sesiones")
        let short = (path as NSString).abbreviatingWithTildeInPath
        if origin.hasPrefix("project: ") {
            return SkillGroup(path: path, title: String(origin.dropFirst(9)),
                              scope: tr("Only inside this project", "Solo dentro de este proyecto"),
                              folder: (path as NSString).pathComponents.suffix(2).joined(separator: "/"),
                              isProject: true, skills: [])
        }
        if origin.hasPrefix("plugin: ") {
            return SkillGroup(path: path, title: "Plugin \(origin.dropFirst(8))", scope: always, folder: "",
                              isProject: false, skills: [])
        }
        let builtIn = path.hasSuffix("/skills-cursor") || path.hasSuffix("/.grok/bundled/skills") || path.hasSuffix("/builtin/skills")
        return SkillGroup(path: path, title: builtIn ? tr("Built-in", "Integradas") : tr("General", "Generales"),
                          scope: always, folder: short, isProject: false, skills: [])
    }
}

/// A number next to its title, in a band of its own, and what it is made of below.
struct StatTile: View {
    @Environment(\.tr) private var tr
    @Environment(\.cardFill) private var fill
    @Environment(\.bandFill) private var band
    @Environment(\.cardStroke) private var stroke
    let title: String
    let value: String
    var color: Color = Theme.text
    var valueHelp = ""
    /// Items that load in every session.
    var general: Int? = nil
    var note: String? = nil
    /// Extra items that only load inside a project, in a line of their own.
    var inProjects = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(title).font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.strong)
                Spacer(minLength: 0)
                Text(value).font(.system(size: 14, weight: .medium)).monospacedDigit().foregroundStyle(color)
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(band)
            .help(valueHelp)
            details.padding(.horizontal, 10).padding(.vertical, 8)
        }
        .lineLimit(1).minimumScaleFactor(0.85)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(fill)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(stroke))
        .accessibilityElement(children: .combine)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let general {
                Text(tr("\(general) general", "\(general) general\(general == 1 ? "" : "es")"))
                    .font(.system(size: 12)).foregroundStyle(Theme.secondary)
                    .help(tr("They load in every session", "Se cargan en todas las sesiones"))
            }
            if let note { Text(note).font(.system(size: 12)).foregroundStyle(Theme.secondary) }
            if inProjects > 0 {
                Text(tr("\(inProjects) in projects", "\(inProjects) en proyectos"))
                    .font(.system(size: 12)).foregroundStyle(Theme.secondary)
                    .help(tr("They only load inside their project", "Solo se cargan dentro de su proyecto"))
            }
        }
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
