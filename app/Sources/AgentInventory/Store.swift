import Foundation
import UserNotifications

/// Loads the inventory, runs the scanner and notifies about changes.
@MainActor
final class Store: ObservableObject {
    @Published var inventory: Inventory?
    @Published var status = ""
    @Published var isScanning = false

    /// The last scan failed; `status` holds the reason.
    var failed: Bool { !isScanning && !status.isEmpty }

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
            status = "inventory.json could not be read"
        }
    }

    func refresh(notify: Bool = true) {
        guard !isScanning else { return }
        guard let script = scriptURL else {
            status = "Scanner script not found"
            return
        }
        isScanning = true
        status = ""
        let out = dataDir.path
        Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = ["python3", "-I", script.path, "--out", out]
            process.standardOutput = FileHandle.nullDevice
            let errors = Pipe()
            process.standardError = errors
            var failure: String?
            do {
                try process.run()
                process.waitUntilExit()
                if process.terminationStatus != 0 {
                    let text = String(data: errors.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)
                    failure = String((text ?? "scan failed").suffix(200))
                }
            } catch {
                failure = error.localizedDescription
            }
            let result = failure
            await MainActor.run {
                self.isScanning = false
                self.status = result ?? ""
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
        content.body = "\(latest.added.count) added, \(latest.removed.count) removed"
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: latest.when, content: content, trigger: nil))
    }
}
