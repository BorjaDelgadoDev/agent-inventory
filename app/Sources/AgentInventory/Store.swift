import AppKit
import UserNotifications

/// Why the panel has no fresh data. Kept as a case so its text follows the interface language.
enum ScanFailure {
    /// The scanner's own message, in English.
    case scanner(String)
    case missingScript
    /// macOS's python3 is a stub until the Xcode command line tools are installed.
    case missingPython
    case timedOut
    case unreadable

    /// What `/usr/bin/python3` prints without the command line tools: "No developer tools were found" on a Mac that
    /// never had them, "xcrun: error" when their path broke, after a macOS update for example.
    static let missingPythonMarkers = ["xcrun: error", "No developer tools were found"]

    static func from(scannerMessage message: String) -> ScanFailure {
        missingPythonMarkers.contains { message.localizedCaseInsensitiveContains($0) } ? .missingPython : .scanner(message)
    }

    func title(_ tr: Tr) -> String {
        switch self {
        case .scanner: return tr("The scanner stopped with an error", "El escáner se detuvo con un error")
        case .missingScript: return tr("The scanner could not start", "No se pudo iniciar el escáner")
        case .missingPython: return tr("Python is missing", "Falta Python")
        case .timedOut: return tr("The scan took too long", "El escaneo ha tardado demasiado")
        case .unreadable: return tr("The scan results could not be read", "No se pudo leer el resultado del escaneo")
        }
    }

    /// One line: of a Python traceback, the last one, which names the error.
    func detail(_ tr: Tr) -> String {
        switch self {
        case .scanner(let message): return message.split(whereSeparator: \.isNewline).last.map(String.init) ?? message
        case .missingScript: return tr("Scanner script not found", "No se encuentra el script del escáner")
        case .missingPython:
            return tr("Install the Xcode command line tools: run xcode-select --install in Terminal",
                      "Instala las herramientas de línea de comandos de Xcode: ejecuta xcode-select --install en Terminal")
        case .timedOut:
            return tr("It was stopped after 5 minutes. A project or a folder it reads may be slowing it down",
                      "Se detuvo a los 5 minutos. Puede que lo frene un proyecto o una carpeta que lee")
        case .unreadable:
            return tr("inventory.json does not have the expected format",
                      "inventory.json no tiene el formato esperado")
        }
    }

    /// Everything known about the error, to paste it somewhere.
    func fullDetail(_ tr: Tr) -> String {
        if case .scanner(let message) = self { return message }
        return detail(tr)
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
        .appendingPathComponent(BuildVariant.dataFolder, isDirectory: true)
    private var timer: Timer?
    static let scanInterval: TimeInterval = 30 * 60
    /// Far above a normal scan. Without it, a scanner that hangs would block every later scan.
    nonisolated static let scanTimeout: TimeInterval = 5 * 60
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
        timer = Timer.scheduledTimer(withTimeInterval: Self.scanInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh(notify: true) }
        }
        // The timer stops while the Mac sleeps: without this the data could stay hours old after waking.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isStale(now: Date()) else { return }
                self.refresh(notify: true)
            }
        }
    }

    /// Older than one scan interval, plus the time a scan may take.
    func isStale(now: Date) -> Bool {
        guard let date = inventory?.generatedDate else { return true }
        return now.timeIntervalSince(date) > Self.scanInterval + Self.scanTimeout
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
            let result = Self.runScanner(script: script.path, out: out)
            await MainActor.run {
                self.isScanning = false
                self.failure = result
                if result == nil {
                    self.load()
                    self.notifyIfChanged(quietly: !notify)
                }
            }
        }
    }

    /// Runs the scanner to its end, or stops it after `timeout`. Returns why it failed, or nil.
    nonisolated static func runScanner(script: String, out: String,
                                       timeout: TimeInterval = scanTimeout) -> ScanFailure? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", "-I", script, "--out", out]
        process.standardOutput = FileHandle.nullDevice
        let errors = Pipe()
        process.standardError = errors
        // The semaphore records that the time limit, and not something else, ended the scanner.
        let timedOut = DispatchSemaphore(value: 0)
        let stop = DispatchWorkItem {
            guard process.isRunning else { return }
            timedOut.signal()
            kill(process.processIdentifier, SIGKILL)
        }
        do {
            try process.run()
        } catch {
            return .from(scannerMessage: error.localizedDescription)
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: stop)
        // Read before waiting: a full pipe would block the scanner forever.
        let output = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        stop.cancel()
        if process.terminationReason == .uncaughtSignal, timedOut.wait(timeout: .now()) == .success {
            return .timedOut
        }
        guard process.terminationStatus != 0 else { return nil }
        let text = String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return .from(scannerMessage: text.isEmpty ? "The scanner ended with code \(process.terminationStatus)"
            : String(text.suffix(4000)))
    }

    /// `quietly` only marks the last change as seen, so a later scan doesn't announce it as new.
    private func notifyIfChanged(quietly: Bool) {
        guard let latest = inventory?.changes.first,
              !(latest.added.isEmpty && latest.removed.isEmpty),
              UserDefaults.standard.string(forKey: seenKey) != latest.when else { return }
        UserDefaults.standard.set(latest.when, forKey: seenKey)
        if quietly { return }
        let content = UNMutableNotificationContent()
        content.title = BuildVariant.name
        content.body = latest.summary(Tr.current)
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: latest.when, content: content, trigger: nil))
    }
}
