import SwiftUI
import UniformTypeIdentifiers

struct FontDropView: View {
    let isCompact: Bool
    let onDrop: ([URL]) -> Void
    @State private var isHovering = false

    var body: some View {
        if isCompact {
            compactView
        } else {
            fullSizeView
        }
    }

    private var compactView: some View {
        HStack(spacing: 12) {
            Image(systemName: "plus.rectangle.on.rectangle")
                .font(.system(size: 18))
                .foregroundColor(isHovering ? .accentColor : .secondary)

            Text("Drop more font files here")
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            Spacer()

            Button("Browse...") {
                openPanel()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
                .foregroundColor(isHovering ? .accentColor : .secondary.opacity(0.3))
        )
        .padding(8)
        .onDrop(of: [.fileURL], isTargeted: $isHovering) { providers in
            handleDrop(providers: providers)
            return true
        }
    }

    private var fullSizeView: some View {
        VStack(spacing: 24) {
            Spacer()

            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
                    .foregroundColor(isHovering ? .accentColor : .secondary.opacity(0.4))
                    .frame(maxWidth: 480, maxHeight: 280)

                VStack(spacing: 20) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 56))
                        .foregroundColor(isHovering ? .accentColor : .secondary)

                    Text("Drop Font Files Here")
                        .font(.title2)
                        .fontWeight(.semibold)
                        .foregroundColor(isHovering ? .accentColor : .primary)

                    Text("TTF, OTF, TTC, or OTC files")
                        .font(.subheadline)
                        .foregroundColor(.secondary)

                    Text("or")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Button("Browse Files...") {
                        openPanel()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
                .padding(40)
            }
            .onDrop(of: [.fileURL], isTargeted: $isHovering) { providers in
                handleDrop(providers: providers)
                return true
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(NSColor.controlBackgroundColor))
    }

    private func handleDrop(providers: [NSItemProvider]) {
        for provider in providers {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url = url {
                    DispatchQueue.main.async {
                        onDrop([url])
                    }
                }
            }
        }
    }

    private func openPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [
            UTType(filenameExtension: "ttf"),
            UTType(filenameExtension: "otf"),
            UTType(filenameExtension: "ttc"),
            UTType(filenameExtension: "otc")
        ].compactMap { $0 }
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.begin { response in
            if response == .OK {
                onDrop(panel.urls)
            }
        }
    }
}
