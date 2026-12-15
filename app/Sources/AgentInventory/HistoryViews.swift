import SwiftUI

/// Skills an agent finds twice, per agent and place; then the same skill kept for several agents.
struct DuplicatesView: View {
    @Environment(\.tr) private var tr
    let inventory: Inventory

    private struct Place: Hashable {
        let agent: String
        let project: String
    }

    var body: some View {
        let clashes = inventory.clashes ?? []
        let names = Set(clashes.map(\.name))
        // The same skill for agents that never see each other's copy: normal, worth a look only if they differ.
        let shared = inventory.duplicates.filter { !names.contains($0.name) }
            .sorted { $0.identical != $1.identical ? !$0.identical : $0.name < $1.name }
        if clashes.isEmpty && shared.isEmpty {
            EmptyState(symbol: "checkmark", title: tr("No duplicated skills", "No hay skills duplicadas"),
                       message: tr("No agent finds the same skill twice, and every name is unique.",
                                   "Ningún agente encuentra la misma skill dos veces y cada nombre es único."))
        } else {
            let groups = Dictionary(grouping: clashes) { Place(agent: $0.agent, project: $0.project) }
            let order = groups.keys.sorted { ($0.agent, $0.project) < ($1.agent, $1.project) }
            ScrollView {
                VStack(spacing: 10) {
                    if !clashes.isEmpty { ClashSummary(clashes: clashes) }
                    ForEach(order, id: \.self) { place in
                        ClashCard(agent: place.agent, project: place.project, clashes: groups[place] ?? [])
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
                        ForEach(shared, id: \.name) { DuplicateCard(group: $0) }
                    }
                }
            }
            .scrollIndicators(.never)
        }
    }
}

/// Where the duplicated skills are and what the agents do about them.
struct ClashSummary: View {
    @Environment(\.tr) private var tr
    let clashes: [Inventory.Clash]

    var body: some View {
        let skills = Set(clashes.map(\.name)).count
        let projects = Set(clashes.map(\.project)).filter { !$0.isEmpty }
        let agents = Set(clashes.map(\.agent)).count
        Card(padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)) {
            Text(tr("\(skills) duplicated skill\(skills == 1 ? "" : "s") \(Inventory.clashPlaces(clashes, tr))",
                    "\(skills) skill\(skills == 1 ? "" : "s") duplicada\(skills == 1 ? "" : "s") "
                    + Inventory.clashPlaces(clashes, tr)))
                .font(.system(size: 14, weight: .semibold))
            Text(explanation(projects: projects.count, agents: agents))
                .font(.system(size: 12)).foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            ForEach(outcomes, id: \.text) { line in
                Text(line.text).font(.system(size: 12)).foregroundStyle(line.color).padding(.top, 4)
            }
        }
    }

    private func explanation(projects: Int, agents: Int) -> String {
        let global = clashes.contains { $0.project.isEmpty }
        var lines: [String] = []
        if projects > 0 {
            let they = agents == 1 ? tr("1 agent finds", "1 agente las encuentra")
                : tr("\(agents) agents find", "\(agents) agentes las encuentran")
            lines.append(tr("They are in your global skills and also in the project's: open it and \(they) them twice.",
                            "Están en tus skills generales y también en las del proyecto: al abrirlo, \(they) dos veces."))
        }
        if global {
            lines.append(tr("Some agents also read them from two of your global folders.",
                            "Algunos agentes también las leen de dos de tus carpetas generales."))
        }
        return lines.joined(separator: " ")
    }

    /// One line per outcome, naming the agents: "Claude Code and OpenCode use one copy".
    private var outcomes: [(text: String, color: Color)] {
        func names(_ outcome: String) -> String {
            let list = Set(clashes.filter { $0.outcome == outcome }.map(\.agent)).sorted()
            guard let last = list.last else { return "" }
            return list.count == 1 ? last : list.dropLast().joined(separator: ", ") + tr(" and ", " y ") + last
        }
        var lines: [(String, Color)] = []
        let ignored = names("ignored"), twice = names("loaded_twice"), unclear = names("unclear")
        if !ignored.isEmpty {
            lines.append((tr("\(ignored): use one copy, no extra tokens", "\(ignored): usan una copia, sin tokens de más"),
                          Theme.secondary))
        }
        if !twice.isEmpty {
            let extra = clashes.filter { $0.outcome == "loaded_twice" }.reduce(0) { $0 + $1.extraTokens }
            lines.append((tr("\(twice): load both, ~\(extra) extra tokens",
                             "\(twice): cargan las dos, ~\(extra) tokens de más"), Theme.warning))
        }
        if !unclear.isEmpty {
            lines.append((tr("\(unclear): their docs don't say which copy they use",
                             "\(unclear): su documentación no dice qué copia usan"), Theme.warning))
        }
        return lines.map { (text: $0.0, color: $0.1) }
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

/// The skills one agent finds twice, in every session or while working in one project.
struct ClashCard: View {
    @Environment(\.tr) private var tr
    let agent: String
    let project: String
    let clashes: [Inventory.Clash]

    var body: some View {
        Card(padding: EdgeInsets(top: 14, leading: 16, bottom: 12, trailing: 10)) {
            HStack(spacing: 10) {
                HostTile(name: agent, size: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(project.isEmpty
                         ? tr("\(agent) · every session", "\(tr.value(agent)) · todas las sesiones")
                         : tr("\(agent) · working in \(project)", "\(agent) · trabajando en \(project)"))
                        .font(.system(size: 14, weight: .semibold))
                    Text(rule).font(.system(size: 12)).foregroundStyle(Theme.secondary)
                }
            }
            .padding(.bottom, 8)
            ForEach(clashes, id: \.name) { clash in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(clash.name).font(.system(size: 13, weight: .medium))
                        Spacer()
                        if clash.extraTokens > 0 {
                            Text("+\(clash.extraTokens)")
                                .font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.warning)
                        }
                        Tag(text: clash.identical ? tr("Identical", "Idénticas") : tr("Different", "Distintas"),
                            kind: clash.identical ? .accent : .warning)
                    }
                    .padding(.trailing, 6)
                    ForEach(Array(clash.copies.enumerated()), id: \.offset) { _, copy in copyRow(copy) }
                }
                .padding(.vertical, 6)
            }
        }
    }

    private var rule: String {
        switch clashes.first?.outcome {
        case "ignored": return tr("Uses one copy and ignores the rest.", "Usa una copia e ignora el resto.")
        case "loaded_twice":
            return tr("Loads every copy: they all take context.", "Carga todas las copias: todas ocupan contexto.")
        default: return tr("Its docs do not say which copy it uses.", "Su documentación no dice qué copia usa.")
        }
    }

    private func copyRow(_ copy: Inventory.Clash.Copy) -> some View {
        HStack(spacing: 8) {
            Image(systemName: copy.used == true ? "checkmark.circle.fill"
                  : copy.used == false ? "xmark.circle" : "circle")
                .font(.system(size: 12))
                .foregroundStyle(copy.used == true ? Theme.accent : Theme.label)
            Text(copy.folder).font(.system(size: 12, design: .monospaced))
                .foregroundStyle(copy.used == false ? Theme.secondary : Theme.text)
                .lineLimit(1)
            Text(copy.modified).font(.system(size: 12)).foregroundStyle(Theme.secondary)
            if let used = copy.used {
                Text(used ? tr("used", "usada") : tr("ignored", "ignorada")).font(.system(size: 12))
                    .foregroundStyle(used ? Theme.accent : Theme.secondary)
            }
            Spacer()
            Button { revealInFinder(copy.path) } label: {
                Image(systemName: "folder").font(.system(size: 12))
            }
            .buttonStyle(GhostButtonStyle())
            .foregroundStyle(Theme.secondary)
            .disabled(copy.path == nil)
            .help(tr("Reveal in Finder", "Mostrar en Finder"))
            .accessibilityLabel(tr("Reveal \(copy.folder) in Finder", "Mostrar \(copy.folder) en Finder"))
        }
    }
}

struct DuplicateCard: View {
    @Environment(\.tr) private var tr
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
                    HostTile(name: hostName(place.where), size: 22)
                    Text(tr.value(place.where)).font(.system(size: 12)).lineLimit(1)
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
        return place.components(separatedBy: " · ").first ?? place
    }

    private static let folderHosts = [
        ".claude": "Claude Code", ".agents": "Shared folder ~/.agents", ".cursor": "Cursor", ".codex": "Codex",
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
                Card(padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)) {
                    ForEach(Array(inventory.changes.enumerated()), id: \.offset) { index, change in
                        ChangeEntry(change: change, first: index == 0,
                                    last: index == inventory.changes.count - 1)
                    }
                }
            }
            .scrollIndicators(.never)
        }
    }
}

struct ChangeEntry: View {
    @Environment(\.tr) private var tr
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
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.system(size: 13, weight: .semibold))
                if let note = change.note, !note.isEmpty {
                    Text(tr.value(note)).font(.system(size: 12)).foregroundStyle(Theme.secondary)
                }
                ForEach(change.added, id: \.self) { line("+ \(tr.changeId($0))", Theme.accent) }
                ForEach(change.removed, id: \.self) { line("− \(tr.changeId($0))", Theme.warning) }
                ForEach(foundGroups, id: \.folder) { group in
                    let count = group.count == 1 ? tr("1 item", "1 elemento")
                        : tr("\(group.count) items", "\(group.count) elementos")
                    line("○ \(tr.changeId(group.folder)) · \(count)", Theme.secondary)
                }
                if !foundGroups.isEmpty {
                    Text(tr("First read of these folders: already there, not installed now.",
                            "Carpetas leídas por primera vez: ya estaban, no se han instalado ahora."))
                        .font(.system(size: 12)).foregroundStyle(Theme.secondary)
                }
            }
            .padding(.bottom, last ? 0 : 16)
            Spacer(minLength: 0)
        }
    }

    private func line(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .medium, design: .monospaced))
            .foregroundStyle(color)
            .textSelection(.enabled)
    }

    private var title: String { changeTitle(change.when, tr) }

    /// "Skill · Cursor · projects · name" grouped by what goes between the kind and the name.
    private var foundGroups: [(folder: String, count: Int)] {
        Dictionary(grouping: change.found ?? []) { id -> String in
            let parts = id.components(separatedBy: " · ")
            // Hook ids go on after the project with their event, matcher and hash.
            if parts.count > 2, parts[1].hasPrefix("project: ") { return parts[1] }
            return parts.count > 2 ? parts[1..<(parts.count - 1)].joined(separator: " · ") : id
        }
        .map { (folder: $0.key, count: $0.value.count) }
        .sorted { $0.folder < $1.folder }
    }
}

/// "Today, 09:42", "Yesterday, 18:10" or "12 Dec, 11:05".
func changeTitle(_ when: String, _ tr: Tr) -> String {
    guard let date = Inventory.parse(when) else { return when }
    let time = tr.time(date)
    let calendar = Calendar.current
    if calendar.isDateInToday(date) { return tr("Today, \(time)", "Hoy, \(time)") }
    if calendar.isDateInYesterday(date) { return tr("Yesterday, \(time)", "Ayer, \(time)") }
    return "\(date.formatted(.dateTime.day().month(.abbreviated).locale(tr.locale))), \(time)"
}
