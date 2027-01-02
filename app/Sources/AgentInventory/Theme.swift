import AppKit
import SwiftUI

/// Colours and building blocks shared by every screen of the panel.
///
/// `scripts/build-app.sh` also compiles this file with `AppIcon.swift` alone to write the app icon, so it
/// must not use types from other files.
enum Theme {
    static let background = Color(hex: 0x121318)
    static let card = Color(hex: 0x1A1C24)
    static let cardBorder = Color(hex: 0x262935)
    static let raised = Color(hex: 0x232631)
    static let hover = Color(hex: 0x262935)
    static let well = Color(hex: 0x101116)
    static let line = Color(hex: 0x2F3240)

    static let text = Color(hex: 0xE8EAF0)
    static let strong = Color(hex: 0xF4F5F8)
    static let secondary = Color(hex: 0x9BA0B0)
    static let label = Color(hex: 0x8A8FA0)
    static let mono = Color(hex: 0xC3C7D3)

    static let accent = Color(hex: 0x5EE6B0)
    static let accentWell = Color(hex: 0x1C2B26)
    static let warning = Color(hex: 0xF5B454)
    static let warningWell = Color(hex: 0x3A2E1A)
    static let danger = Color(hex: 0xF07A6E)

    /// Green while the skill list fits its budget, amber from 80 %, red past it.
    static func budget(_ used: Int, of budget: Int) -> Color {
        let share = Double(used) / Double(max(budget, 1))
        return share >= 1 ? danger : share >= 0.8 ? warning : accent
    }

    static let panelWidth: CGFloat = 520
    static let panelHeight: CGFloat = 580
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

private struct OnBackdropKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Whether the screen has an agent's colours and logo behind (`AgentBackdrop`).
    var onBackdrop: Bool {
        get { self[OnBackdropKey.self] }
        set { self[OnBackdropKey.self] = newValue }
    }

    private var isTranslucent: Bool { onBackdrop && !accessibilityReduceTransparency }

    /// The ground of a card: it lets part of the backdrop through, if there is one.
    var cardFill: Color { isTranslucent ? Theme.card.opacity(0.55) : Theme.card }
    /// The band at the top of a tile, drawn over its card.
    var bandFill: Color { isTranslucent ? Theme.hover.opacity(0.55) : Theme.hover }
    /// Section titles: the usual grey would be too faint over the logo.
    var labelInk: Color { isTranslucent ? Theme.secondary : Theme.label }
    var cardStroke: Color { isTranslucent ? .white.opacity(0.09) : Theme.cardBorder }
}

/// A rounded section on the panel's ground.
struct Card<Content: View>: View {
    @Environment(\.cardFill) private var fill
    @Environment(\.cardStroke) private var stroke
    var padding = EdgeInsets(top: 12, leading: 8, bottom: 8, trailing: 8)
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(stroke))
    }
}

/// Small caps title at the top of a card, with an optional trailing view.
struct SectionTitle<Trailing: View>: View {
    @Environment(\.labelInk) private var ink
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.9)
                .foregroundStyle(ink)
            Spacer()
            trailing
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 6)
    }
}

extension SectionTitle where Trailing == EmptyView {
    init(_ title: String) { self.init(title: title) { EmptyView() } }
}

/// A full-width row that lights up under the pointer.
struct RowButton<Label: View>: View {
    var verticalPadding: CGFloat = 8
    let action: () -> Void
    @ViewBuilder let label: Label
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            label
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .padding(.horizontal, 8).padding(.vertical, verticalPadding)
                .background(hovering ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// A borderless icon or text button with a hover fill.
struct GhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        GhostBody(configuration: configuration)
    }

    private struct GhostBody: View {
        let configuration: Configuration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .padding(.horizontal, 8)
                .frame(minWidth: 28, minHeight: 28)
                .background(hovering || configuration.isPressed ? Theme.hover : .clear,
                            in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}

/// The square of a host: the icon of its desktop app if it is installed, else its logo, else its initials.
struct HostTile: View {
    let name: String
    var size: CGFloat = 38

    var body: some View {
        if let icon = AgentIcons.appIcon(for: name) {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size * 1.2, height: size * 1.2)  // App icons carry their own margin.
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else if name == "Gemini CLI" {
            GeminiCLITile(size: size)
        } else if let color = AgentIcons.colorMark(for: name) {
            ColorMarkTile(mark: color, fill: Self.style(for: name).fill, size: size)
        } else if AgentIcons.mark(for: name) != nil {
            MarkTile(name: name, size: size)
        } else {
            InitialsTile(name: name, size: size)
        }
    }

    static func style(for name: String) -> (initials: String, fill: Color, ink: Color) {
        let dark = Color(hex: 0x14151B)
        switch name {
        case "Claude Code": return ("CC", Color(hex: 0xD97757), Color(hex: 0x1A1208))
        case "Codex": return ("Cx", Color(hex: 0xE8EAF0), dark)
        case "Cursor", "Cursor CLI": return ("Cu", Color(hex: 0x3B5BDB), .white)
        case "Grok Build": return ("GB", Color(hex: 0x3B5BDB), .white)
        case "Grok Build CLI": return ("GB", Color(hex: 0x1E2029), .white)
        case "Antigravity CLI": return ("AG", Color(hex: 0x1E2029), .white)
        case "Gemini CLI": return ("Ge", Color(hex: 0x1F6FD6), .white)
        case "OpenCode": return ("OC", Color(hex: 0x7048D6), .white)
        case "GitHub Copilot": return ("GH", Color(hex: 0x3A3D4A), .white)
        case "Junie": return ("Ju", Color(hex: 0x3DDC84), dark)
        case "Shared folder ~/.agents": return ("~/", Color(hex: 0x3A3D4A), .white)
        default:
            let letters = name.split(separator: " ").prefix(2).compactMap(\.first)
            return (String(letters).uppercased(), Color(hex: 0x3A3D4A), .white)
        }
    }
}

/// The square with a host's initials.
struct InitialsTile: View {
    let name: String
    var size: CGFloat = 38

    var body: some View {
        let style = HostTile.style(for: name)
        Text(style.initials)
            .font(.system(size: size * 0.37, weight: .bold))
            .foregroundStyle(style.ink)
            .frame(width: size, height: size)
            .background(style.fill, in: RoundedRectangle(cornerRadius: size * 0.27))
    }
}

/// A capsule label: neutral, accent or warning.
struct Tag: View {
    enum Kind { case neutral, accent, warning }
    let text: String
    var kind: Kind = .neutral

    var body: some View {
        Text(Self.short(text))
            .lineLimit(1)
            .font(.system(size: 11, weight: kind == .neutral ? .regular : .semibold))
            .foregroundStyle(kind == .accent ? Theme.accent : kind == .warning ? Theme.warning : Theme.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(kind == .accent ? Theme.accentWell : kind == .warning ? Theme.warningWell : Theme.raised,
                        in: Capsule())
            .fixedSize()
            .help(text)
    }

    /// "project: my-project" becomes "my-project"; anything long is cut to 18 characters.
    static func short(_ text: String) -> String {
        let plain = text.hasPrefix("project: ") ? String(text.dropFirst(9))
            : text.hasPrefix("proyecto: ") ? String(text.dropFirst(10)) : text
        return plain.count > 18 ? String(plain.prefix(17)) + "…" : plain
    }
}

/// Token counts as the panel writes them: 640, 1.3k, 9.2k.
func tokenText(_ value: Int) -> String {
    value < 1000 ? "\(value)" : String(format: "%.1fk", Double(value) / 1000)
}

/// Shows a file or folder in Finder. Read-only, like the rest of the app.
func revealInFinder(_ path: String?) {
    guard let path, FileManager.default.fileExists(atPath: path) else { return }
    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
}
