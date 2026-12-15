import SwiftUI

/// Skills with the same name in more than one place.
struct DuplicatesView: View {
    let inventory: Inventory

    var body: some View {
        if inventory.duplicates.isEmpty {
            EmptyState(symbol: "checkmark", title: "No duplicated skills",
                       message: "Every skill name is unique across your agents, so nothing loads twice.")
        } else {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(sorted, id: \.name) { DuplicateCard(group: $0) }
                }
            }
            .scrollIndicators(.never)
        }
    }

    /// The ones that differ first: those are the ones to look at.
    private var sorted: [Inventory.Duplicate] {
        inventory.duplicates.sorted {
            $0.identical != $1.identical ? !$0.identical : $0.name < $1.name
        }
    }
}

struct DuplicateCard: View {
    let group: Inventory.Duplicate

    var body: some View {
        Card(padding: EdgeInsets(top: 14, leading: 16, bottom: 12, trailing: 10)) {
            HStack {
                Text(group.name).font(.system(size: 14, weight: .semibold))
                Spacer()
                Tag(text: group.identical ? "Identical" : "Different", kind: group.identical ? .accent : .warning)
            }
            .padding(.trailing, 6)
            Text(group.identical
                 ? "\(group.count) copies · safe to keep one."
                 : "Same name in \(group.count) places, the files don't match.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 4)
                .padding(.bottom, 8)
            ForEach(Array(group.places.enumerated()), id: \.offset) { _, place in
                HStack(spacing: 8) {
                    HostTile(name: hostName(place.where), size: 22)
                    Text(place.where).font(.system(size: 12)).lineLimit(1)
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
                    .help("Reveal in Finder")
                    .accessibilityLabel("Reveal \(place.where) in Finder")
                }
            }
        }
    }

    /// The tile for a place: "project: X" belongs to Claude Code, the rest name their host.
    private func hostName(_ place: String) -> String {
        if place.hasPrefix("project:") { return "Claude Code" }
        if place.hasPrefix("Cursor") { return "Cursor" }
        return place.components(separatedBy: " · ").first ?? place
    }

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
    let inventory: Inventory

    var body: some View {
        if inventory.changes.isEmpty {
            EmptyState(symbol: "clock", title: "No changes yet",
                       message: "Each scan is compared with the previous one. Differences show up here.")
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
                    Text(note).font(.system(size: 12)).foregroundStyle(Theme.secondary)
                }
                ForEach(change.added, id: \.self) { line("+ \($0)", Theme.accent) }
                ForEach(change.removed, id: \.self) { line("− \($0)", Theme.warning) }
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

    private var title: String { changeTitle(change.when) }
}

/// "Today, 09:42", "Yesterday, 18:10" or "12 Dec, 11:05".
func changeTitle(_ when: String) -> String {
    guard let date = Inventory.parse(when) else { return when }
    let time = date.formatted(date: .omitted, time: .shortened)
    let calendar = Calendar.current
    if calendar.isDateInToday(date) { return "Today, \(time)" }
    if calendar.isDateInYesterday(date) { return "Yesterday, \(time)" }
    return "\(date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "en_US")))), \(time)"
}
