import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var viewModel: ContentViewModel
    @State private var selection = Set<UUID>()

    var body: some View {
        VStack(spacing: 0) {
            // Toolbar area
            HStack {
                Button(action: { viewModel.processAllFonts() }) {
                    Label("Process All", systemImage: "wand.and.stars")
                }
                .disabled(viewModel.isProcessing || viewModel.fontItems.isEmpty || !viewModel.allDependenciesReady)
                .keyboardShortcut(.return, modifiers: [.command])

                Button(action: { viewModel.removeAllFonts() }) {
                    Label("Clear All", systemImage: "trash")
                }
                .disabled(viewModel.fontItems.isEmpty || viewModel.isProcessing)

                if viewModel.canBundleAsVariable {
                    Toggle(isOn: $viewModel.bundleAsVariable) {
                        Label("Bundle as Variable", systemImage: "square.stack.3d.up")
                    }
                    .toggleStyle(.checkbox)
                    .font(.caption)
                    .disabled(viewModel.isProcessing)
                    .help("Merge multiple fonts of the same family into a single variable font")
                }

                Spacer()

                if viewModel.isProcessing {
                    ProgressView(value: Double(viewModel.processedCount), total: Double(viewModel.totalCount))
                        .frame(width: 200)
                    Text("\(viewModel.processedCount) / \(viewModel.totalCount)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Button(action: { viewModel.showSettings.toggle() }) {
                    Label("Settings", systemImage: "gearshape")
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(Color(NSColor.controlBackgroundColor).opacity(0.5))

            Divider()

            // Warning banner (above content, not overlapping)
            if let warning = viewModel.mergeWarning {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.yellow)
                    Text(warning)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                    Spacer()
                    Button("Dismiss") { viewModel.mergeWarning = nil }
                        .buttonStyle(.borderless)
                        .font(.caption)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.yellow.opacity(0.08))

                Divider()
            }

            if viewModel.fontItems.isEmpty {
                FontDropView(isCompact: false) { urls in
                    viewModel.addFonts(from: urls)
                }
            } else {
                List(selection: $selection) {
                    ForEach($viewModel.fontItems) { $item in
                        FontRowView(item: $item, onRemove: {
                            viewModel.removeFont(item)
                        }, onReveal: { url in
                            NSWorkspace.shared.activateFileViewerSelecting([url])
                        })
                    }
                }
                .listStyle(.inset)
                .onChange(of: selection) { _, newValue in
                    viewModel.selectedIDs = newValue
                }

                Divider()

                FontDropView(isCompact: true) { urls in
                    viewModel.addFonts(from: urls)
                }
            }
        }
        .overlay {
            if viewModel.showDependencyWizard {
                DependencyWizardView(isPresented: $viewModel.showDependencyWizard)
            }
        }
        .sheet(isPresented: $viewModel.showSettings) {
            SettingsView()
                .environmentObject(viewModel)
        }
        .onAppear {
            NSApp.windows.first?.title = "Ligaturizer"
        }
    }
}
