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
    struct Change: Decodable {
        let when: String
        let added: [String]
        let removed: [String]
        /// What a folder or project read for the first time holds: it was there before, not installed now.
        let found: [String]?
        let note: String?
    }
    struct Hook: Decodable { let event: String }
    struct Mcp: Decodable {
        let name: String
        let type: String?
        let target: String?
        let envVars: Int?

        enum CodingKeys: String, CodingKey {
            case name, type, target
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
    let changes: [Change]
    let clashes: [Clash]?

    var claudeSkillCount: Int { skills["Claude Code"]?.count ?? 0 }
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
}

extension Inventory.Skill {
    /// Stable identity for lists: the file, or origin and name when there is no path.
    var key: String { path ?? "\(origin)/\(name)" }
}

extension Inventory {
    /// The CLI from `TOOLS` that gives each host's version.
    private static let hostTools = [
        "Claude Code": "claude", "Cursor": "cursor", "Gemini CLI": "gemini",
        "OpenCode": "opencode", "Codex": "codex",
    ]

    /// The host a project skill folder belongs to: "Cursor · projects" is Cursor's. Nil for other folders.
    static func projectHost(_ key: String) -> String? {
        let suffix = " · projects"
        guard key.hasSuffix(suffix) else { return nil }
        let host = String(key.dropLast(suffix.count))
        return host == "Shared folder .agents" ? "Shared folder ~/.agents" : host
    }

    /// Skills that clash inside some agent; an older scanner only grouped them by name.
    var clashingSkillCount: Int {
        guard let clashes else { return duplicates.count }
        return Set(clashes.map(\.name)).count
    }

    /// Hosts with skills or an installed CLI, Claude Code first, then by size.
    var hosts: [Host] {
        var own: [String: [Skill]] = [:]
        var builtIn: [String: [Skill]] = [:]
        var project: [String: [Skill]] = [:]
        for (key, list) in skills {
            if let host = Self.projectHost(key) {
                project[host, default: []] += list
            } else if key == "Cursor (built-in)" {
                builtIn["Cursor", default: []] += list
            } else {
                own[key, default: []] += list
            }
        }
        let names = Set(own.keys).union(builtIn.keys).union(project.keys)
        let result: [Host] = names.compactMap { name in
            let version = Self.hostTools[name].flatMap(version(of:))
            let host = Host(name: name,
                            skills: (own[name] ?? []) + (builtIn[name] ?? []),
                            projectSkills: project[name] ?? [],
                            builtInCount: builtIn[name]?.count ?? 0,
                            version: version)
            return host.allSkills.isEmpty && version == nil ? nil : host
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
