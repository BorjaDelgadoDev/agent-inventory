import SwiftUI

/// Skills an agent finds twice, by place; then the same skill kept for several agents.
struct DuplicatesView: View {
    @Environment(\.tr) private var tr
    let inventory: Inventory

    var body: some View {
        let clashes = inventory.shownClashes ?? []
        let names = Set(clashes.map(\.name))
        // The same skill for agents that never see each other's copy: normal, worth a look only if they differ.
        let shared = inventory.duplicates.filter { !names.contains($0.name) }
            .sorted { $0.identical != $1.identical ? !$0.identical : $0.name < $1.name }
        if clashes.isEmpty && shared.isEmpty {
            EmptyState(symbol: "checkmark", title: tr("No duplicated skills", "No hay skills duplicadas"),
                       message: tr("No agent finds the same skill twice, and every name is unique.",
                                   "Ningún agente encuentra la misma skill dos veces y cada nombre es único."))
        } else {
            let groups = Dictionary(grouping: clashes, by: \.project)
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(groups.keys.sorted(), id: \.self) { project in
                        ClashPlaceView(inventory: inventory, project: project, clashes: groups[project] ?? [],
                                       expanded: groups.count == 1)
                    }
                    if !shared.isEmpty {
                        SectionTitle(tr("In several agents", "En varios agentes"))
                            .padding(.top, 4)
                        Text(tr("Normal when you use several agents: none sees the other's copy. "
                                + "Copies that differ may be out of date.",
                                "Es normal si usas varios agentes: ninguno ve la copia del otro. "
                                + "Las copias que difieren pueden estar desactualizadas."))
                            .font(.system(size: 12)).foregroundStyle(Theme.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                        ForEach(shared, id: \.name) { DuplicateCard(inventory: inventory, group: $0) }
                    }
                }
            }
            .scrollIndicators(.never)
        }
    }
}

extension Inventory {
    /// "in my-project", "in 2 projects", "in your global folders" or both.
    static func clashPlaces(_ clashes: [Clash], _ tr: Tr) -> String {
        let projects = Set(clashes.map(\.project)).filter { !$0.isEmpty }.sorted()
        var parts: [String] = []
        if projects.count == 1 {
            parts.append(tr("in \(projects[0])", "en \(projects[0])"))
        } else if projects.count > 1 {
            parts.append(tr("in \(projects.count) projects", "en \(projects.count) proyectos"))
        }
        if clashes.contains(where: { $0.project.isEmpty }) {
            parts.append(tr("in your global folders", "en tus carpetas generales"))
        }
        return parts.joined(separator: tr(" and ", " y "))
    }
}

/// The duplicated skills of one place: which copy each agent uses, then every skill once with its copies.
struct ClashPlaceView: View {
    @Environment(\.tr) private var tr
    let inventory: Inventory
    /// Empty for the ones found in every session.
    let project: String
    let clashes: [Inventory.Clash]
    /// Open from the start when it is the only place; with more, each one is closed so all of them show.
    @State var expanded: Bool

    private struct SkillCopies: Identifiable {
        let name: String
        let identical: Bool
        let copies: [Inventory.Clash.Copy]
        var id: String { name }
    }

    var body: some View {
        Card(padding: EdgeInsets(top: 14, leading: 16, bottom: 8, trailing: 16)) {
            let skills = skills
            let count = skills.count
            Text(tr("\(count) duplicated skill\(count == 1 ? "" : "s") ",
                    "\(count) skill\(count == 1 ? "" : "s") duplicada\(count == 1 ? "" : "s") ")
                 + Inventory.clashPlaces(clashes, tr))
                .font(.system(size: 14, weight: .semibold))
            note(project.isEmpty
                 ? tr("They are in more than one of your global folders.",
                      "Están en más de una de tus carpetas generales.")
                 : tr("There is more than one copy within reach of the project. This is the one each agent uses there:",
                      "Hay más de una copia al alcance del proyecto. Esta es la que usa allí cada agente:"),
                 Theme.secondary)
            VStack(spacing: 8) {
                ForEach(agents, id: \.self) { agent in
                    let use = use(of: agent)
                    HStack(spacing: 8) {
                        HostTile(name: inventory.displayName(of: agent), size: 22)
                        Text(inventory.displayName(of: agent)).font(.system(size: 13, weight: .medium))
                        Spacer()
                        Text(use.text).font(.system(size: 12)).foregroundStyle(use.color)
                    }
                }
            }
            .padding(.top, 12)
            if agentsDisagree {
                note(tr("They don't all use the same copy, and the copies differ: the same skill may not behave "
                        + "the same in each agent.",
                        "No todos usan la misma copia y no son iguales: la misma skill puede comportarse distinto "
                        + "en cada agente."), Theme.warning)
                    .padding(.top, 8)
            }
            RowButton(action: { expanded.toggle() }) {
                HStack {
                    Text(expanded ? tr("Hide the skills", "Ocultar las skills")
                         : count == 1 ? tr("See the skill", "Ver la skill")
                         : tr("See the \(count) skills", "Ver las \(count) skills"))
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.accent)
                    Spacer()
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.label)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, -8).padding(.top, 8)
            if expanded { ForEach(skills) { skillRow($0) } }
        }
    }

    private func skillRow(_ skill: SkillCopies) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(skill.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                Spacer()
                Tag(text: skill.identical ? tr("Identical", "Idénticas") : tr("Different", "Distintas"),
                    kind: skill.identical ? .accent : .warning)
            }
            ForEach(Array(skill.copies.enumerated()), id: \.offset) { _, copy in copyRow(copy) }
        }
        .padding(.vertical, 8)
    }

    private func note(_ text: String, _ color: Color) -> some View {
        Text(text).font(.system(size: 12)).foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 4)
    }

    private func copyRow(_ copy: Inventory.Clash.Copy) -> some View {
        HStack(spacing: 8) {
            if !project.isEmpty {
                Text(copy.isGlobal ? tr("Global", "General") : tr("Project", "Proyecto"))
                    .font(.system(size: 12)).frame(width: 56, alignment: .leading)
            }
            Text(copy.folder).font(.system(size: 12, design: .monospaced)).lineLimit(1)
            Spacer()
            Text(copy.modified).font(.system(size: 12, design: .monospaced))
                .help(tr("Last modified", "Última modificación"))
            Button { revealInFinder(copy.path) } label: {
                Image(systemName: "folder").font(.system(size: 12))
            }
            .buttonStyle(GhostButtonStyle())
            .disabled(copy.path == nil)
            .help(tr("Reveal in Finder", "Mostrar en Finder"))
            .accessibilityLabel(tr("Reveal \(copy.folder) in Finder", "Mostrar \(copy.folder) en Finder"))
        }
        .foregroundStyle(Theme.secondary)
    }

    private var agents: [String] { Set(clashes.map(\.agent)).sorted() }

    /// Each skill once, with the copies its agents see; two linked folders are the same copy.
    private var skills: [SkillCopies] {
        Dictionary(grouping: clashes, by: \.name).map { name, list in
            var copies: [String: Inventory.Clash.Copy] = [:]
            for copy in list.flatMap(\.copies) {
                // Prefer the folder that holds the file over one that links to it.
                if copies[copy.realPath] == nil || copy.path == copy.realPath { copies[copy.realPath] = copy }
            }
            return SkillCopies(name: name, identical: list.allSatisfy(\.identical),
                               copies: copies.values.sorted {
                                   $0.isGlobal != $1.isGlobal ? $0.isGlobal : $0.folder < $1.folder
                               })
        }
        .sorted { $0.name < $1.name }
    }

    private func use(of agent: String) -> (text: String, color: Color) {
        let own = clashes.filter { $0.agent == agent }
        switch own.first?.outcome {
        case "ignored":
            let used = own.flatMap(\.copies).filter { $0.used == true }
            if !project.isEmpty, used.allSatisfy(\.isGlobal) { return (tr("the global one", "la general"), Theme.text) }
            if !project.isEmpty, !used.contains(where: \.isGlobal) {
                return (tr("the project's", "la del proyecto"), Theme.text)
            }
            let folders = Set(used.map(\.folder))
            return (folders.count == 1 ? folders.first ?? "" : tr("one, depending on the skill", "una, según la skill"),
                    Theme.text)
        case "loaded_twice":
            let extra = own.reduce(0) { $0 + $1.extraTokens }
            return (tr("all of them, ~\(extra) extra tokens", "todas, ~\(extra) tokens de más"), Theme.warning)
        default:
            return (tr("its docs don't say", "su documentación no lo dice"), Theme.secondary)
        }
    }

    /// Two agents use different files for a skill whose copies are not the same.
    private var agentsDisagree: Bool {
        Dictionary(grouping: clashes, by: \.name).values.contains { list in
            !list.allSatisfy(\.identical)
                && Set(list.flatMap(\.copies).filter { $0.used == true }.map(\.realPath)).count > 1
        }
    }
}

struct DuplicateCard: View {
    @Environment(\.tr) private var tr
    let inventory: Inventory
    let group: Inventory.Duplicate

    var body: some View {
        Card(padding: EdgeInsets(top: 14, leading: 16, bottom: 12, trailing: 10)) {
            HStack {
                Text(group.name).font(.system(size: 14, weight: .semibold))
                Spacer()
                Tag(text: group.identical ? tr("Identical", "Idénticas") : tr("Different", "Distintas"),
                    kind: group.identical ? .accent : .warning)
            }
            .padding(.trailing, 6)
            Text(group.identical
                 ? tr("\(group.count) copies · safe to keep one.", "\(group.count) copias · puedes quedarte con una.")
                 : tr("Same name in \(group.count) places, the files don't match.",
                      "Mismo nombre en \(group.count) sitios, los ficheros no coinciden."))
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 4)
                .padding(.bottom, 8)
            ForEach(Array(group.places.enumerated()), id: \.offset) { _, place in
                HStack(spacing: 8) {
                    HostTile(name: inventory.displayName(of: hostName(place.where)), size: 22)
                    Text(tr.value(inventory.displayName(of: place.where))).font(.system(size: 12)).lineLimit(1)
                    Spacer()
                    if !group.identical, let hash = place.hash, !hash.isEmpty {
                        Text(String(hash.prefix(4)))
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(isOdd(hash) ? Theme.warning : Theme.secondary)
                    }
                    Button { revealInFinder(place.path) } label: {
                        Image(systemName: "folder").font(.system(size: 12))
                    }
                    .buttonStyle(GhostButtonStyle())
                    .foregroundStyle(Theme.secondary)
                    .disabled(place.path == nil)
                    .help(tr("Reveal in Finder", "Mostrar en Finder"))
                    .accessibilityLabel(tr("Reveal \(place.where) in Finder", "Mostrar \(place.where) en Finder"))
                }
            }
        }
    }

    /// The tile for a place: a project copy belongs to the host of its folder, the rest name their host.
    private func hostName(_ place: String) -> String {
        if place.hasPrefix("project:") {
            let folder = place.components(separatedBy: " · ").last ?? ""
            return Self.folderHosts.first { folder.hasPrefix($0.key) }?.value ?? "Claude Code"
        }
        if place.hasPrefix("Cursor") { return "Cursor" }
        if place.hasPrefix(Inventory.grokCLI) { return Inventory.grokCLI }
        if place.hasPrefix(Inventory.antigravity) { return Inventory.antigravity }
        return place.components(separatedBy: " · ").first ?? place
    }

    private static let folderHosts = [
        ".claude": "Claude Code", ".agents": "Shared folder ~/.agents", ".cursor": "Cursor", ".grok": Inventory.grokCLI, ".codex": "Codex",
        ".gemini": "Gemini CLI", ".opencode": "OpenCode", ".github": "GitHub Copilot", ".junie": "Junie",
    ]

    /// A hash that differs from the most common one among the copies.
    private func isOdd(_ hash: String) -> Bool {
        let counts = Dictionary(grouping: group.places.compactMap(\.hash), by: { $0 }).mapValues(\.count)
        // Only a single, shared majority hash makes the others "odd"; a tie points at nothing.
        guard let top = counts.values.max(), top > 1,
              counts.values.filter({ $0 == top }).count == 1,
              let common = counts.first(where: { $0.value == top })?.key else { return false }
        return hash != common
    }
}

/// The scan log as a timeline, newest first.
struct ChangesView: View {
    @Environment(\.tr) private var tr
    let inventory: Inventory

    var body: some View {
        if inventory.changes.isEmpty {
            EmptyState(symbol: "clock", title: tr("No changes yet", "Aún no hay cambios"),
                       message: tr("Each scan is compared with the previous one. Differences show up here.",
                                   "Cada escaneo se compara con el anterior. Las diferencias aparecen aquí."))
        } else {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(inventory.changeDays) { day in
                        Card(padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(day.title(tr)).font(.system(size: 14, weight: .semibold))
                                Spacer()
                                Text(day.summary(tr)).font(.system(size: 12)).foregroundStyle(Theme.secondary)
                            }
                            .padding(.bottom, 12)
                            ForEach(Array(day.changes.enumerated()), id: \.offset) { index, change in
                                ChangeEntry(inventory: inventory, change: change,
                                            first: index == 0 && day.id == inventory.changeDays.first?.id,
                                            last: index == day.changes.count - 1)
                            }
                        }
                    }
                }
            }
            .scrollIndicators(.never)
        }
    }
}

struct ChangeEntry: View {
    @Environment(\.tr) private var tr
    let inventory: Inventory
    let change: Inventory.Change
    let first: Bool
    let last: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 6) {
                Circle()
                    .fill(first ? Theme.accent : Color(hex: 0x6B7080))
                    .frame(width: 10, height: 10)
                    .background(Circle().fill(first ? Theme.accentWell : .clear).frame(width: 18, height: 18))
                    .padding(.top, 3)
                if !last { Rectangle().fill(Theme.line).frame(width: 1) }
            }
            .frame(width: 18)
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.system(size: 13, weight: .semibold))
                if let note = change.note, !note.isEmpty {
                    Text(tr.value(note)).font(.system(size: 12)).foregroundStyle(Theme.secondary)
                }
                ForEach(inventory.changeGroups(change, tr)) { ChangeGroupRow(group: $0) }
            }
            .padding(.bottom, last ? 0 : 16)
            Spacer(minLength: 0)
        }
    }

    private var title: String { Inventory.parse(change.when).map(tr.time) ?? change.when }
}

/// One line of an entry: an item, a few, or a count that opens the names.
struct ChangeGroupRow: View {
    @Environment(\.tr) private var tr
    let group: ChangeGroup
    @State private var expanded = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(color)
                .accessibilityLabel(action)
            VStack(alignment: .leading, spacing: 2) {
                if group.isLong {
                    Button { expanded.toggle() } label: {
                        HStack(spacing: 6) {
                            Text(group.title)
                            Image(systemName: expanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.label)
                                .accessibilityHidden(true)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(group.title).textSelection(.enabled)
                }
                if !group.detail.isEmpty {
                    Text(group.detail).font(.system(size: 12, weight: .regular)).foregroundStyle(Theme.secondary)
                }
                if group.action == .found {
                    Text(tr("Already there, read for the first time",
                            "Ya estaba, leído por primera vez"))
                        .font(.system(size: 12, weight: .regular)).foregroundStyle(Theme.secondary)
                }
                if expanded {
                    Text(group.names.joined(separator: "\n"))
                        .font(.system(size: 12, weight: .regular)).lineSpacing(4).foregroundStyle(Theme.secondary)
                        .textSelection(.enabled)
                        .padding(.top, 4)
                }
            }
            .font(.system(size: 13, weight: .medium))
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var symbol: String {
        switch group.action {
        case .added: return "plus.circle.fill"
        case .removed: return "minus.circle.fill"
        case .found: return "circle"
        }
    }

    private var color: Color {
        switch group.action {
        case .added: return Theme.accent
        case .removed: return Theme.warning
        case .found: return Theme.label
        }
    }

    private var action: String {
        switch group.action {
        case .added: return tr("Added", "Añadido")
        case .removed: return tr("Removed", "Quitado")
        case .found: return tr("Already there", "Ya estaba")
        }
    }
}

/// Items of one kind and place that were added, removed or found in the same scan.
struct ChangeGroup: Identifiable {
    enum Action: String { case added, removed, found }

    let action: Action
    let kind: String
    /// What the id says between the kind and the name: a folder, a file, a project.
    let source: String
    var names: [String]
    /// "37 skills", for more names than fit in a line.
    var count = ""
    var detail = ""

    var id: String { "\(action.rawValue)|\(kind)|\(source)" }
    var isLong: Bool { names.count > 3 }
    var title: String { isLong ? count : names.joined(separator: ", ") }
}

extension Inventory {
    func changeGroups(_ change: Change, _ tr: Tr) -> [ChangeGroup] {
        var groups: [ChangeGroup] = []
        for (action, ids) in [(ChangeGroup.Action.added, change.added), (.removed, change.removed),
                              (.found, change.found ?? [])] {
            for id in ids {
                let (kind, source, name) = Self.changeParts(id)
                if let i = groups.firstIndex(where: { $0.action == action && $0.kind == kind && $0.source == source }) {
                    groups[i].names.append(name)
                } else {
                    groups.append(ChangeGroup(action: action, kind: kind, source: source, names: [name]))
                }
            }
        }
        return groups.map { group in
            var group = group
            let (one, many) = Self.kindNames(group.kind, tr)
            let kind = group.names.count == 1 ? one : many
            let place = changePlace(kind: group.kind, source: group.source, tr)
            group.count = "\(group.names.count) \(many)"
            let parts = group.isLong ? [place] : [kind.prefix(1).uppercased() + kind.dropFirst(), place]
            group.detail = parts.filter { !$0.isEmpty }.joined(separator: " · ")
            return group
        }
    }

    /// Splits an id from the scanner's `ids()`.
    private static func changeParts(_ id: String) -> (kind: String, source: String, name: String) {
        let parts = id.components(separatedBy: " · ")
        guard parts.count > 1 else { return ("", "", id) }
        let kind = parts[0]
        if kind == "Hook", parts.count > 4 {
            // "Hook · source · event · matcher · hash": the hash says nothing to a person.
            let start = parts.count - 3
            let name = [parts[start], parts[start + 1]].filter { !$0.isEmpty }.joined(separator: " · ")
            return (kind, parts[1..<start].joined(separator: " · "), name)
        }
        return (kind, parts[1..<(parts.count - 1)].joined(separator: " · "), parts[parts.count - 1])
    }

    private static func kindNames(_ kind: String, _ tr: Tr) -> (one: String, many: String) {
        switch kind {
        case "Skill": return ("skill", "skills")
        case "Agent": return (tr("agent", "agente"), tr("agents", "agentes"))
        case "Command": return (tr("command", "comando"), tr("commands", "comandos"))
        case "Plugin": return ("plugin", "plugins")
        case "Hook": return ("hook", "hooks")
        case "MCP": return (tr("MCP server", "servidor MCP"), tr("MCP servers", "servidores MCP"))
        case "Tool": return (tr("CLI tool", "herramienta CLI"), tr("CLI tools", "herramientas CLI"))
        case "App": return ("app", "apps")
        default: return (kind, kind)
        }
    }

    /// "OpenCode", "Claude Code · in my-project", ".agents/skills · in projects".
    private func changePlace(kind: String, source: String, _ tr: Tr) -> String {
        guard !source.isEmpty else { return "" }
        var parts = source.components(separatedBy: " · ")
        var place = ""
        if parts[0].hasPrefix("project: ") {
            place = tr("in ", "en ") + parts.removeFirst().dropFirst("project: ".count)
        }
        if parts.last == "projects" {
            place = tr("in projects", "en proyectos")
            parts.removeLast()
        }
        let rest = parts.joined(separator: " · ")
        let owner: String
        switch kind {
        case "Skill":
            switch rest {
            case "Shared folder .agents": owner = ".agents/skills"
            case "Shared folder ~/.agents": owner = "~/.agents/skills"
            case Self.antigravityShared: owner = Self.antigravity
            default:
                owner = Self.builtInHost(rest).map { displayName(of: $0) + tr(" · built-in", " · integradas") }
                    ?? displayName(of: rest)
            }
        case "MCP":
            if rest.contains(".cursor") { owner = displayName(of: "Cursor")
            } else if rest.contains("mcp_config.json") { owner = Self.antigravity
            } else if rest.contains(".gemini") { owner = "Gemini CLI"
            } else if rest.contains("opencode") { owner = "OpenCode"
            } else if rest.isEmpty || rest.hasPrefix("~/.claude") {
                owner = "Claude Code"
                // "~/.claude.json · folder": a server set for one project only.
                if place.isEmpty, parts.count > 1 { place = tr("in ", "en ") + parts[1] }
            } else { owner = tr.value(rest) }
        case "Agent" where rest.contains(".grok"), "Hook" where rest.contains(".grok/"): owner = Self.grokCLI
        case "Agent" where rest.contains(".cursor"): owner = displayName(of: "Cursor")
        case "Agent" where rest.contains(".gemini/config") || rest.contains(".agents"): owner = Self.antigravity
        case "Agent" where rest.contains(".gemini"): owner = "Gemini CLI"
        case "Agent" where rest.contains("opencode"): owner = "OpenCode"
        case "Hook" where rest.contains(".cursor/"): owner = displayName(of: "Cursor")
        case "Hook" where rest.contains(".gemini/") || rest.contains(".agents/"): owner = Self.antigravity
        default:
            // Commands and the other agents and hooks are Claude Code's.
            owner = rest.isEmpty || rest == "user" ? "Claude Code" : "Claude Code · " + tr.value(rest)
        }
        return [owner, place].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// The scans of one day that found differences, newest first.
struct ChangeDay: Identifiable {
    /// "yyyy-MM-dd", as the scanner writes it.
    let id: String
    var changes: [Inventory.Change]

    var hasChanges: Bool { changes.contains { !($0.added.isEmpty && $0.removed.isEmpty) } }
    var date: Date? { changes.first.flatMap { Inventory.parse($0.when) } }

    /// "Today", "Yesterday" or "12 Dec".
    func title(_ tr: Tr) -> String {
        guard let date else { return id }
        if Calendar.current.isDateInToday(date) { return tr("Today", "Hoy") }
        if Calendar.current.isDateInYesterday(date) { return tr("Yesterday", "Ayer") }
        return date.formatted(.dateTime.day().month(.abbreviated).locale(tr.locale))
    }

    func summary(_ tr: Tr) -> String {
        Inventory.changeSummary(added: changes.reduce(0) { $0 + $1.added.count },
                                removed: changes.reduce(0) { $0 + $1.removed.count }, tr)
    }
}

extension Inventory {
    var changeDays: [ChangeDay] {
        var days: [ChangeDay] = []
        for change in changes {
            let day = String(change.when.prefix(10))
            if days.last?.id == day {
                days[days.count - 1].changes.append(change)
            } else {
                days.append(ChangeDay(id: day, changes: [change]))
            }
        }
        return days
    }

    /// "1 added, 2 removed", without the part that is zero.
    static func changeSummary(added: Int, removed: Int, _ tr: Tr) -> String {
        var parts: [String] = []
        if added > 0 { parts.append(tr("\(added) added", "\(added) añadido\(added == 1 ? "" : "s")")) }
        if removed > 0 { parts.append(tr("\(removed) removed", "\(removed) quitado\(removed == 1 ? "" : "s")")) }
        return parts.joined(separator: ", ")
    }
}
