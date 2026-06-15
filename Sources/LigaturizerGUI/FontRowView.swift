import SwiftUI

struct FontRowView: View {
    @Binding var item: FontItem
    let onRemove: () -> Void
    let onReveal: (URL) -> Void

    var body: some View {
        HStack(spacing: 12) {
            // Status icon
            statusIcon
                .frame(width: 36, height: 36)

            // Font info
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.familyName)
                        .font(.headline)
                        .lineLimit(1)
                    if item.isMonospaced {
                        Text("MONO")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.blue))
                    }
                    if item.isVariable {
                        Text("VAR")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.purple))
                        Text("\(item.namedInstanceCount) weights")
                            .font(.system(size: 9))
                            .foregroundColor(.purple)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().stroke(Color.purple.opacity(0.4)))
                        if item.axisTags.contains("wdth") {
                            Text("+width axis")
                                .font(.system(size: 9))
                                .foregroundColor(.orange)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().stroke(Color.orange.opacity(0.4)))
                        }
                        if item.axisTags.contains("opsz") {
                            Text("+optical size")
                                .font(.system(size: 9))
                                .foregroundColor(.teal)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().stroke(Color.teal.opacity(0.4)))
                        }
                    }
                }

                Text(item.postScriptName)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    Label(item.styleName, systemImage: "textformat")
                    Label(item.weight, systemImage: "scalemass")
                    Label(item.fileType, systemImage: "doc")
                    if !item.version.isEmpty {
                        Label(item.version, systemImage: "info.circle")
                    }
                }
                .font(.system(size: 10))
                .foregroundColor(.secondary)
            }

            Spacer()

            // State-specific actions
            switch item.state {
            case .pending:
                EmptyView()
            case .processing(let progress):
                VStack(spacing: 2) {
                    ProgressView()
                        .scaleEffect(0.7)
                    Text(progress)
                        .font(.system(size: 8))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .frame(width: 80)
            case .completed(let urls):
                HStack(spacing: 4) {
                    if urls.count == 1, let url = urls.first {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Button(action: { onReveal(url) }) {
                            Image(systemName: "folder")
                        }
                        .buttonStyle(.borderless)
                        .help("Show in Finder")
                    } else {
                        Menu {
                            ForEach(urls.indices, id: \.self) { i in
                                Button(urls[i].lastPathComponent) {
                                    onReveal(urls[i])
                                }
                            }
                        } label: {
                            HStack(spacing: 2) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.green)
                                Text("\(urls.count)")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.secondary)
                            }
                        }
                        .menuStyle(.borderlessButton)
                        .help("\(urls.count) output files")
                    }
                }
            case .failed(let message):
                HStack(spacing: 4) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.red)
                        .help(message)
                    Button(action: { withAnimation { onRemove() } }) {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(.borderless)
                    .help("Remove and try again")
                }
            }

            // Remove button (shown for pending or failed)
            if item.state.isPendingOrFailed {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .opacity(0.5)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(NSColor.controlBackgroundColor))
        )
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch item.state {
        case .pending:
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.accentColor.opacity(0.15))
                Text(item.fileType.lowercased())
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.accentColor)
            }
        case .processing:
            ProgressView()
                .scaleEffect(0.8)
        case .completed:
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.green.opacity(0.15))
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.green)
            }
        case .failed:
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.red.opacity(0.15))
                Image(systemName: "exclamationmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.red)
            }
        }
    }
}
