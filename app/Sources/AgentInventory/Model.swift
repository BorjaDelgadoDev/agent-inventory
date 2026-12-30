import Foundation

/// The subset of `inventory.json` the app reads. Unknown fields are ignored.
/// Fields added after the first release are optional, so an older scan still decodes.
struct Inventory: Decodable {
    struct Skill: Decodable {
        let name: String
        let origin: String
        let tokens: Int
        let path: String?
    }
    struct Agent: Decodable {
        let name: String
        let source: String
        let model: String
        let tools: String?
        let desc: String?
        /// Whose folder it is in; nil for Claude Code's.
        let agent: String?

        /// Agents of a project only load inside it.
        var isFromProject: Bool { source.hasPrefix("project: ") }
    }
    struct Command: Decodable { let name: String; let source: String; let desc: String? }
    struct Plugin: Decodable {
        let name: String
        let version: String
        let enabled: String
        let skills: Int?
        let agents: Int?
        let commands: Int?
        let hooks: Int?
        let mcp: Int?
    }
    struct Place: Decodable {
        let `where`: String
        let path: String?
        let hash: String?
    }
    /// A skill one agent finds more than once by name, in every session or while in one project.
    struct Clash: Decodable {
        struct Copy: Decodable {
            let folder: String
            let modified: String
            let path: String?
            /// For agents that use one copy: whether this is it. Nil when the agent loads all or is undocumented.
            let used: Bool?
        }

        let agent: String
        /// Empty for a clash in every session.
        let project: String
        let name: String
        /// "ignored", "loaded_twice" or "unclear".
        let outcome: String
        let identical: Bool
        let extraTokens: Int
        let copies: [Copy]

        enum CodingKeys: String, CodingKey {
            case agent, project, name, outcome, identical, copies, extraTokens = "extra_tokens"
        }
    }
    struct Duplicate: Decodable {
        let name: String
        let count: Int
        let identical: Bool
        let places: [Place]
    }
    struct Tool: Decodable {
        let name: String
        let installed: Bool
        let version: String?
    }
    struct App: Decodable {
        let name: String
        let version: String?
    }
    struct Change: Decodable {
        let when: String
        let added: [String]
        let removed: [String]
        /// What a folder or project read for the first time holds: it was there before, not installed now.
        let found: [String]?
        let note: String?
    }
    struct Hook: Decodable {
        let event: String
        let matcher: String?
        let type: String?
        let source: String?
        /// Whose file it is in; nil for Claude Code's.
        let agent: String?
        let file: String?
        /// Empty for a hook of every session.
        let project: String?
        let enabled: Bool?

        var isFromProject: Bool { source?.hasPrefix("project: ") == true }
    }
    struct Mcp: Decodable {
        let name: String
        let type: String?
        let target: String?
        let envVars: Int?
        let source: String?
        /// The agent whose file it is in; older scans only read Claude Code's.
        let agent: String?
        let file: String?
        /// Empty for a server of every session.
        let project: String?
        let enabled: Bool?

        enum CodingKeys: String, CodingKey {
            case name, type, target, source, agent, file, project, enabled
            case envVars = "env_vars"
        }
    }

    struct Config: Decodable {
        let contextWindow: Int?
        let skillBudgetTokens: Int?

        enum CodingKeys: String, CodingKey {
            case contextWindow = "context_window", skillBudgetTokens = "skill_budget_tokens"
        }
    }

    let generated: String
    let config: Config?
    let skills: [String: [Skill]]
    let agents: [Agent]
    let commands: [Command]?
    let plugins: [Plugin]
    let duplicates: [Duplicate]
    let hooks: [Hook]
    let mcp: [Mcp]
    let tools: [Tool]
    let apps: [App]?
    let changes: [Change]
    let clashes: [Clash]?
    /// The skill folders each agent looks in, its own and other agents', as keys of `skills`.
    let reads: [String: [String]]?
    /// Agents that also load the ones of Claude Code, general and per project.
    let claudeAgentsReaders: [String]?
    /// Agents that also run the hooks in Claude Code's settings, general and per project.
    let claudeHooksReaders: [String]?
    /// Whose files the scanner reads for "agents", "mcp" and "hooks". Missing in older scans.
    let covers: [String: [String]]?

    enum CodingKeys: String, CodingKey {
        case generated, config, skills, agents, commands, plugins, duplicates, hooks, mcp, tools, apps, changes
        case clashes, reads, claudeAgentsReaders = "claude_agents_readers"
        case covers, claudeHooksReaders = "claude_hooks_readers"
    }

    var claudeSkillTokens: Int { skills["Claude Code"]?.reduce(0) { $0 + $1.tokens } ?? 0 }
}

/// One coding agent as the panel shows it: the scanner's skill folders grouped by product.
struct Host: Identifiable {
    let name: String
    /// Skills loaded in every session: the user's own and the built-in ones.
    let skills: [Inventory.Skill]
    /// Skills that only load inside a project.
    let projectSkills: [Inventory.Skill]
    let builtInCount: Int
    let version: String?

    var id: String { name }
    var tokens: Int { skills.reduce(0) { $0 + $1.tokens } }
    var allSkills: [Inventory.Skill] { skills + projectSkills }
    var isClaudeCode: Bool { name == "Claude Code" }
    /// A folder several agents read, not an agent.
    var isSharedFolder: Bool { name == "Shared folder ~/.agents" }
}

/// How many items of a kind an agent can use: the ones in every session and the ones inside projects.
struct ItemCount {
    let general: Int
    let inProjects: Int
    var total: Int { general + inProjects }
}

/// Skills an agent reads from a folder of another agent, or from a shared one.
struct BorrowedSkills: Identifiable {
    let owner: String
    let inProjects: Bool
    let skills: [Inventory.Skill]

    var id: String { "\(owner)|\(inProjects)|\(folder)" }
    /// "~/.claude/skills", or ".claude/skills" inside projects.
    var folder: String {
        guard let path = skills.first?.path else { return "" }
        let folder = URL(fileURLWithPath: path).deletingLastPathComponent().deletingLastPathComponent().path
        return inProjects ? folder.split(separator: "/").suffix(2).joined(separator: "/")
            : (folder as NSString).abbreviatingWithTildeInPath
    }
}

extension Inventory.Clash.Copy {
    /// In a folder of the home, not inside a project.
    var isGlobal: Bool { folder.hasPrefix("~") || folder.hasPrefix("/") }
    /// The file itself, so that linked folders count as one copy.
    var realPath: String { path.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path } ?? folder }
}

extension Inventory.Change {
    /// For the notification, which tells about a single scan.
    func summary(_ tr: Tr) -> String {
        Inventory.changeSummary(added: added.count, removed: removed.count, tr)
    }
}

extension Inventory.Skill {
    /// The folder that holds the skill's own folder.
    var parentFolder: String {
        guard let path else { return "" }
        return URL(fileURLWithPath: path).deletingLastPathComponent().deletingLastPathComponent().path
    }
    /// Stable identity for lists: the file, or origin and name when there is no path.
    var key: String { path ?? "\(origin)/\(name)" }
    /// The file behind any links, to tell one skill seen from two folders from two copies.
    var realPath: String { path.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path } ?? key }
}

extension Inventory {
    /// Antigravity CLI has a skill folder of its own and one it shares with the desktop app.
    static let antigravity = "Antigravity CLI", antigravityShared = "Antigravity CLI (shared)"
    /// The skills a skills.json names, wherever they are. The project ones add " · projects".
    static let antigravityDeclared = "Antigravity CLI (declared)"

    static func isDeclared(_ key: String) -> Bool { key.hasPrefix(antigravityDeclared) }

    /// The CLI from `TOOLS` that gives each host's version.
    private static let hostTools = [
        "Claude Code": "claude", "Cursor": "cursor", "Gemini CLI": "gemini",
        "OpenCode": "opencode", "Codex": "codex", "Antigravity CLI": "agy",
    ]

    /// The host that ships a folder of skills: "Cursor (built-in)" is Cursor's. Nil for other folders.
    static func builtInHost(_ key: String) -> String? {
        let suffix = " (built-in)"
        return key.hasSuffix(suffix) ? String(key.dropLast(suffix.count)) : nil
    }

    /// The host a project skill folder belongs to: "Cursor · projects" is Cursor's. Nil for other folders.
    static func projectHost(_ key: String) -> String? {
        let suffix = " · projects"
        guard key.hasSuffix(suffix) else { return nil }
        let host = String(key.dropLast(suffix.count))
        return host == "Shared folder .agents" ? "Shared folder ~/.agents" : host
    }

    /// Clashes of the agents the overview lists. A config folder alone, like the one Copilot's editor
    /// extension leaves, is not an agent the person would recognise there.
    var shownClashes: [Clash]? {
        let names = Set(agentHosts.map(\.name))
        return clashes?.filter { names.contains(displayName(of: $0.agent)) }
    }

    /// Skills that clash inside some agent; an older scanner only grouped them by name.
    var clashingSkillCount: Int {
        guard let clashes = shownClashes else { return duplicates.count }
        return Set(clashes.map(\.name)).count
    }

    /// The desktop apps of each host, for the ones installed without a CLI in the PATH.
    private static let hostApps = ["Cursor": ["Cursor", "Grok Build"], "OpenCode": ["OpenCode"]]

    private func app(of host: String) -> App? {
        (Self.hostApps[host] ?? []).lazy.compactMap { name in apps?.first { $0.name == name } }.first
    }

    /// Grok Build keeps its skills in ~/.cursor, so the scanner files it under Cursor.
    /// The panel uses the name of the app that is really installed.
    func displayName(of host: String) -> String {
        if Self.isDeclared(host) { return Self.antigravity }
        return host == "Cursor" && app(of: host)?.name == "Grok Build" ? "Grok Build" : host
    }

    /// Hosts with skills, an installed CLI or a desktop app, Claude Code first, then by size.
    var hosts: [Host] {
        var own: [String: [Skill]] = [:]
        var builtIn: [String: [Skill]] = [:]
        var project: [String: [Skill]] = [:]
        for (key, list) in skills where !Self.isDeclared(key) {
            if let host = Self.projectHost(key) {
                project[host, default: []] += list
            } else if let host = Self.builtInHost(key) {
                builtIn[host, default: []] += list
            } else if key == Self.antigravityShared {
                own[Self.antigravity, default: []] += list
            } else {
                own[key, default: []] += list
            }
        }
        let names = Set(own.keys).union(builtIn.keys).union(project.keys)
        let result: [Host] = names.compactMap { name in
            let app = app(of: name)
            let version = Self.hostTools[name].flatMap(version(of:)) ?? app?.version.flatMap { $0.isEmpty ? nil : $0 }
            let host = Host(name: displayName(of: name),
                            skills: (own[name] ?? []) + (builtIn[name] ?? []),
                            projectSkills: project[name] ?? [],
                            builtInCount: builtIn[name]?.count ?? 0,
                            version: version)
            // The scanner only lists Antigravity's folders where it has been run.
            return host.allSkills.isEmpty && version == nil && app == nil && name != Self.antigravity ? nil : host
        }
        return result.sorted {
            if $0.isClaudeCode != $1.isClaudeCode { return $0.isClaudeCode }
            if $0.skills.count != $1.skills.count { return $0.skills.count > $1.skills.count }
            return $0.name < $1.name
        }
    }

    /// The version number in `<tool> --version` ("2.1.3 (Claude Code)", "codex-cli 0.9.3"), if installed.
    func version(of tool: String) -> String? {
        guard let entry = tools.first(where: { $0.name == tool && $0.installed }),
              let text = entry.version, !text.isEmpty else { return nil }
        let words = text.split(whereSeparator: \.isWhitespace)
        let number = words.first { $0.first?.isNumber == true } ?? words.first
        return number.map { String($0.drop { $0 == "v" }) }
    }

    /// Tokens Claude Code sets aside for its skill list, if the scanner worked it out.
    var skillBudget: Int? { config?.skillBudgetTokens.flatMap { $0 > 0 ? $0 : nil } }

    /// Skills a host finds in folders that are not its own, by folder. The same file seen from two linked
    /// folders counts once.
    func borrowedSkills(of host: Host) -> [BorrowedSkills] {
        guard let agent = reads?.keys.first(where: { displayName(of: $0) == host.name }) else { return [] }
        var seen = Set(host.allSkills.map(\.realPath))
        let keys = (reads?[agent] ?? []).filter {
            (Self.projectHost($0) ?? $0) != agent && Self.builtInHost($0) == nil && $0 != Self.antigravityShared
        }
        // Global folders claim their files first: a project's skills.json can name one of them, and its skills
        // still load in every session.
        var new: [String: [Skill]] = [:]
        for key in keys.filter({ Self.projectHost($0) == nil }) + keys.filter({ Self.projectHost($0) != nil }) {
            new[key] = (skills[key] ?? []).filter { !$0.origin.hasPrefix("plugin: ") && seen.insert($0.realPath).inserted }
        }
        return keys.flatMap { key -> [BorrowedSkills] in
            let inProjects = Self.projectHost(key) != nil
            let list = new[key] ?? []
            guard Self.isDeclared(key) else {
                return list.isEmpty ? [] : [BorrowedSkills(owner: Self.projectHost(key) ?? key, inProjects: inProjects, skills: list)]
            }
            // A skills.json can name several folders: one row each, shared by the projects that use the same one.
            let rows = list.map { BorrowedSkills(owner: owner(of: $0.parentFolder), inProjects: inProjects, skills: [$0]) }
            return Dictionary(grouping: rows, by: \.id).sorted { $0.key < $1.key }.map { _, group in
                BorrowedSkills(owner: group[0].owner, inProjects: inProjects, skills: group.flatMap(\.skills))
            }
        }
    }

    /// Whose a folder named by a skills.json is: the host that lists it, or else the folder itself.
    private func owner(of folder: String) -> String {
        let listing = skills.first { key, list in
            !Self.isDeclared(key) && list.contains { $0.parentFolder == folder }
        }
        guard let key = listing?.key else { return (folder as NSString).abbreviatingWithTildeInPath }
        return Self.projectHost(key) ?? key
    }

    /// Claude Code's agents that a host loads too. Not the ones of plugins: no docs say others read those.
    func borrowedAgents(of host: Host) -> [Agent] {
        guard (claudeAgentsReaders ?? []).contains(where: { displayName(of: $0) == host.name }) else { return [] }
        return agents.filter { $0.agent == nil && ($0.source == "user" || $0.isFromProject) }
    }

    /// Claude Code's hooks that a host runs too. Not the ones of plugins or of ~/.claude/settings.local.json: the
    /// docs only name the other settings files.
    func borrowedHooks(of host: Host) -> [Hook] {
        guard (claudeHooksReaders ?? []).contains(where: { displayName(of: $0) == host.name }) else { return [] }
        return hooks.filter { $0.agent == nil && ($0.source == "settings.json" || $0.isFromProject) }
    }

    /// The hooks in one host's own files.
    func hooks(of host: String) -> [Hook] { hooks.filter { displayName(of: $0.agent ?? "Claude Code") == host } }

    /// The agents defined in one host's own folders.
    func agents(of host: String) -> [Agent] {
        agents.filter { displayName(of: $0.agent ?? "Claude Code") == host }
    }

    /// Tokens of the skills a host has in every session, its own and those of the other folders it reads.
    func sessionTokens(of host: Host) -> Int {
        borrowedSkills(of: host).filter { !$0.inProjects }.flatMap(\.skills).reduce(host.tokens) { $0 + $1.tokens }
    }

    /// The servers one host loads, by the name the panel gives it.
    func mcp(of host: String) -> [Mcp] { mcp.filter { displayName(of: $0.agent ?? "Claude Code") == host } }

    /// The counts below include what a host reads from other agents' folders. Nil for a kind the scanner does
    /// not read for that host: it may have some.
    func skillCount(of host: Host) -> ItemCount {
        let borrowed = borrowedSkills(of: host)
        return ItemCount(general: borrowed.filter { !$0.inProjects }.reduce(host.skills.count) { $0 + $1.skills.count },
                         inProjects: borrowed.filter(\.inProjects).reduce(host.projectSkills.count) { $0 + $1.skills.count })
    }

    func agentCount(of host: Host) -> ItemCount? {
        count(agents(of: host.name) + borrowedAgents(of: host), "agents", host, inProject: \.isFromProject)
    }

    func mcpCount(of host: Host) -> ItemCount? {
        count(mcp(of: host.name), "mcp", host) { !($0.project ?? "").isEmpty }
    }

    func hookCount(of host: Host) -> ItemCount? {
        count(hooks(of: host.name) + borrowedHooks(of: host), "hooks", host, inProject: \.isFromProject)
    }

    private func count<T>(_ all: [T], _ kind: String, _ host: Host, inProject: (T) -> Bool) -> ItemCount? {
        if let covers, !(covers[kind] ?? []).contains(where: { displayName(of: $0) == host.name }) { return nil }
        let inProjects = all.filter(inProject).count
        return ItemCount(general: all.count - inProjects, inProjects: inProjects)
    }

    /// What the overview lists as installed: every host but the shared folder.
    var agentHosts: [Host] { hosts.filter { !$0.isSharedFolder } }

    var installedToolCount: Int { tools.filter(\.installed).count }

    /// When the scan ran, parsed from `generated` ("yyyy-MM-dd HH:mm", local time).
    var generatedDate: Date? { Self.parse(generated) }

    static func parse(_ stamp: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.date(from: stamp)
    }
}
