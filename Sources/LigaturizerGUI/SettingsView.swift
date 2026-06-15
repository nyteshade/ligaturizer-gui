import SwiftUI

/// Settings / Preferences window accessible via Cmd+, and the gear button.
struct SettingsView: View {
    @EnvironmentObject var viewModel: ContentViewModel

    var body: some View {
        TabView {
            DependenciesTab()
                .environmentObject(viewModel)
                .tabItem {
                    Label("Dependencies", systemImage: "shippingbox")
                }

            GeneralTab()
                .tabItem {
                    Label("General", systemImage: "gearshape")
                }

            AboutTab()
                .tabItem {
                    Label("About", systemImage: "info.circle")
                }
        }
        .frame(minWidth: 460, minHeight: 400)
    }
}

// MARK: - Dependencies Tab

struct DependenciesTab: View {
    @EnvironmentObject var viewModel: ContentViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Dependencies")
                    .font(.title2)
                    .fontWeight(.semibold)

                Text("Ligaturizer uses FontForge (installed via Homebrew) to add ligatures to your fonts. Both must be installed for the app to work.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Divider()

                // Homebrew
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "mug.fill")
                            .foregroundColor(.orange)
                        Text("Homebrew")
                            .font(.headline)
                        Spacer()
                        statusView(for: viewModel.homebrewStatus) {
                            viewModel.installHomebrew()
                        }
                    }
                    Text("Package manager for macOS. Required to install FontForge.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding()
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(NSColor.controlBackgroundColor)))

                // FontForge
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "f.square")
                            .foregroundColor(.blue)
                        Text("FontForge")
                            .font(.headline)
                        Spacer()
                        statusView(for: viewModel.fontforgeStatus) {
                            viewModel.installFontForge()
                        }
                    }
                    Text("Open-source font editor. Ligaturize.py uses FontForge's Python bindings to copy ligatures from Fira Code into your chosen fonts.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding()
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(NSColor.controlBackgroundColor)))

                // fonttools
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "hammer")
                            .foregroundColor(.green)
                        Text("fonttools")
                            .font(.headline)
                        Spacer()
                        statusView(for: viewModel.fonttoolsStatus) {
                            viewModel.installFonttools()
                        }
                    }
                    Text("Python library for font manipulation. Used to decompose variable fonts into individual static instances before ligaturizing.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding()
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(NSColor.controlBackgroundColor)))

                Spacer()

                HStack {
                    Button("Re-check Dependencies") {
                        viewModel.checkDependencies()
                    }

                    Spacer()

                    if !viewModel.allDependenciesReady {
                        Button("Open Setup Wizard") {
                            viewModel.showDependencyWizard = true
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
            .padding(24)
        }
    }

    @ViewBuilder
    private func statusView(for status: DependencyStatus, installAction: @escaping () -> Void) -> some View {
        switch status {
        case .checking:
            HStack(spacing: 4) { ProgressView().scaleEffect(0.7); Text("Checking...") }
                .font(.caption)
                .foregroundColor(.secondary)
        case .installed(let version):
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                Text(version)
            }
            .font(.caption)
        case .notInstalled:
            Button("Install", action: installAction)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        case .installing:
            HStack(spacing: 4) { ProgressView().scaleEffect(0.7); Text("Installing...") }
                .font(.caption)
                .foregroundColor(.orange)
        case .failed(let msg):
            HStack(spacing: 4) {
                Text(msg).foregroundColor(.red).lineLimit(1)
                Button("Retry", action: installAction).buttonStyle(.borderless).controlSize(.small)
            }
            .font(.caption)
        }
    }
}

// MARK: - General Tab

struct GeneralTab: View {
    @AppStorage("copyCharacterGlyphs") private var copyCharacterGlyphs = false
    @AppStorage("scaleThreshold") private var scaleThreshold = 0.1

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("General")
                    .font(.title2)
                    .fontWeight(.semibold)

                Text("These settings affect how Ligaturizer processes your fonts.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                Divider()

                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Copy individual character glyphs", isOn: $copyCharacterGlyphs)
                        .font(.headline)
                    Text("When enabled, punctuation characters like &, ~, <, > etc. will be copied from Fira Code. This makes the ligatures match more closely but may look out of place with the rest of the font.")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    HStack {
                        Text("Scale threshold:")
                            .font(.headline)
                        Text("\(scaleThreshold, specifier: "%.0f%%")")
                            .monospacedDigit()
                            .foregroundColor(.accentColor)
                    }
                    Slider(value: $scaleThreshold, in: 0...2, step: 0.05)
                    Text("Controls width difference threshold for scaling copied character glyphs. 0 = always scale, 2 = never scale.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding()
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(NSColor.controlBackgroundColor)))

                Spacer()
            }
            .padding(24)
        }
    }
}

// MARK: - About Tab

struct AboutTab: View {
    var body: some View {
        VStack(spacing: 16) {
            Spacer()

            Image(systemName: "wand.and.stars")
                .font(.system(size: 56))
                .foregroundColor(.accentColor)

            Text("Ligaturizer GUI")
                .font(.title)
                .fontWeight(.bold)

            Text("Version 1.0.0")
                .foregroundColor(.secondary)

            Text("A macOS GUI for adding Fira Code ligatures to any font.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            Divider()
                .frame(width: 200)

            VStack(spacing: 8) {
                Link("Ligaturizer on GitHub", destination: URL(string: "https://github.com/ToxicFrog/Ligaturizer")!)
                Link("Fira Code on GitHub", destination: URL(string: "https://github.com/tonsky/FiraCode")!)
                Text("Ligaturize.py originally by Ilya Skriblovsky")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .font(.callout)

            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}
