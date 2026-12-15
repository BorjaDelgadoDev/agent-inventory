import AppKit
import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case overview = "Overview", duplicates = "Duplicates", changes = "Changes"
    var id: String { rawValue }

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
}

struct ContentView: View {
    @ObservedObject var store: Store
    @State private var route: Route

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
                PanelFooter(text: "Scans every 30 minutes")
            }
        }
        .padding(EdgeInsets(top: 16, leading: 14, bottom: 10, trailing: 14))
        .frame(width: Theme.panelWidth, height: Theme.panelHeight, alignment: .top)
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder
    private func screen(for inventory: Inventory) -> some View {
        switch route {
        case .tab(let tab):
            PanelHeader(store: store)
            TabBar(selection: tabBinding, duplicates: inventory.duplicates.count)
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
        case .overview: return "Scans every 30 minutes"
        case .duplicates:
            let extra = inventory.duplicates.reduce(0) { $0 + max($1.count - 1, 0) }
            return extra == 0 ? "Every skill name is unique" : "\(extra) extra copies"
        case .changes: return "Keeping the last 30 changes"
        }
    }
}

// MARK: - Header, tabs and footer

struct PanelHeader: View {
    @ObservedObject var store: Store

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color(hex: 0x0F1A15))
                .frame(width: 36, height: 36)
                .background(Theme.accent, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("Agent Inventory").font(.system(size: 15, weight: .semibold))
                ScanStatus(store: store)
            }
            Spacer()
            Button { store.refresh() } label: {
                HStack(spacing: 6) {
                    if store.isScanning {
                        ProgressView().controlSize(.small).scaleEffect(0.6).frame(width: 14, height: 14)
                    } else {
                        Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .semibold))
                    }
                    Text(store.isScanning ? "Scanning" : "Scan")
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

/// "Up to date · scanned 4 min ago", or why it isn't.
struct ScanStatus: View {
    @ObservedObject var store: Store

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            HStack(spacing: 6) {
                if !store.isScanning {
                    Circle().fill(dotColor).frame(width: 6, height: 6)
                }
                Text(text(now: context.date)).lineLimit(1)
            }
            .font(.system(size: 12))
            .foregroundStyle(store.failed ? Theme.warning : Theme.secondary)
        }
    }

    private var dotColor: Color {
        store.failed ? Theme.warning : store.inventory == nil ? Theme.label : Theme.accent
    }

    private func text(now: Date) -> String {
        if store.isScanning { return "Scanning…" }
        let date = store.inventory?.generatedDate
        if store.failed {
            guard let date else { return "Last scan failed" }
            return "Last scan failed · data from \(date.formatted(date: .omitted, time: .shortened))"
        }
        guard let date else { return "Not scanned yet" }
        if now.timeIntervalSince(date) < 60 { return "Up to date · scanned just now" }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.unitsStyle = .short
        return "Up to date · scanned \(formatter.localizedString(for: date, relativeTo: now))"
    }
}

struct TabBar: View {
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
                        Text(tab.rawValue)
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
    let text: String

    var body: some View {
        HStack {
            Text(text)
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .buttonStyle(GhostButtonStyle())
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(Theme.secondary)
        .padding(.horizontal, 4)
    }
}

/// Header of a drill-in screen: back button, title and subtitle.
struct DetailHeader<Leading: View>: View {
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
            .accessibilityLabel("Back")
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
    @ObservedObject var store: Store

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("The scanner stopped with an error", systemImage: "exclamationmark.triangle")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.warning)
            Text(store.status)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color(hex: 0xE8D9BE))
                .lineLimit(2)
            HStack(spacing: 8) {
                Button("Try again") { store.refresh() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x1F1708))
                    .padding(.horizontal, 12).frame(height: 26)
                    .background(Theme.warning, in: RoundedRectangle(cornerRadius: 7))
                Button("Copy details") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(store.status, forType: .string)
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
        .accessibilityLabel("Scanning")
        Spacer()
    }
}

struct NoDataView: View {
    @ObservedObject var store: Store

    var body: some View {
        if store.failed { ErrorBanner(store: store) }
        EmptyState(symbol: "tray", title: "No data yet",
                   message: "Run a scan to list what each coding agent has installed.")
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
    @Binding var route: Route

    var body: some View {
        EmptyState(symbol: "questionmark", title: "Not in the last scan",
                   message: "This agent no longer appears in the inventory.")
        Button("Back to overview") { route = .tab(.overview) }
            .buttonStyle(GhostButtonStyle())
            .foregroundStyle(Theme.accent)
    }
}
