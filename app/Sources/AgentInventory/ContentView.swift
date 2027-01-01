import AppKit
import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case overview = "Overview", duplicates = "Duplicates", changes = "Changes"
    var id: String { rawValue }

    func title(_ tr: Tr) -> String {
        switch self {
        case .overview: return tr("Overview", "Resumen")
        case .duplicates: return tr("Duplicates", "Duplicadas")
        case .changes: return tr("Changes", "Cambios")
        }
    }

    var symbol: String {
        switch self {
        case .overview: return "square.grid.2x2"
        case .duplicates: return "doc.on.doc"
        case .changes: return "clock"
        }
    }
}

/// Where the panel is: one of the tabs, or a drill-in on one host.
enum Route: Equatable {
    case tab(Tab)
    case host(String)
    case skills(String)
    /// A list opened from a host's detail, or from the overview when there is no host.
    case items(ItemKind, host: String? = nil)

    /// The agent the screen belongs to, if any.
    var host: String? {
        switch self {
        case .tab: return nil
        case .host(let name), .skills(let name): return name
        case .items(_, let host): return host
        }
    }
}

struct ContentView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var store: Store
    @State private var route: Route
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .system

    private var tr: Tr { Tr(spanish: language.isSpanish) }

    init(store: Store, route: Route = .tab(.overview)) {
        self.store = store
        _route = State(initialValue: route)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let inventory = store.inventory {
                screen(for: inventory)
            } else {
                PanelHeader(store: store)
                if store.isScanning { FirstScanView() } else { NoDataView(store: store) }
                PanelFooter(text: tr("Scans every 30 minutes", "Escanea cada 30 minutos"))
            }
        }
        .padding(EdgeInsets(top: 16, leading: 14, bottom: 10, trailing: 14))
        .frame(width: Theme.panelWidth, height: Theme.panelHeight, alignment: .top)
        .background(AgentBackdrop(name: backdrop)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: backdrop))
        .foregroundStyle(Theme.text)
        .environment(\.onBackdrop, backdrop != nil)
        .environment(\.colorScheme, .dark)
        .environment(\.tr, tr)
    }

    /// Whose colours go behind the screen.
    private var backdrop: String? { store.inventory == nil ? nil : route.host }

    @ViewBuilder
    private func screen(for inventory: Inventory) -> some View {
        switch route {
        case .tab(let tab):
            PanelHeader(store: store)
            TabBar(selection: tabBinding, duplicates: inventory.clashingSkillCount)
            if store.failed { ErrorBanner(store: store) }
            switch tab {
            case .overview: OverviewView(inventory: inventory, route: $route)
            case .duplicates: DuplicatesView(inventory: inventory)
            case .changes: ChangesView(inventory: inventory)
            }
            PanelFooter(text: footerText(tab, inventory))
        case .host(let name):
            if let host = inventory.hosts.first(where: { $0.name == name }) {
                HostDetailView(inventory: inventory, host: host, route: $route)
            } else {
                MissingView(route: $route)
            }
        case .items(let kind, let host):
            ItemsView(inventory: inventory, kind: kind, host: host, route: $route)
        case .skills(let name):
            if let host = inventory.hosts.first(where: { $0.name == name }) {
                SkillsView(host: host, route: $route)
            } else {
                MissingView(route: $route)
            }
        }
    }

    private var tabBinding: Binding<Tab> {
        Binding(
            get: { if case .tab(let tab) = route { return tab } else { return .overview } },
            set: { route = .tab($0) })
    }

    private func footerText(_ tab: Tab, _ inventory: Inventory) -> String {
        switch tab {
        case .overview: return tr("Scans every 30 minutes", "Escanea cada 30 minutos")
        case .duplicates:
            let clashes = inventory.shownClashes ?? []
            return clashes.isEmpty
                ? tr("No agent finds a skill twice", "Ningún agente encuentra una skill dos veces")
                : tr("Duplicated ", "Duplicadas ") + Inventory.clashPlaces(clashes, tr)
        case .changes: return tr("Keeping the last 30 changes", "Se guardan los últimos 30 cambios")
        }
    }
}

// MARK: - Header, tabs and footer

struct PanelHeader: View {
    @Environment(\.tr) private var tr
    @ObservedObject var store: Store

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: AppIcon.tile)
                .resizable()
                .frame(width: 36, height: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(BuildVariant.name).font(.system(size: 15, weight: .semibold))
                ScanStatus(store: store)
            }
            Spacer()
            SettingsMenu()
            Button { store.refresh() } label: {
                HStack(spacing: 6) {
                    if store.isScanning {
                        ProgressView().controlSize(.small).scaleEffect(0.6).frame(width: 14, height: 14)
                    } else {
                        Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .semibold))
                    }
                    Text(store.isScanning ? tr("Scanning", "Escaneando") : tr("Scan", "Escanear"))
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(store.isScanning ? Theme.secondary : Theme.text)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(Capsule().fill(Theme.card).overlay(Capsule().strokeBorder(Theme.line)))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .focusable(false)
            .disabled(store.isScanning)
        }
        .padding(.horizontal, 4)
    }
}

/// "Up to date · 4 min ago", or why it isn't. The header leaves about 130 pt for it, so keep it short.
struct ScanStatus: View {
    @Environment(\.tr) private var tr
    @ObservedObject var store: Store

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            HStack(spacing: 6) {
                if !store.isScanning {
                    Circle().fill(dotColor(now: context.date)).frame(width: 6, height: 6)
                }
                Text(text(now: context.date)).lineLimit(1)
            }
            .font(.system(size: 12))
            .foregroundStyle(store.failed ? Theme.warning : Theme.secondary)
        }
    }

    private func dotColor(now: Date) -> Color {
        store.failed ? Theme.warning : store.inventory == nil || store.isStale(now: now) ? Theme.label : Theme.accent
    }

    private func text(now: Date) -> String {
        if store.isScanning { return tr("Scanning…", "Escaneando…") }
        let date = store.inventory?.generatedDate
        if store.failed {
            guard let date else { return tr("Last scan failed", "Falló el último escaneo") }
            // ErrorBanner, right below, already says that the scan failed.
            guard Calendar.current.isDate(date, inSameDayAs: now) else {
                let day = date.formatted(.dateTime.day().month(.abbreviated).locale(tr.locale))
                return tr("Data from \(day)", "Datos del \(day)")
            }
            let time = tr.time(date)
            return tr("Data from \(time)", "Datos de las \(time)")
        }
        guard let date else { return tr("Not scanned yet", "Aún sin escanear") }
        if now.timeIntervalSince(date) < 60 {
            return tr("Up to date · just now", "Al día · ahora mismo")
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = tr.locale
        formatter.unitsStyle = .short
        let ago = formatter.localizedString(for: date, relativeTo: now)
        return store.isStale(now: now) ? tr("Scanned \(ago)", "Escaneado \(ago)")
            : tr("Up to date · \(ago)", "Al día · \(ago)")
    }
}

struct TabBar: View {
    @Environment(\.tr) private var tr
    @Binding var selection: Tab
    let duplicates: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Tab.allCases) { tab in
                let active = tab == selection
                Button { selection = tab } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(active ? Theme.accent : Theme.label)
                        Text(tab.title(tr))
                        if tab == .duplicates, duplicates > 0 {
                            Text("\(duplicates)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Theme.warning)
                                .padding(.horizontal, 6)
                                .background(Theme.warningWell, in: Capsule())
                        }
                    }
                    .font(.system(size: 13, weight: active ? .semibold : .medium))
                    .foregroundStyle(active ? Theme.strong : Theme.secondary)
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .background(active ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(active ? Color(hex: 0x33364A) : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Theme.well, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(hex: 0x23252F)))
    }
}

struct PanelFooter: View {
    @Environment(\.tr) private var tr
    let text: String

    /// The bundle's version, for bug reports. A binary run outside the bundle, as `swift run` does, has none.
    private static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String

    var body: some View {
        HStack {
            Text(text)
            Spacer()
            if let version = Self.version {
                Text(version)
                    .help(tr("Agent Inventory version", "Versión de Agent Inventory"))
            }
            Button(tr("Quit", "Salir")) { NSApplication.shared.terminate(nil) }
                .buttonStyle(GhostButtonStyle())
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(Theme.secondary)
        .padding(.horizontal, 4)
    }
}

/// Header of a drill-in screen: back button, title and subtitle.
struct DetailHeader<Leading: View>: View {
    @Environment(\.tr) private var tr
    let title: String
    let subtitle: String
    let back: () -> Void
    @ViewBuilder var leading: Leading

    var body: some View {
        HStack(spacing: 10) {
            Button(action: back) {
                Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold))
            }
            .buttonStyle(GhostButtonStyle())
            .foregroundStyle(Theme.mono)
            .accessibilityLabel(tr("Back", "Atrás"))
            leading
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 16, weight: .bold))
                Text(subtitle).font(.system(size: 12)).foregroundStyle(Theme.secondary).lineLimit(1)
            }
            Spacer()
        }
    }
}

// MARK: - States

struct ErrorBanner: View {
    @Environment(\.tr) private var tr
    @ObservedObject var store: Store

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(store.failure?.title(tr) ?? "", systemImage: "exclamationmark.triangle")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.warning)
            Text(store.failure?.detail(tr) ?? "")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color(hex: 0xE8D9BE))
                .lineLimit(2)
            HStack(spacing: 8) {
                Button(tr("Try again", "Reintentar")) { store.refresh() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x1F1708))
                    .padding(.horizontal, 12).frame(height: 26)
                    .background(Theme.warning, in: RoundedRectangle(cornerRadius: 7))
                Button(tr("Copy details", "Copiar detalles")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(store.failure?.fullDetail(tr) ?? "", forType: .string)
                }
                .buttonStyle(GhostButtonStyle())
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color(hex: 0xE8D9BE))
            }
            .padding(.top, 2)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: 0x241D12), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(hex: 0x4A3A1E)))
        .accessibilityElement(children: .contain)
    }
}

/// Placeholder rows while the very first scan runs.
struct FirstScanView: View {
    @Environment(\.tr) private var tr
    @State private var dim = false

    var body: some View {
        Card(padding: EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14)) {
            VStack(alignment: .leading, spacing: 18) {
                ForEach([0.55, 0.4, 0.48], id: \.self) { width in
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 10).fill(Theme.hover).frame(width: 38, height: 38)
                        VStack(alignment: .leading, spacing: 7) {
                            RoundedRectangle(cornerRadius: 4).fill(Theme.hover).frame(width: 300 * width, height: 10)
                            RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0x202330)).frame(width: 300 * (width + 0.25), height: 8)
                        }
                    }
                }
            }
        }
        .opacity(dim ? 0.5 : 1)
        .onAppear { withAnimation(.easeInOut(duration: 0.8).repeatForever()) { dim = true } }
        .accessibilityLabel(tr("Scanning", "Escaneando"))
        Spacer()
    }
}

struct NoDataView: View {
    @Environment(\.tr) private var tr
    @ObservedObject var store: Store

    var body: some View {
        if store.failed { ErrorBanner(store: store) }
        EmptyState(symbol: "tray", title: tr("No data yet", "Aún no hay datos"),
                   message: tr("Run a scan to list what each coding agent has installed.",
                               "Escanea para ver qué tiene instalado cada agente de código."))
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 48, height: 48)
                .background(Theme.accentWell, in: Circle())
            Text(title).font(.system(size: 15, weight: .semibold))
            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 260)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.cardBorder))
    }
}

/// Shown if a host disappears from the inventory while its screen is open.
struct MissingView: View {
    @Environment(\.tr) private var tr
    @Binding var route: Route

    var body: some View {
        EmptyState(symbol: "questionmark", title: tr("Not in the last scan", "No está en el último escaneo"),
                   message: tr("This agent no longer appears in the inventory.",
                               "Este agente ya no aparece en el inventario."))
        Button(tr("Back to overview", "Volver al resumen")) { route = .tab(.overview) }
            .buttonStyle(GhostButtonStyle())
            .foregroundStyle(Theme.accent)
    }
}
