import AppKit
import SwiftUI

/// What a host's tile shows, from best to simplest: the icon of its desktop app if it is installed, its
/// logo as a vector, or its initials (see `HostTile`).
enum AgentIcons {
    /// The desktop app that carries each host's name. Claude Code has no app of its own: it uses the Claude one.
    /// Cursor is now Grok Build: the panel calls the host by the app that is installed, and Cursor if both are.
    private static let appNames: [String: [String]] = [
        "Claude Code": ["Claude"], "Cursor": ["Cursor", "Grok Build"], "Grok Build": ["Grok Build"],
        "OpenCode": ["OpenCode"],
    ]

    /// Icons read from the Mac, with the time they were read. A missing app is remembered too, but only for a
    /// while, so an app installed or updated later shows up without restarting.
    private static var appIcons: [String: (icon: NSImage?, read: Date)] = [:]
    private static let appIconLife: TimeInterval = 60

    /// The icon of the host's desktop app, read from the Mac. Nothing is copied: it is the app's own.
    static func appIcon(for host: String) -> NSImage? {
        if let known = appIcons[host], Date().timeIntervalSince(known.read) < appIconLife { return known.icon }
        let folders = ["/Applications", NSHomeDirectory() + "/Applications"]
        let found = (appNames[host] ?? []).lazy
            .flatMap { name in folders.map { "\($0)/\(name).app" } }
            .first { FileManager.default.fileExists(atPath: $0) }
        let icon = found.map { NSWorkspace.shared.icon(forFile: $0) }
        appIcons[host] = (icon, Date())
        return icon
    }

    /// Logo paths on a 24 x 24 grid, from LobeHub Icons (MIT). The logos belong to their owners and only
    /// identify each agent. A host without one falls back to its initials.
    private static let markData: [String: String] = [
        "Claude Code": "M20.998 10.949H24v3.102h-3v3.028h-1.487V20H18v-2.921h-1.487V20H15v-2.921H9V20H7.488v-2.921H6V20H4.487v-2.921H3V14.05H0V10.95h3V5h17.998v5.949zM6 10.949h1.488V8.102H6v2.847zm10.51 0H18V8.102h-1.49v2.847z",
        "Claude": "M4.709 15.955l4.72-2.647.08-.23-.08-.128H9.2l-.79-.048-2.698-.073-2.339-.097-2.266-.122-.571-.121L0 11.784l.055-.352.48-.321.686.06 1.52.103 2.278.158 1.652.097 2.449.255h.389l.055-.157-.134-.098-.103-.097-2.358-1.596-2.552-1.688-1.336-.972-.724-.491-.364-.462-.158-1.008.656-.722.881.06.225.061.893.686 1.908 1.476 2.491 1.833.365.304.145-.103.019-.073-.164-.274-1.355-2.446-1.446-2.49-.644-1.032-.17-.619a2.97 2.97 0 01-.104-.729L6.283.134 6.696 0l.996.134.42.364.62 1.414 1.002 2.229 1.555 3.03.456.898.243.832.091.255h.158V9.01l.128-1.706.237-2.095.23-2.695.08-.76.376-.91.747-.492.584.28.48.685-.067.444-.286 1.851-.559 2.903-.364 1.942h.212l.243-.242.985-1.306 1.652-2.064.73-.82.85-.904.547-.431h1.033l.76 1.129-.34 1.166-1.064 1.347-.881 1.142-1.264 1.7-.79 1.36.073.11.188-.02 2.856-.606 1.543-.28 1.841-.315.833.388.091.395-.328.807-1.969.486-2.309.462-3.439.813-.042.03.049.061 1.549.146.662.036h1.622l3.02.225.79.522.474.638-.079.485-1.215.62-1.64-.389-3.829-.91-1.312-.329h-.182v.11l1.093 1.068 2.006 1.81 2.509 2.33.127.578-.322.455-.34-.049-2.205-1.657-.851-.747-1.926-1.62h-.128v.17l.444.649 2.345 3.521.122 1.08-.17.353-.608.213-.668-.122-1.374-1.925-1.415-2.167-1.143-1.943-.14.08-.674 7.254-.316.37-.729.28-.607-.461-.322-.747.322-1.476.389-1.924.315-1.53.286-1.9.17-.632-.012-.042-.14.018-1.434 1.967-2.18 2.945-1.726 1.845-.414.164-.717-.37.067-.662.401-.589 2.388-3.036 1.44-1.882.93-1.086-.006-.158h-.055L4.132 18.56l-1.13.146-.487-.456.061-.746.231-.243 1.908-1.312-.006.006z",
        "Codex": "M8.086.457a6.105 6.105 0 013.046-.415c1.333.153 2.521.72 3.564 1.7a.117.117 0 00.107.029c1.408-.346 2.762-.224 4.061.366l.063.03.154.076c1.357.703 2.33 1.77 2.918 3.198.278.679.418 1.388.421 2.126a5.655 5.655 0 01-.18 1.631.167.167 0 00.04.155 5.982 5.982 0 011.578 2.891c.385 1.901-.01 3.615-1.183 5.14l-.182.22a6.063 6.063 0 01-2.934 1.851.162.162 0 00-.108.102c-.255.736-.511 1.364-.987 1.992-1.199 1.582-2.962 2.462-4.948 2.451-1.583-.008-2.986-.587-4.21-1.736a.145.145 0 00-.14-.032c-.518.167-1.04.191-1.604.185a5.924 5.924 0 01-2.595-.622 6.058 6.058 0 01-2.146-1.781c-.203-.269-.404-.522-.551-.821a7.74 7.74 0 01-.495-1.283 6.11 6.11 0 01-.017-3.064.166.166 0 00.008-.074.115.115 0 00-.037-.064 5.958 5.958 0 01-1.38-2.202 5.196 5.196 0 01-.333-1.589 6.915 6.915 0 01.188-2.132c.45-1.484 1.309-2.648 2.577-3.493.282-.188.55-.334.802-.438.286-.12.573-.22.861-.304a.129.129 0 00.087-.087A6.016 6.016 0 015.635 2.31C6.315 1.464 7.132.846 8.086.457zm-.804 7.85a.848.848 0 00-1.473.842l1.694 2.965-1.688 2.848a.849.849 0 001.46.864l1.94-3.272a.849.849 0 00.007-.854l-1.94-3.393zm5.446 6.24a.849.849 0 000 1.695h4.848a.849.849 0 000-1.696h-4.848z",
        "Cursor": "M22.106 5.68L12.5.135a.998.998 0 00-.998 0L1.893 5.68a.84.84 0 00-.419.726v11.186c0 .3.16.577.42.727l9.607 5.547a.999.999 0 00.998 0l9.608-5.547a.84.84 0 00.42-.727V6.407a.84.84 0 00-.42-.726zm-.603 1.176L12.228 22.92c-.063.108-.228.064-.228-.061V12.34a.59.59 0 00-.295-.51l-9.11-5.26c-.107-.062-.063-.228.062-.228h18.55c.264 0 .428.286.296.514z",
        "Grok Build": "M9.27 15.29l7.978-5.897c.391-.29.95-.177 1.137.272.98 2.369.542 5.215-1.41 7.169-1.951 1.954-4.667 2.382-7.149 1.406l-2.711 1.257c3.889 2.661 8.611 2.003 11.562-.953 2.341-2.344 3.066-5.539 2.388-8.42l.006.007c-.983-4.232.242-5.924 2.75-9.383.06-.082.12-.164.179-.248l-3.301 3.305v-.01L9.267 15.292M7.623 16.723c-2.792-2.67-2.31-6.801.071-9.184 1.761-1.763 4.647-2.483 7.166-1.425l2.705-1.25a7.808 7.808 0 00-1.829-1A8.975 8.975 0 005.984 5.83c-2.533 2.536-3.33 6.436-1.962 9.764 1.022 2.487-.653 4.246-2.34 6.022-.599.63-1.199 1.259-1.682 1.925l7.62-6.815",
        "OpenCode": "M16 6H8v12h8V6zm4 16H4V2h16v20z",
        "GitHub Copilot": "M19.245 5.364c1.322 1.36 1.877 3.216 2.11 5.817.622 0 1.2.135 1.592.654l.73.964c.21.278.323.61.323.955v2.62c0 .339-.173.669-.453.868C20.239 19.602 16.157 21.5 12 21.5c-4.6 0-9.205-2.583-11.547-4.258-.28-.2-.452-.53-.453-.868v-2.62c0-.345.113-.679.321-.956l.73-.963c.392-.517.974-.654 1.593-.654l.029-.297c.25-2.446.81-4.213 2.082-5.52 2.461-2.54 5.71-2.851 7.146-2.864h.198c1.436.013 4.685.323 7.146 2.864zm-7.244 4.328c-.284 0-.613.016-.962.05-.123.447-.305.85-.57 1.108-1.05 1.023-2.316 1.18-2.994 1.18-.638 0-1.306-.13-1.851-.464-.516.165-1.012.403-1.044.996a65.882 65.882 0 00-.063 2.884l-.002.48c-.002.563-.005 1.126-.013 1.69.002.326.204.63.51.765 2.482 1.102 4.83 1.657 6.99 1.657 2.156 0 4.504-.555 6.985-1.657a.854.854 0 00.51-.766c.03-1.682.006-3.372-.076-5.053-.031-.596-.528-.83-1.046-.996-.546.333-1.212.464-1.85.464-.677 0-1.942-.157-2.993-1.18-.266-.258-.447-.661-.57-1.108-.32-.032-.64-.049-.96-.05zm-2.525 4.013c.539 0 .976.426.976.95v1.753c0 .525-.437.95-.976.95a.964.964 0 01-.976-.95v-1.752c0-.525.437-.951.976-.951zm5 0c.539 0 .976.426.976.95v1.753c0 .525-.437.95-.976.95a.964.964 0 01-.976-.95v-1.752c0-.525.437-.951.976-.951zM7.635 5.087c-1.05.102-1.935.438-2.385.906-.975 1.037-.765 3.668-.21 4.224.405.394 1.17.657 1.995.657h.09c.649-.013 1.785-.176 2.73-1.11.435-.41.705-1.433.675-2.47-.03-.834-.27-1.52-.63-1.813-.39-.336-1.275-.482-2.265-.394zm6.465.394c-.36.292-.6.98-.63 1.813-.03 1.037.24 2.06.675 2.47.968.957 2.136 1.104 2.776 1.11h.044c.825 0 1.59-.263 1.995-.657.555-.556.765-3.187-.21-4.224-.45-.468-1.335-.804-2.385-.906-.99-.088-1.875.058-2.265.394zM12 7.615c-.24 0-.525.015-.84.044.03.16.045.336.06.526l-.001.159a2.94 2.94 0 01-.014.25c.225-.022.425-.027.612-.028h.366c.187 0 .387.006.612.028-.015-.146-.015-.277-.015-.409.015-.19.03-.365.06-.526a9.29 9.29 0 00-.84-.044z",
        "Junie": "M24 9.333C24 18.666 20 24 9.333 24H8v-8h1.333C14 16 16 14 16 9.333V8h8v1.333zM8 16H0V8h8v8zM16 8H8V0h8v8z",
    ]

    private static let marks: [String: Path] = markData.mapValues(SVGPath.parse)

    /// Command line tools with the logo of the product they belong to.
    private static let cliMarks = ["Cursor CLI": "Cursor", "Grok Build CLI": "Grok Build"]

    static func mark(for host: String) -> Path? { marks[cliMarks[host] ?? host] }

    /// A logo that keeps its own colours: patches of blurred colour cut to a shape, as in its SVG.
    struct ColorMark {
        let shape: Path
        let patches: [(path: Path, color: Color, blur: CGFloat)]
    }

    private static let antigravity = ColorMark(shape: SVGPath.parse("M21.751 22.607c1.34 1.005 3.35.335 1.508-1.508C17.73 15.74 18.904 1 12.037 1 5.17 1 6.342 15.74.815 21.1c-2.01 2.009.167 2.511 1.507 1.506 5.192-3.517 4.857-9.714 9.715-9.714 4.857 0 4.522 6.197 9.714 9.715z"), patches: [
        (SVGPath.parse("M-1.018-3.992c-.408 3.591 2.686 6.89 6.91 7.37 4.225.48 7.98-2.043 8.387-5.633.408-3.59-2.686-6.89-6.91-7.37-4.225-.479-7.98 2.043-8.387 5.633z"), Color(hex: 0xFFE432), 1.117),
        (SVGPath.parse("M15.269 7.747c1.058 4.557 5.691 7.374 10.348 6.293 4.657-1.082 7.575-5.653 6.516-10.21-1.058-4.556-5.691-7.374-10.348-6.292-4.657 1.082-7.575 5.653-6.516 10.21z"), Color(hex: 0xFC413D), 5.4),
        (SVGPath.parse("M-12.443 10.804c1.338 4.703 7.36 7.11 13.453 5.378 6.092-1.733 9.947-6.95 8.61-11.652C8.282-.173 2.26-2.58-3.833-.848-9.925.884-13.78 6.1-12.443 10.804z"), Color(hex: 0x00B95C), 4.591),
        (SVGPath.parse("M-12.443 10.804c1.338 4.703 7.36 7.11 13.453 5.378 6.092-1.733 9.947-6.95 8.61-11.652C8.282-.173 2.26-2.58-3.833-.848-9.925.884-13.78 6.1-12.443 10.804z"), Color(hex: 0x00B95C), 4.591),
        (SVGPath.parse("M-7.608 14.703c3.352 3.424 9.126 3.208 12.896-.483 3.77-3.69 4.108-9.459.756-12.883C2.69-2.087-3.083-1.871-6.853 1.82c-3.77 3.69-4.108 9.458-.755 12.883z"), Color(hex: 0x00B95C), 4.591),
        (SVGPath.parse("M9.932 27.617c1.04 4.482 5.384 7.303 9.7 6.3 4.316-1.002 6.971-5.448 5.93-9.93-1.04-4.483-5.384-7.304-9.7-6.301-4.316 1.002-6.971 5.448-5.93 9.93z"), Color(hex: 0x3186FF), 4.363),
        (SVGPath.parse("M2.572-8.185C.392-3.329 2.778 2.472 7.9 4.771c5.122 2.3 11.042.227 13.222-4.63 2.18-4.855-.205-10.656-5.327-12.955-5.122-2.3-11.042-.227-13.222 4.63z"), Color(hex: 0xFBBC04), 3.954),
        (SVGPath.parse("M-3.267 38.686c-5.277-2.072 3.742-19.117 5.984-24.83 2.243-5.712 8.34-8.664 13.616-6.592 5.278 2.071 11.533 13.482 9.29 19.195-2.242 5.713-23.613 14.298-28.89 12.227z"), Color(hex: 0x3186FF), 3.531),
        (SVGPath.parse("M28.71 17.471c-1.413 1.649-5.1.808-8.236-1.878-3.135-2.687-4.531-6.201-3.118-7.85 1.412-1.649 5.1-.808 8.235 1.878s4.532 6.2 3.119 7.85z"), Color(hex: 0x749BFF), 3.159),
        (SVGPath.parse("M18.163 9.077c5.81 3.93 12.502 4.19 14.946.577 2.443-3.612-.287-9.727-6.098-13.658-5.81-3.931-12.502-4.19-14.946-.577-2.443 3.612.287 9.727 6.098 13.658z"), Color(hex: 0xFC413D), 2.669),
        (SVGPath.parse("M-.915 2.684c-1.44 3.473-.97 6.967 1.05 7.804 2.02.837 4.824-1.3 6.264-4.772 1.44-3.473.97-6.967-1.05-7.804-2.02-.837-4.824 1.3-6.264 4.772z"), Color(hex: 0xFFEE48), 3.303),
    ])

    static func colorMark(for host: String) -> ColorMark? { host == "Antigravity CLI" ? antigravity : nil }

    /// Gemini CLI's frame and chevron, drawn dark over a gradient square.
    static let geminiCLI = SVGPath.parse("M19.74 1.444a2.816 2.816 0 012.816 2.816v15.48a2.816 2.816 0 01-2.816 2.816H4.26a2.816 2.816 0 01-2.816-2.816V4.26A2.816 2.816 0 014.26 1.444h15.48zM7.236 8.564l7.752 3.728-7.752 3.727v2.802l9.557-4.596v-3.866L7.236 5.763v2.801z")
}

/// A host's logo in its colours, on a rounded square.
struct MarkTile: View {
    let name: String
    var size: CGFloat = 38

    var body: some View {
        let style = HostTile.style(for: name)
        MarkShape(path: AgentIcons.mark(for: name) ?? Path())
            .fill(style.ink, style: FillStyle(eoFill: true))  // The logos come with holes cut out.
            .padding(size * 0.2)
            .frame(width: size, height: size)
            .background(style.fill, in: RoundedRectangle(cornerRadius: size * 0.27))
            .accessibilityHidden(true)
    }
}

/// A logo with its own colours on a rounded square.
struct ColorMarkTile: View {
    let mark: AgentIcons.ColorMark
    let fill: Color
    var size: CGFloat = 38

    var body: some View {
        ColorMarkView(mark: mark)
            .padding(size * 0.2)
            .frame(width: size, height: size)
            .background(fill, in: RoundedRectangle(cornerRadius: size * 0.27))
            .accessibilityHidden(true)
    }
}

/// A logo with its own colours, without a ground, as large as its frame.
struct ColorMarkView: View {
    let mark: AgentIcons.ColorMark

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width, geo.size.height) / 24
            ZStack {
                ForEach(mark.patches.indices, id: \.self) { i in
                    MarkShape(path: mark.patches[i].path)
                        .fill(mark.patches[i].color)
                        .blur(radius: mark.patches[i].blur * scale)
                }
            }
            .mask(MarkShape(path: mark.shape))
        }
    }
}

/// Gemini CLI's logo: its gradient square with a dark frame and chevron. It fills the whole tile.
struct GeminiCLITile: View {
    var size: CGFloat = 38

    var body: some View {
        RoundedRectangle(cornerRadius: size * 4.39 / 24)
            .fill(LinearGradient(
                stops: [.init(color: Color(hex: 0xEE4D5D), location: 0),
                        .init(color: Color(hex: 0xB381DD), location: 0.328),
                        .init(color: Color(hex: 0x207CFE), location: 0.476)],
                startPoint: UnitPoint(x: 1, y: 6.587 / 24),
                endPoint: UnitPoint(x: 0, y: 16.494 / 24)))
            .overlay(MarkShape(path: AgentIcons.geminiCLI)
                .fill(Color(hex: 0x1E1E2E), style: FillStyle(eoFill: true)))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A path drawn on a 24 x 24 grid, scaled to fit its frame.
struct MarkShape: Shape {
    let path: Path

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        let dx = rect.midX - 12 * scale
        let dy = rect.midY - 12 * scale
        return path.applying(CGAffineTransform(scaleX: scale, y: scale).concatenating(CGAffineTransform(translationX: dx, y: dy)))
    }
}

/// Reads the `d` attribute of an SVG path: every command, absolute or relative. Arcs become cubic curves.
enum SVGPath {
    static func parse(_ data: String) -> Path {
        var reader = Reader(chars: Array(data))
        var path = Path()
        var cur = CGPoint.zero, start = CGPoint.zero
        var lastCubic: CGPoint?, lastQuad: CGPoint?
        var command: Character = " "

        func reflect(_ control: CGPoint?) -> CGPoint {
            control.map { CGPoint(x: 2 * cur.x - $0.x, y: 2 * cur.y - $0.y) } ?? cur
        }

        while true {
            reader.skipSeparators()
            guard let next = reader.peek else { break }
            if next.isLetter {
                command = next
                reader.advance()
                if command == "Z" || command == "z" {
                    path.closeSubpath()
                    cur = start
                    lastCubic = nil
                    lastQuad = nil
                    continue
                }
            } else if command == " " || command == "Z" || command == "z" {
                break
            }
            let relative = command.isLowercase
            let origin = relative ? cur : .zero
            var cubic: CGPoint?, quad: CGPoint?

            switch Character(command.uppercased()) {
            case "M":
                guard let v = reader.numbers(2) else { return path }
                cur = CGPoint(x: origin.x + v[0], y: origin.y + v[1])
                start = cur
                path.move(to: cur)
                command = relative ? "l" : "L"
            case "L":
                guard let v = reader.numbers(2) else { return path }
                cur = CGPoint(x: origin.x + v[0], y: origin.y + v[1])
                path.addLine(to: cur)
            case "H":
                guard let v = reader.numbers(1) else { return path }
                cur = CGPoint(x: origin.x + v[0], y: cur.y)
                path.addLine(to: cur)
            case "V":
                guard let v = reader.numbers(1) else { return path }
                cur = CGPoint(x: cur.x, y: origin.y + v[0])
                path.addLine(to: cur)
            case "C":
                guard let v = reader.numbers(6) else { return path }
                let c1 = CGPoint(x: origin.x + v[0], y: origin.y + v[1])
                let c2 = CGPoint(x: origin.x + v[2], y: origin.y + v[3])
                cur = CGPoint(x: origin.x + v[4], y: origin.y + v[5])
                path.addCurve(to: cur, control1: c1, control2: c2)
                cubic = c2
            case "S":
                guard let v = reader.numbers(4) else { return path }
                let c1 = reflect(lastCubic)
                let c2 = CGPoint(x: origin.x + v[0], y: origin.y + v[1])
                cur = CGPoint(x: origin.x + v[2], y: origin.y + v[3])
                path.addCurve(to: cur, control1: c1, control2: c2)
                cubic = c2
            case "Q":
                guard let v = reader.numbers(4) else { return path }
                let c = CGPoint(x: origin.x + v[0], y: origin.y + v[1])
                cur = CGPoint(x: origin.x + v[2], y: origin.y + v[3])
                path.addQuadCurve(to: cur, control: c)
                quad = c
            case "T":
                guard let v = reader.numbers(2) else { return path }
                let c = reflect(lastQuad)
                cur = CGPoint(x: origin.x + v[0], y: origin.y + v[1])
                path.addQuadCurve(to: cur, control: c)
                quad = c
            case "A":
                guard let v = reader.numbers(3), let large = reader.flag(), let sweep = reader.flag(),
                      let end = reader.numbers(2) else { return path }
                let to = CGPoint(x: origin.x + end[0], y: origin.y + end[1])
                addArc(to: &path, from: cur, to: to, radii: CGSize(width: v[0], height: v[1]),
                       rotation: v[2], large: large, sweep: sweep)
                cur = to
            default:
                return path
            }
            lastCubic = cubic
            lastQuad = quad
        }
        return path
    }

    /// An SVG arc (endpoint form) as cubic curves, one for each quarter turn.
    private static func addArc(to path: inout Path, from p0: CGPoint, to p1: CGPoint, radii: CGSize,
                               rotation: CGFloat, large: Bool, sweep: Bool) {
        var rx = abs(radii.width), ry = abs(radii.height)
        guard p0 != p1 else { return }
        guard rx > 0, ry > 0 else { path.addLine(to: p1); return }
        let phi = rotation * .pi / 180
        let cosPhi = cos(phi), sinPhi = sin(phi)
        let dx = (p0.x - p1.x) / 2, dy = (p0.y - p1.y) / 2
        let x1 = cosPhi * dx + sinPhi * dy
        let y1 = -sinPhi * dx + cosPhi * dy
        let scale = x1 * x1 / (rx * rx) + y1 * y1 / (ry * ry)
        if scale > 1 { rx *= scale.squareRoot(); ry *= scale.squareRoot() }
        let numerator = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let denominator = rx * rx * y1 * y1 + ry * ry * x1 * x1
        let sign: CGFloat = large == sweep ? -1 : 1
        let k = sign * max(0, numerator / denominator).squareRoot()
        let cx1 = k * rx * y1 / ry, cy1 = -k * ry * x1 / rx
        let cx = cosPhi * cx1 - sinPhi * cy1 + (p0.x + p1.x) / 2
        let cy = sinPhi * cx1 + cosPhi * cy1 + (p0.y + p1.y) / 2
        func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            atan2(ux * vy - uy * vx, ux * vx + uy * vy)
        }
        let theta = angle(1, 0, (x1 - cx1) / rx, (y1 - cy1) / ry)
        var delta = angle((x1 - cx1) / rx, (y1 - cy1) / ry, (-x1 - cx1) / rx, (-y1 - cy1) / ry)
        if !sweep && delta > 0 { delta -= 2 * .pi } else if sweep && delta < 0 { delta += 2 * .pi }
        let pieces = max(1, Int((abs(delta) / (.pi / 2)).rounded(.up)))
        let step = delta / CGFloat(pieces)
        let t = 4 / 3 * tan(step / 4)
        func map(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: cx + rx * x * cosPhi - ry * y * sinPhi, y: cy + rx * x * sinPhi + ry * y * cosPhi)
        }
        for i in 0..<pieces {
            let a1 = theta + CGFloat(i) * step, a2 = a1 + step
            path.addCurve(to: map(cos(a2), sin(a2)),
                          control1: map(cos(a1) - t * sin(a1), sin(a1) + t * cos(a1)),
                          control2: map(cos(a2) + t * sin(a2), sin(a2) - t * cos(a2)))
        }
    }

    private struct Reader {
        let chars: [Character]
        var index = 0

        var peek: Character? { index < chars.count ? chars[index] : nil }
        mutating func advance() { index += 1 }

        mutating func skipSeparators() {
            while let c = peek, c == " " || c == "," || c == "\n" || c == "\t" { index += 1 }
        }

        /// A number such as `-.5`, `12.3` or `1e-3`. Two numbers can touch: `.5.5` is 0.5 and 0.5.
        mutating func number() -> CGFloat? {
            skipSeparators()
            let begin = index
            if let c = peek, c == "-" || c == "+" { index += 1 }
            var digits = 0, dot = false
            while let c = peek {
                if c.isASCII && c.isNumber { digits += 1 } else if c == "." && !dot { dot = true } else { break }
                index += 1
            }
            guard digits > 0 else { index = begin; return nil }
            if let c = peek, c == "e" || c == "E" {
                var look = index + 1
                if look < chars.count, chars[look] == "-" || chars[look] == "+" { look += 1 }
                if look < chars.count, chars[look].isNumber {
                    index = look
                    while let d = peek, d.isNumber { index += 1 }
                }
            }
            return Double(String(chars[begin..<index])).map { CGFloat($0) }
        }

        mutating func numbers(_ count: Int) -> [CGFloat]? {
            var values: [CGFloat] = []
            for _ in 0..<count {
                guard let v = number() else { return nil }
                values.append(v)
            }
            return values
        }

        /// An arc flag is a single 0 or 1 and may be glued to the next number.
        mutating func flag() -> Bool? {
            skipSeparators()
            guard let c = peek, c == "0" || c == "1" else { return nil }
            index += 1
            return c == "1"
        }
    }
}
