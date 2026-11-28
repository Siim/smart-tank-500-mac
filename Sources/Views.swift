import AppKit
import SwiftUI

struct ContentView: View {
    @ObservedObject var model: SetupModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 60, height: 60)
                VStack(alignment: .leading, spacing: 3) {
                    Text("HP Smart Tank 500").font(.title2).bold()
                    Text("Color printing over USB. No HP software needed.")
                        .foregroundColor(.secondary)
                }
            }
            statusRow
            message
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Spacer()
                buttons
            }
        }
        .padding(24)
        .frame(width: 480, height: 300)
        .onAppear { model.start() }
    }

    private var statusRow: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(!model.hasScanned ? Color.gray : (model.connected ? Color.green : Color.orange))
                .frame(width: 9, height: 9)
            Text(!model.hasScanned ? "Looking for the printer…"
                 : (model.connected ? "Printer connected by USB" : "Printer not connected"))
                .font(.callout)
        }
    }

    @ViewBuilder private var message: some View {
        if !model.macOSSupported {
            Text("This Mac's version of macOS can't print to this printer this way, so setup can't continue.")
        } else {
            switch model.phase {
            case .ready:
                VStack(alignment: .leading, spacing: 8) {
                    if model.connected {
                        Text("Click Set Up Printer to add “\(Printer.displayName)” to this Mac.")
                    } else {
                        Text("Connect the printer with its USB cable and switch it on. You can also set it up now. It will work as soon as you plug it in.")
                    }
                    if model.alreadyInstalled {
                        Text("It's already set up on this Mac. Setting it up again is safe.")
                            .foregroundColor(.secondary)
                    }
                }
            case .working:
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Setting up the printer…")
                }
            case .done:
                VStack(alignment: .leading, spacing: 8) {
                    Text("Done. Choose “\(Printer.displayName)” when you print. Color, Quality and Paper Type are in the print dialog.")
                    if let note = model.testPageNote {
                        Text(note).foregroundColor(.secondary)
                    } else if !model.connected {
                        Text("Plug the printer in to print the test page.")
                            .foregroundColor(.secondary)
                    }
                }
            case .failed(let error):
                VStack(alignment: .leading, spacing: 8) {
                    Text("Setup didn't finish:")
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(4)
                }
            }
        }
    }

    @ViewBuilder private var buttons: some View {
        if !model.macOSSupported {
            Button("Quit") { NSApp.terminate(nil) }
                .keyboardShortcut(.defaultAction)
        } else {
            switch model.phase {
            case .ready, .working:
                Button("Quit") { NSApp.terminate(nil) }
                Button("Set Up Printer") { model.setUp() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.phase == .working || !model.hasScanned)
            case .done:
                Button("Print Test Page") { model.printTestPage() }
                    .disabled(!model.connected)
                Button("Done") { NSApp.terminate(nil) }
                    .keyboardShortcut(.defaultAction)
            case .failed:
                Button("Quit") { NSApp.terminate(nil) }
                Button("Try Again") { model.setUp() }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

