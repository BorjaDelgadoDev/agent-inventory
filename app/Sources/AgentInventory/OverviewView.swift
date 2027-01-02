import SwiftUI

struct OverviewView: View {
    @Environment(\.tr) private var tr
    let inventory: Inventory
    @Binding var route: Route
    @State private var query = ""
    @FocusState private var searching: Bool

    var body: some View {
        SearchField(text: $query, prompt: tr("Search skills, agents, MCP, tools…", "Buscar skills, agentes, MCP, herramientas…"),
                    focus: $searching)
        ScrollView {
            VStack(spacing: 10) {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    if !attention.isEmpty { sinceLastScan }
                    agents
                    glance
                } else {
                    SearchResults(inventory: inventory, query: query)
                }
            }
        }
        .scrollIndicators(.never)
    }

    // MARK: Sections

    private var agents: some View {
        Card {
            SectionTitle(tr("Installed agents", "Agentes instalados"))
            ForEach(inventory.agentHosts) { host in
                RowButton(verticalPadding: 5) { route = .host(host.name) } label: {
                    HStack(spacing: 12) {
                        HostTile(name: host.name, size: 34)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                Text(tr.value(host.name)).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                                if let version = host.version {
                                    Text("v\(version)").font(.system(size: 12)).foregroundStyle(Theme.secondary)
                                }
                                Spacer(minLength: 8)
                                TokenChip(inventory: inventory, host: host)
                            }
                            Text(summary(of: host)).font(.system(size: 12)).foregroundStyle(Theme.secondary).lineLimit(1)
                        }
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color(hex: 0x6B7080))
                    }
                }
            }
            if inventory.agentHosts.isEmpty {
                Text(tr("No coding agents found.", "No se encontraron agentes de código."))
                    .font(.system(size: 13)).foregroundStyle(Theme.secondary).padding(8)
            }
        }
    }

    /// What is not tied to one agent, in one line that wraps if it has to. Each opens its list.
    private var glance: some View {
        FlowLayout(spacing: 6) {
            countButton(inventory.plugins.count, inventory.plugins.count == 1 ? "Plugin" : "Plugins", .items(.plugins))
            countButton(inventory.hooks.count, inventory.hooks.count == 1 ? "Hook" : "Hooks", .items(.hooks))
            countButton(inventory.mcp.count, "MCP", .items(.mcp))
            countButton(inventory.installedToolCount, tr("CLI tools", "herramientas CLI"),
                        .items(.tools))
        }
        .padding(.horizontal, 2)
    }

    private func countButton(_ count: Int, _ label: String, _ target: Route) -> some View {
        CountButton(count: count, label: label) { route = target }
    }

    /// What needs a look: duplicates and the latest change. Shown above everything else.
    private var sinceLastScan: some View {
        Card {
            SectionTitle(tr("Needs a look", "Para revisar"))
            ForEach(attention, id: \.text) { item in
                RowButton(verticalPadding: 5) { route = .tab(item.tab) } label: {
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
                          inventory.shownClashes.map { " · " + Inventory.clashPlaces($0, tr) } ?? "",
                          Theme.warning, .duplicates))
        }
        // The last day with changes, if recent; older ones stay in the Changes tab.
        if let day = inventory.changeDays.first(where: \.hasChanges),
           let date = day.date, Date().timeIntervalSince(date) < 7 * 24 * 3600 {
            items.append((day.summary(tr), " · \(day.title(tr))", Theme.accent, .changes))
        }
        return items.map { (text: $0.0, detail: $0.1, color: $0.2, tab: $0.3) }
    }

    /// The totals of the cards in the agent's detail, which says where they come from.
    private func summary(of host: Host) -> String {
        let skills = inventory.skillCount(of: host).total
        let agents = inventory.agentCount(of: host)?.total
        let hooks = inventory.hookCount(of: host)?.total
        return ["\(skills) skill\(skills == 1 ? "" : "s")",
                agents.map { tr("\($0) agent\($0 == 1 ? "" : "s")", "\($0) agente\($0 == 1 ? "" : "s")") },
                inventory.mcpCount(of: host).map { "\($0.total) MCP" },
                hooks.map { "\($0) hook\($0 == 1 ? "" : "s")" }].compactMap { $0 }.joined(separator: " · ")
    }
}

/// The tokens an agent's skills take in every session, out of their budget if it has one.
struct TokenChip: View {
    @Environment(\.tr) private var tr
    let inventory: Inventory
    let host: Host
    var fill = Theme.background

    var body: some View {
        let tokens = inventory.sessionTokens(of: host)
        if tokens > 0 {
            let budget = host.isClaudeCode ? inventory.skillBudget : nil
            // No unit next to a budget: with it, the name of the agent would not fit in one line.
            Text(budget.map { "\(tokenText(tokens))/\(tokenText($0))" }
                 ?? "\(tokenText(tokens)) tok")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(budget.map { Theme.budget(tokens, of: $0) } ?? Theme.mono)
                .padding(.horizontal, 7).padding(.vertical, 1)
                .background(fill, in: RoundedRectangle(cornerRadius: 6))
                .fixedSize()
                .help(budget.map(budgetHelp)
                      ?? tr("Estimated tokens of the skill descriptions loaded in every session",
                            "Tokens estimados de las descripciones de skills que se cargan en cada sesión"))
        }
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
}

/// A number and what it counts, as a capsule that opens the list. With nothing to list it does nothing.
struct CountButton: View {
    let count: Int
    let label: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text("\(count)").fontWeight(.semibold).foregroundStyle(count > 0 ? Theme.text : Theme.secondary)
                Text(label).foregroundStyle(Theme.secondary)
            }
            .font(.system(size: 12))
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Capsule().fill(hovering && count > 0 ? Theme.hover : Theme.card)
                .overlay(Capsule().strokeBorder(Theme.cardBorder)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(count == 0)
        .onHover { hovering = $0 }
    }
}

/// Text field with a magnifier, focused with ⌘F.
struct SearchField: View {
    @Environment(\.tr) private var tr
    @Environment(\.cardFill) private var fill
    @Environment(\.cardStroke) private var stroke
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
        .background(fill, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(stroke))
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
    @State private var showAll = false
    @State private var open: Set<String> = []

    private static let firstSkills = 30

    var body: some View {
        let agentFiles = Set(inventory.agentHosts.flatMap(\.allSkills).filter { matches($0.name) }.map(\.realPath))
        // Hosts that share a folder have the same skills: they are listed once.
        let skills = inventory.hosts.filter { !$0.sharesFolder }.flatMap { host in
            host.allSkills.filter { matches($0.name) }
                // Projects often link .claude/skills and .agents/skills: the same file is listed once.
                .filter { !host.isSharedFolder || !agentFiles.contains($0.realPath) }
                .map { (id: "\(host.name)|\($0.key)", host: host.name, skill: $0) }
        }
        let groups = ItemKind.allCases
            .map { kind in (kind: kind, items: inventory.items(kind, tr).filter { matches($0.name) }) }
            .filter { !$0.items.isEmpty }

        if skills.isEmpty && groups.isEmpty {
            EmptyState(symbol: "magnifyingglass", title: tr("No matches", "Sin resultados"),
                       message: tr("Nothing installed is called “\(query)”.",
                                   "No hay nada instalado que se llame «\(query)»."))
                .frame(height: 260)
        }
        if !skills.isEmpty {
            Card {
                SectionTitle("Skills · \(skills.count)")
                ForEach(showAll ? skills : Array(skills.prefix(Self.firstSkills)), id: \.id) { item in
                    RowButton { revealInFinder(item.skill.path) } label: {
                        ResultRow(name: item.skill.name, detail: place(of: item.skill, in: item.host),
                                  trailing: "\(tokenText(item.skill.tokens)) tok")
                    }
                    .help(tr("Reveal in Finder", "Mostrar en Finder"))
                }
                if !showAll, skills.count > Self.firstSkills {
                    RowButton { showAll = true } label: {
                        Text(tr("Show \(skills.count - Self.firstSkills) more", "Ver \(skills.count - Self.firstSkills) más"))
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.accent)
                    }
                }
            }
            .onChange(of: query) { _ in showAll = false }
        }
        ForEach(groups, id: \.kind) { group in
            Card {
                SectionTitle("\(group.kind.title(tr)) · \(group.items.count)")
                ForEach(group.items) { item in
                    let key = "\(group.kind)|\(item.id)"
                    ItemRow(item: item, expanded: open.contains(key)) { open.formSymmetricDifference([key]) }
                }
            }
        }
    }

    /// Short enough for one line: ".agents · my-project", not "Shared folder ~/.agents · project: my-project".
    private func place(of skill: Inventory.Skill, in host: String) -> String {
        let origin = skill.origin.hasPrefix("project: ") ? String(skill.origin.dropFirst(9)) : tr.value(skill.origin)
        return "\(host == "Shared folder ~/.agents" ? ".agents" : host) · \(origin)"
    }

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
