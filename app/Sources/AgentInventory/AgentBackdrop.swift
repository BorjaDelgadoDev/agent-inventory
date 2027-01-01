import SwiftUI

/// The ground of an agent's screens: its colours as soft light from the corners and its logo, large and faint, in the
/// middle. The cards on top let part of it through (`EnvironmentValues.cardFill`).
struct AgentBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    /// The host's name; nil for the screens that belong to no agent.
    let name: String?

    var body: some View {
        ZStack {
            Theme.background
            // With opaque cards only slices of the logo would show between them.
            if let name, !reduceTransparency {
                let colors = Self.colors(for: name)
                ZStack {
                    glow(colors[0], opacity: 0.27, center: .topLeading, radius: 460)
                    glow(colors[1], opacity: 0.2, center: .bottomTrailing, radius: 480)
                    BackdropLogo(name: name, colors: colors)
                        .frame(width: 330, height: 330)
                        // A logo in its own colours is brighter than one in two.
                        .opacity(AgentIcons.colorMark(for: name) == nil ? 0.13 : 0.08)
                }
                .id(name)
                .transition(.opacity)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// The logo the host's tile shows, which is its desktop app's if it is installed: Claude's for Claude Code, and
    /// the cube for Grok Build, the former Cursor.
    static func markName(for name: String) -> String {
        switch name {
        case "Claude Code": return AgentIcons.appIcon(for: name) == nil ? name : "Claude"
        case "Grok Build": return "Cursor"
        default: return name
        }
    }

    private func glow(_ color: Color, opacity: Double, center: UnitPoint, radius: CGFloat) -> some View {
        RadialGradient(stops: [.init(color: color.opacity(opacity), location: 0),
                               .init(color: color.opacity(opacity * 0.4), location: 0.45),
                               .init(color: color.opacity(0), location: 1)],
                       center: center, startRadius: 0, endRadius: radius)
    }

    /// Two colours of each agent's brand. They are not the tile's: some of those are too dark or white to give light.
    static func colors(for name: String) -> [Color] {
        switch name {
        case "Claude Code": return [Color(hex: 0xD97757), Color(hex: 0xC96F45)]
        case "Codex": return [Color(hex: 0x5C82F5), Color(hex: 0x8377E0)]
        // Black and white brands: their light is silver.
        case "Cursor", "Cursor CLI", "Grok Build", "Grok Build CLI": return [Color(hex: 0x868E9F), Color(hex: 0x6F788E)]
        case "Antigravity CLI": return [Color(hex: 0x3186FF), Color(hex: 0xFC413D)]
        case "Gemini CLI": return [Color(hex: 0x207CFE), Color(hex: 0xEE4D5D)]
        case "OpenCode": return [Color(hex: 0x908D8B), Color(hex: 0x7A7674)]
        case "GitHub Copilot": return [Color(hex: 0x8957E5), Color(hex: 0x2F9440)]
        case "Junie": return [Color(hex: 0x2BAF68), Color(hex: 0x1FA35B)]
        default: return [Color(hex: 0x6C7389), Color(hex: 0x4A5064)]
        }
    }
}

/// A host's logo without its square. One without a logo only gets its colours.
private struct BackdropLogo: View {
    let name: String
    let colors: [Color]

    var body: some View {
        let light = LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
        if let mark = AgentIcons.colorMark(for: name) {
            ColorMarkView(mark: mark)
        } else if let mark = name == "Gemini CLI" ? AgentIcons.geminiCLI : AgentIcons.mark(for: AgentBackdrop.markName(for: name)) {
            MarkShape(path: mark).fill(light, style: FillStyle(eoFill: true))
        }
    }
}
