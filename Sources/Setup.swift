// HP Smart Tank 500 Color Setup
//
// Adds a color printer for the HP Smart Tank 500 series (USB) on macOS without
// HP's software. The bundled PPD makes macOS render each page to Apple Raster
// (URF), the AirPrint format the printer supports, and send it over USB as is.

import AppKit
import SwiftUI

enum Printer {
    #if SELFTEST
    static let queue = "ST500_AppSelfTest"  // Test builds never touch the real printer.
    #else
    static let queue = "HP_Smart_Tank_500_Color"
    #endif
    static let displayName = "HP Smart Tank 500 (Color)"
    /// Used when the printer isn't plugged in yet; matches any Smart Tank 500 on USB.
    static let genericURI = "usb://HP/Smart%20Tank%20500%20series"
    static let uriPrefix = "usb://HP/Smart%20Tank%20500"
}

struct CommandResult {
    var status: Int32
    var output: String
}

func runCommand(_ path: String, _ arguments: [String]) -> CommandResult {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    do {
        try process.run()
    } catch {
        return CommandResult(status: -1, output: error.localizedDescription)
    }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return CommandResult(status: process.terminationStatus,
                         output: String(decoding: data, as: UTF8.self))
}

func findPrinterURI() -> String? {
    let result = runCommand("/usr/sbin/lpinfo", ["--include-schemes", "usb", "-v"])
    for line in result.output.split(separator: "\n") {
        let fields = line.split(separator: " ")
        if fields.count >= 2, fields[1].hasPrefix(Printer.uriPrefix) {
            return String(fields[1])
        }
    }
    return nil
}

func queueExists() -> Bool {
    runCommand("/usr/bin/lpstat", ["-p", Printer.queue]).status == 0
}

/// True if macOS can turn PDF pages into Apple Raster, which this setup relies on.
func macOSCanMakeAppleRaster() -> Bool {
    guard FileManager.default.isExecutableFile(atPath: "/usr/libexec/cups/filter/cgpdftoraster")
    else { return false }
    let dir = "/usr/share/cups/mime"
    let files = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
    for file in files where file.hasSuffix(".convs") {
        guard let text = try? String(contentsOfFile: dir + "/" + file, encoding: .utf8) else { continue }
        for line in text.split(separator: "\n")
        where line.hasPrefix("application/pdf") && line.contains("image/urf") && line.contains("cgpdftoraster") {
            return true
        }
    }
    return false
}

func shellQuote(_ text: String) -> String {
    "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

func appleScriptString(_ text: String) -> String {
    "\"" + text.replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"") + "\""
}

/// AppleScript that runs a command line, optionally as administrator.
func shellAppleScript(_ commandLine: [String], asAdministrator: Bool) -> String {
    let command = commandLine.map(shellQuote).joined(separator: " ")
    return "do shell script \(appleScriptString(command))"
        + (asAdministrator ? " with administrator privileges" : "")
}

/// Adds or updates the print queue. Administrators can do this directly; anyone
/// else gets the standard macOS password dialog.
func installQueue(uri: String, ppdPath: String) -> CommandResult {
    let arguments = ["-p", Printer.queue, "-E", "-v", uri, "-P", ppdPath,
                     "-D", Printer.displayName, "-o", "printer-is-shared=false"]
    let direct = runCommand("/usr/sbin/lpadmin", arguments)
    if direct.status == 0 { return direct }
    let script = shellAppleScript(["/usr/sbin/lpadmin"] + arguments, asAdministrator: true)
    return runCommand("/usr/bin/osascript", ["-e", script])
}

/// Drops CUPS's expected "drivers are deprecated" notice from error output.
func readableError(_ output: String) -> String {
    let lines = output.split(separator: "\n")
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty && !$0.contains("deprecated") }
    return lines.isEmpty ? "Unknown error." : lines.joined(separator: "\n")
}

final class SetupModel: ObservableObject {
    enum Phase: Equatable {
        case ready, working, done, failed(String)
    }

    @Published var printerURI: String?
    @Published var hasScanned = false
    @Published var alreadyInstalled = false
    @Published var phase: Phase = .ready
    @Published var testPageNote: String?
    let macOSSupported = macOSCanMakeAppleRaster()

    private var timer: Timer?
    private var scanning = false

    var connected: Bool { printerURI != nil }

    #if SELFTEST
    /// Screenshot mode turns this off so a staged state isn't overwritten by a USB scan.
    static var autoScan = true
    #endif

    func start() {
        #if SELFTEST
        guard SetupModel.autoScan else { return }
        #endif
        guard timer == nil else { return }
        scan()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.scan()
        }
    }

    private func scan() {
        guard !scanning else { return }
        scanning = true
        DispatchQueue.global(qos: .userInitiated).async {
            let uri = findPrinterURI()
            let installed = queueExists()
            DispatchQueue.main.async {
                self.printerURI = uri
                self.alreadyInstalled = installed
                self.hasScanned = true
                self.scanning = false
            }
        }
    }

    func setUp() {
        guard let ppdPath = Bundle.main.path(forResource: "HP_Smart_Tank_500_Color", ofType: "ppd") else {
            phase = .failed("The printer file is missing from this app. Download it again.")
            return
        }
        let uri = printerURI ?? Printer.genericURI
        phase = .working
        testPageNote = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let result = installQueue(uri: uri, ppdPath: ppdPath)
            let installed = result.status == 0 && queueExists()
            DispatchQueue.main.async {
                if installed {
                    self.alreadyInstalled = true
                    self.phase = .done
                } else if result.output.contains("-128") {
                    self.phase = .ready  // Cancelled at the password dialog.
                } else {
                    self.phase = .failed(readableError(result.output))
                }
            }
        }
    }

    func printTestPage() {
        guard let page = Bundle.main.path(forResource: "Color test page", ofType: "pdf") else {
            testPageNote = "The test page is missing from this app. Print any document instead."
            return
        }
        let result = runCommand("/usr/bin/lp", ["-d", Printer.queue, page])
        testPageNote = result.status == 0
            ? "Test page sent. If the color squares print in color, you're all set."
            : "Couldn't send the test page: \(readableError(result.output))"
    }
}

