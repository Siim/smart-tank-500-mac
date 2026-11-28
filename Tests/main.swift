// Test harness, built with -D SELFTEST so Printer.queue is a throwaway queue
// and never the real "HP_Smart_Tank_500_Color" printer.
//
//   selftest <ppd> <test-page.pdf> <icon.png> <out-dir>     run checks, render states
//   selftest --show <state> <light|dark> <icon.png>          open a real window (screenshots)
//
// States: not-connected, connected, working, done, failed.

import AppKit
import SwiftUI

func stage(_ model: SetupModel, _ state: String) {
    model.hasScanned = true
    if state != "not-connected" && state != "failed" { model.printerURI = Printer.genericURI }
    switch state {
    case "working": model.phase = .working
    case "done":
        model.phase = .done
        model.testPageNote = "Test page sent. If the color squares print in color, you're all set."
    case "failed": model.phase = .failed("lpadmin: Forbidden")
    default: break
    }
}

func makeWindow(_ model: SetupModel, dark: Bool) -> NSWindow {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 300),
                          styleMask: [.titled, .closable, .miniaturizable],
                          backing: .buffered, defer: false)
    window.title = "HP Smart Tank 500 Color Setup"
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.contentView = NSHostingView(rootView: ContentView(model: model))
    return window
}

func showWindow(state: String, dark: Bool, iconPath: String) -> Never {
    SetupModel.autoScan = false
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    app.applicationIconImage = NSImage(contentsOfFile: iconPath)
    let model = SetupModel()
    stage(model, state)
    let window = makeWindow(model, dark: dark)
    window.center()
    window.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps: true)
    app.run()
    exit(0)
}

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print((ok ? "PASS  " : "FAIL  ") + what)
    if !ok { failures += 1 }
}

func runChecks(ppdPath: String, testPagePath: String) {
    print("== Logic")
    check(Printer.queue == "ST500_AppSelfTest", "test build uses the throwaway queue \(Printer.queue)")
    check(!queueExists(), "throwaway queue doesn't exist yet")
    check(macOSCanMakeAppleRaster(), "macOS can render PDF to Apple Raster")
    let found = findPrinterURI()
    print("      printer on USB right now: \(found ?? "none")")
    check(readableError("lpadmin: Printer drivers are deprecated and will stop working in a future version of CUPS.\nlpadmin: Forbidden\n")
          == "lpadmin: Forbidden", "CUPS deprecation notice is filtered from errors")

    let tricky = "it's \"quoted\" \\ $HOME `date` (Color)"
    let echo = runCommand("/usr/bin/osascript", ["-e", shellAppleScript(["/bin/echo", tricky], asAdministrator: false)])
    check(echo.status == 0 && echo.output.trimmingCharacters(in: .newlines) == tricky,
          "password-fallback quoting survives quotes, backslashes, $ and backticks")

    let uri = found ?? Printer.genericURI
    let install = installQueue(uri: uri, ppdPath: ppdPath)
    check(install.status == 0, "lpadmin succeeded \(install.status == 0 ? "" : readableError(install.output))")
    check(queueExists(), "queue exists after setup")
    let options = runCommand("/usr/bin/lpoptions", ["-p", Printer.queue]).output
    check(options.contains("device-uri=\(uri) "), "device URI is \(uri)")
    check(options.contains("printer-is-shared=false"), "queue is not shared on the network")
    check(options.contains("printer-is-accepting-jobs=true"), "queue is enabled and accepting jobs")
    check(options.contains("printer-info='HP Smart Tank 500 (Color)'"), "display name is HP Smart Tank 500 (Color)")
    let installedPPD = try? Data(contentsOf: URL(fileURLWithPath: "/etc/cups/ppd/\(Printer.queue).ppd"))
    check(installedPPD != nil && installedPPD == (try? Data(contentsOf: URL(fileURLWithPath: ppdPath))),
          "installed PPD is identical to the bundled one")
    check(installQueue(uri: uri, ppdPath: ppdPath).status == 0, "setting up a second time also succeeds")

    // Stop the queue before submitting, so the test page can never reach a real printer.
    _ = runCommand("/usr/sbin/cupsdisable", [Printer.queue])
    let job = runCommand("/usr/bin/lp", ["-d", Printer.queue, testPagePath])
    check(job.status == 0 && job.output.contains("request id is \(Printer.queue)-"),
          "test page job accepted: \(job.output.trimmingCharacters(in: .newlines))")

    let removal = runCommand("/usr/sbin/lpadmin", ["-x", Printer.queue])
    check(removal.status == 0 && !queueExists(), "throwaway queue and its job removed")
}

func renderStates(iconPath: String, outDir: String) {
    print("== Window renders")
    _ = NSApplication.shared
    NSApp.applicationIconImage = NSImage(contentsOfFile: iconPath)
    SetupModel.autoScan = false
    for (state, dark) in [("not-connected", false), ("connected", false), ("done", true), ("failed", false)] {
        let model = SetupModel()
        stage(model, state)
        let window = makeWindow(model, dark: dark)
        guard let host = window.contentView else { continue }
        host.layoutSubtreeIfNeeded()
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        let path = "\(outDir)/\(state).png"
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
        print("      wrote \(path)")
    }
}

let arguments = CommandLine.arguments
if arguments.count == 5 && arguments[1] == "--show" {
    showWindow(state: arguments[2], dark: arguments[3] == "dark", iconPath: arguments[4])
}
guard arguments.count == 5 else {
    print("usage: selftest <ppd> <test-page.pdf> <icon.png> <out-dir>")
    print("       selftest --show <state> <light|dark> <icon.png>")
    exit(2)
}
runChecks(ppdPath: arguments[1], testPagePath: arguments[2])
renderStates(iconPath: arguments[3], outDir: arguments[4])
print(failures == 0 ? "\nALL PASSED" : "\n\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
