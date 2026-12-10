import Foundation

/// The subset of `inventory.json` the app reads. Unknown fields are ignored.
struct Inventory: Decodable {
    struct Skill: Decodable { let name: String; let origin: String; let tokens: Int }
    struct Agent: Decodable { let name: String; let source: String; let model: String }
    struct Plugin: Decodable { let name: String; let version: String; let enabled: String }
    struct Place: Decodable { let `where`: String }
    struct Duplicate: Decodable {
        let name: String
        let count: Int
        let identical: Bool
        let places: [Place]
    }
    struct Tool: Decodable { let name: String; let installed: Bool }
    struct Change: Decodable {
        let when: String
        let added: [String]
        let removed: [String]
        let note: String?
    }

    let generated: String
    let skills: [String: [Skill]]
    let agents: [Agent]
    let plugins: [Plugin]
    let duplicates: [Duplicate]
    let hooks: [Hook]
    let mcp: [Mcp]
    let tools: [Tool]
    let changes: [Change]

    struct Hook: Decodable { let event: String }
    struct Mcp: Decodable { let name: String }

    var claudeSkillCount: Int { skills["Claude Code"]?.count ?? 0 }
    var claudeSkillTokens: Int { skills["Claude Code"]?.reduce(0) { $0 + $1.tokens } ?? 0 }
}
