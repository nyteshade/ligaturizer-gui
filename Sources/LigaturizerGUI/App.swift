import SwiftUI
import AppKit
import UniformTypeIdentifiers

@main
struct LigaturizerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var viewModel = ContentViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
                .frame(minWidth: 680, minHeight: 480)
                .onAppear {
                    viewModel.checkDependencies()
                }
        }
        .windowStyle(.titleBar)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .newItem) {
                Button("Open Font File...") {
                    openFontFile()
                }
                .keyboardShortcut("o", modifiers: .command)
            }
            CommandGroup(before: .sidebar) {
                Button("Remove Selected") {
                    viewModel.removeSelectedFonts()
                }
                .keyboardShortcut(.delete, modifiers: [])
            }
            CommandGroup(after: .toolbar) {
                Divider()
                Button("Process All Fonts") {
                    viewModel.processAllFonts()
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])
                .disabled(viewModel.isProcessing || viewModel.fontItems.isEmpty)
            }
            CommandGroup(replacing: .help) {
                Button("Ligaturizer Help") {
                    NSWorkspace.shared.open(URL(string: "https://github.com/ToxicFrog/Ligaturizer")!)
                }
            }
        }

        Settings {
            SettingsView()
                .environmentObject(viewModel)
        }
        .defaultSize(width: 520, height: 440)
    }

    private func openFontFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "ttf"),
                                       UTType(filenameExtension: "otf"),
                                       UTType(filenameExtension: "ttc"),
                                       UTType(filenameExtension: "otc")].compactMap { $0 }
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.begin { response in
            if response == .OK {
                viewModel.addFonts(from: panel.urls)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
