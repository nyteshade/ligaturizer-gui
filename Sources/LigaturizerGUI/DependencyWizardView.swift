import SwiftUI

/// First-launch wizard that guides the user through installing dependencies.
struct DependencyWizardView: View {
    @EnvironmentObject var viewModel: ContentViewModel
    @Binding var isPresented: Bool

    @State private var currentStep = 0

    var body: some View {
        ZStack {
            Color.black.opacity(0.4)
                .ignoresSafeArea()
                .onTapGesture { /* no-op: modal */ }

            VStack(spacing: 0) {
                // Header
                VStack(spacing: 8) {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 40))
                        .foregroundColor(.accentColor)
                    Text("Setup Wizard")
                        .font(.title)
                        .fontWeight(.bold)
                    Text("Let's get your dependencies set up so you can start ligaturizing fonts.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 28)
                .padding(.bottom, 20)

                Divider()

                // Steps
                VStack(alignment: .leading, spacing: 20) {
                    dependencyStep(
                        number: 1,
                        title: "Homebrew",
                        description: "The macOS package manager, needed to install FontForge.",
                        status: viewModel.homebrewStatus,
                        onInstall: { viewModel.installHomebrew() }
                    )

                    dependencyStep(
                        number: 2,
                        title: "FontForge",
                        description: "The font editor used by Ligaturizer to add ligatures.",
                        status: viewModel.fontforgeStatus,
                        onInstall: { viewModel.installFontForge() }
                    )

                    dependencyStep(
                        number: 3,
                        title: "fonttools",
                        description: "Python library needed to decompose variable fonts into static instances.",
                        status: viewModel.fonttoolsStatus,
                        onInstall: { viewModel.installFonttools() }
                    )
                }
                .padding(24)

                Divider()

                // Footer
                HStack {
                    if viewModel.allDependenciesReady {
                        Button("Continue") {
                            isPresented = false
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    } else {
                        Button("Skip for Now") {
                            isPresented = false
                        }
                        .buttonStyle(.plain)
                        .foregroundColor(.secondary)
                    }

                    Spacer()

                    Button("Check Again") {
                        viewModel.checkDependencies()
                    }
                    .buttonStyle(.bordered)
                }
                .padding(20)
            }
            .frame(width: 520)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(NSColor.windowBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color(NSColor.separatorColor), lineWidth: 0.5)
            )
            .shadow(radius: 20)
        }
    }

    @ViewBuilder
    private func dependencyStep(number: Int, title: String, description: String,
                                 status: DependencyStatus, onInstall: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(circleColor(for: status))
                    .frame(width: 30, height: 30)
                Text("\(number)")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.headline)
                    statusBadge(for: status)
                }
                Text(description)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            if case .notInstalled = status {
                Button("Install") {
                    onInstall()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            } else if case .failed = status {
                Button("Retry") {
                    onInstall()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    private func circleColor(for status: DependencyStatus) -> Color {
        switch status {
        case .installed: return .green
        case .installing: return .orange
        case .failed: return .red
        case .checking, .notInstalled: return .secondary
        }
    }

    @ViewBuilder
    private func statusBadge(for status: DependencyStatus) -> some View {
        switch status {
        case .checking:
            HStack(spacing: 4) {
                ProgressView().scaleEffect(0.6)
                Text("Checking...")
            }
            .font(.caption2)
            .foregroundColor(.secondary)
        case .installed(let version):
            Text(version)
                .font(.caption2)
                .foregroundColor(.green)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color.green.opacity(0.12)))
        case .notInstalled:
            Text("Not installed")
                .font(.caption2)
                .foregroundColor(.orange)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color.orange.opacity(0.12)))
        case .installing:
            HStack(spacing: 4) {
                ProgressView().scaleEffect(0.6)
                Text("Installing...")
            }
            .font(.caption2)
            .foregroundColor(.orange)
        case .failed(let msg):
            Text(msg)
                .font(.caption2)
                .foregroundColor(.red)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color.red.opacity(0.12)))
        }
    }
}
