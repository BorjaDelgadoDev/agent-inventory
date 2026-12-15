import Foundation
import UserNotifications

/// Why the panel has no fresh data. Kept as a case so its text follows the interface language.
enum ScanFailure {
    /// The scanner's own message, in English.
    case scanner(String)
    case missingScript
    case unreadable

    func title(_ tr: Tr) -> String {
        switch self {
        case .scanner: return tr("The scanner stopped with an error", "El escáner se detuvo con un error")
        case .missingScript: return tr("The scanner could not start", "No se pudo iniciar el escáner")
        case .unreadable: return tr("The scan results could not be read", "No se pudo leer el resultado del escaneo")
        }
    }

    func detail(_ tr: Tr) -> String {
        switch self {
        case .scanner(let message): return message
        case .missingScript: return tr("Scanner script not found", "No se encuentra el script del escáner")
        case .unreadable:
            return tr("inventory.json does not have the expected format",
                      "inventory.json no tiene el formato esperado")
        }
    }
}

/// Loads the inventory, runs the scanner and notifies about changes.
@MainActor
final class Store: ObservableObject {
    @Published var inventory: Inventory?
    @Published var failure: ScanFailure?
    @Published var isScanning = false

    /// The last scan failed; `failure` holds the reason.
    var failed: Bool { !isScanning && failure != nil }

    private let dataDir: URL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("AgentInventory", isDirectory: true)
    private var timer: Timer?
    private let seenKey = "lastNotifiedChange"

    /// Where the scanner script lives: bundled in the app, or the AGENT_INVENTORY_SCRIPT override.
    private var scriptURL: URL? {
        if let path = ProcessInfo.processInfo.environment["AGENT_INVENTORY_SCRIPT"] {
            return URL(fileURLWithPath: path)
        }
        return Bundle.main.url(forResource: "inventory", withExtension: "py")
    }

    func start() {
        try? FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
        load()
        refresh(notify: false)
        timer = Timer.scheduledTimer(withTimeInterval: 30 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh(notify: true) }
        }
    }

    func load() {
        let file = dataDir.appendingPathComponent("inventory.json")
        guard let data = try? Data(contentsOf: file) else { return }
        // A file the app cannot decode keeps the last good data on screen and says why.
        if let decoded = try? JSONDecoder().decode(Inventory.self, from: data) {
            inventory = decoded
        } else {
            failure = .unreadable
        }
    }

    func refresh(notify: Bool = true) {
        guard !isScanning else { return }
        guard let script = scriptURL else {
            failure = .missingScript
            return
        }
        isScanning = true
        failure = nil
        let out = dataDir.path
        Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = ["python3", "-I", script.path, "--out", out]
            process.standardOutput = FileHandle.nullDevice
            let errors = Pipe()
            process.standardError = errors
            var message: String?
            do {
                try process.run()
                process.waitUntilExit()
                if process.terminationStatus != 0 {
                    let text = String(data: errors.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)
                    message = String((text ?? "scan failed").suffix(200))
                }
            } catch {
                message = error.localizedDescription
            }
            let result = message
            await MainActor.run {
                self.isScanning = false
                self.failure = result.map { .scanner($0) }
                if result == nil {
                    self.load()
                    if notify { self.notifyIfChanged() }
                }
            }
        }
    }

    private func notifyIfChanged() {
        guard let latest = inventory?.changes.first,
              !(latest.added.isEmpty && latest.removed.isEmpty),
              UserDefaults.standard.string(forKey: seenKey) != latest.when else { return }
        UserDefaults.standard.set(latest.when, forKey: seenKey)
        let content = UNMutableNotificationContent()
        content.title = "Agent Inventory"
        content.body = Tr.current("\(latest.added.count) added, \(latest.removed.count) removed",
                                  "\(latest.added.count) añadidos, \(latest.removed.count) quitados")
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: latest.when, content: content, trigger: nil))
    }
}
