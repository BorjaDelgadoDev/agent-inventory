import SwiftUI

/// The interface language picked in the panel's settings menu.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, english, spanish
    var id: Self { self }

    static let storageKey = "language"

    static var stored: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .system
    }

    var isSpanish: Bool {
        switch self {
        case .english: return false
        case .spanish: return true
        case .system: return Locale.preferredLanguages.first?.hasPrefix("es") ?? false
        }
    }
}

/// Picks the English or Spanish text. Strings live next to their use, as pairs, because the app is
/// small and only has these two languages; SwiftPM resources would also need copying into the bundle.
struct Tr {
    let spanish: Bool

    static var current: Tr { Tr(spanish: AppLanguage.stored.isSpanish) }

    func callAsFunction(_ en: String, _ es: String) -> String { spanish ? es : en }

    /// For dates and relative times written in the interface language.
    var locale: Locale { Locale(identifier: spanish ? "es_ES" : "en_US") }

    func time(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale))
    }

    /// The scanner writes a few fixed values, some in Spanish ("usuario" and "hereda" are part of the ids
    /// compared between scans, so they stay as they are in the JSON). This translates them for display.
    func value(_ raw: String) -> String {
        switch raw {
        case "usuario": return self("user", "usuario")
        case "hereda": return self("inherit", "hereda")
        case "Own or other": return self("Own or other", "Propia u otra")
        case "yes": return self("yes", "sí")
        case "no": return "no"
        case "not set": return self("not set", "sin definir")
        case "First run: baseline saved.": return self(raw, "Primer escaneo: estado inicial guardado.")
        case "desktop app": return self(raw, "app de escritorio")
        case "Shared folder ~/.agents": return self(raw, "Carpeta compartida ~/.agents")
        case "Shared folder .agents": return self(raw, "Carpeta compartida .agents")
        case "projects": return self(raw, "proyectos")
        default:
            if spanish, raw.hasPrefix("project: ") { return "proyecto: " + raw.dropFirst(9) }
            return raw
        }
    }

    /// A change id such as "Agent · usuario · name", with its fixed values translated.
    func changeId(_ id: String) -> String {
        id.components(separatedBy: " · ").map(value).joined(separator: " · ")
    }
}

private struct TrKey: EnvironmentKey {
    static let defaultValue = Tr(spanish: false)
}

extension EnvironmentValues {
    var tr: Tr {
        get { self[TrKey.self] }
        set { self[TrKey.self] = newValue }
    }
}

/// The gear next to Scan: interface language. Descriptions and names stay as they were written.
struct SettingsMenu: View {
    @Environment(\.tr) private var tr
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .system

    var body: some View {
        Menu {
            Picker(tr("Language", "Idioma"), selection: $language) {
                Text(tr("System", "Sistema")).tag(AppLanguage.system)
                Text("English").tag(AppLanguage.english)
                Text("Español").tag(AppLanguage.spanish)
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: "gearshape").font(.system(size: 12, weight: .semibold))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .foregroundStyle(Theme.secondary)
        .frame(width: 30, height: 30)
        .background(Circle().fill(Theme.card).overlay(Circle().strokeBorder(Theme.line)))
        .help(tr("Settings", "Ajustes"))
        .accessibilityLabel(tr("Settings", "Ajustes"))
    }
}
