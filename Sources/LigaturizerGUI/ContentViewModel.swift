import SwiftUI
import UniformTypeIdentifiers
import CoreText

/// Represents a dropped font file with its metadata.
struct FontItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    let fileName: String
    let familyName: String
    let postScriptName: String
    let styleName: String
    let weight: String
    let isMonospaced: Bool
    let fileType: String
    let version: String
    let isVariable: Bool
    let namedInstanceCount: Int
    let namedInstanceLabels: [String]
    let axisTags: [String]

    /// Processing state.
    enum State: Equatable {
        case pending
        case processing(progress: String)
        case completed(outputURLs: [URL])
        case failed(message: String)

        var isPendingOrFailed: Bool {
            switch self {
            case .pending, .failed: return true
            default: return false
            }
        }

        var isTerminal: Bool {
            switch self {
            case .completed, .failed: return true
            default: return false
            }
        }
    }
    var state: State = .pending

    static func == (lhs: FontItem, rhs: FontItem) -> Bool { lhs.id == rhs.id }
}

/// Represents a dependency check result.
enum DependencyStatus: Equatable {
    case checking
    case installed(version: String)
    case notInstalled
    case installing
    case failed(message: String)
}

@MainActor
final class ContentViewModel: ObservableObject {
    @Published var fontItems: [FontItem] = []
    @Published var isProcessing = false
    @Published var processedCount = 0
    @Published var totalCount = 0
    @Published var fontforgeStatus: DependencyStatus = .checking
    @Published var homebrewStatus: DependencyStatus = .checking
    @Published var fonttoolsStatus: DependencyStatus = .checking
    @Published var bundleAsVariable = false
    @Published var mergeWarning: String?
    @Published var showDependencyWizard = false
    @Published var showSettings = false

    /// Whether all dependencies are installed.
    var allDependenciesReady: Bool {
        if case .installed = fontforgeStatus,
           case .installed = homebrewStatus,
           case .installed = fonttoolsStatus {
            return true
        }
        return false
    }

    /// Groups of static fonts that share the same family name (candidates for variable bundling).
    var familyGroups: [[FontItem]] {
        let staticFonts = fontItems.filter { !$0.isVariable }
        var groups: [String: [FontItem]] = [:]
        for item in staticFonts {
            groups[item.familyName, default: []].append(item)
        }
        return groups.values.filter { $0.count >= 2 }
    }

    /// Whether variable bundling is available (multiple static fonts from same family).
    var canBundleAsVariable: Bool {
        !familyGroups.isEmpty
    }

    func checkDependencies() {
        fontforgeStatus = .checking
        homebrewStatus = .checking
        fonttoolsStatus = .checking

        Task.detached {
            let hb = await self.checkHomebrew()
            let ff = await self.checkFontForge()
            let ft = await self.checkFonttools()
            await MainActor.run {
                self.homebrewStatus = hb
                self.fontforgeStatus = ff
                self.fonttoolsStatus = ft
                let wasShown = UserDefaults.standard.bool(forKey: "DependencyWizardShown")
                if !wasShown && !(self.allDependenciesReady) {
                    self.showDependencyWizard = true
                    UserDefaults.standard.set(true, forKey: "DependencyWizardShown")
                }
            }
        }
    }

    nonisolated private func resolveCommand(_ name: String) -> String? {
        // Check common paths directly (works even without shell login env)
        let prefixes = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
        for prefix in prefixes {
            let path = prefix + "/" + name
            if FileManager.default.fileExists(atPath: path) {
                return path
            }
        }
        // Fallback to shell lookup
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-l", "-c", "which \(name) 2>/dev/null"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let found = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !found.isEmpty && FileManager.default.fileExists(atPath: found) {
                return found
            }
        } catch {}
        return nil
    }

    nonisolated private func checkHomebrew() async -> DependencyStatus {
        if let brewPath = resolveCommand("brew") {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: brewPath)
            process.arguments = ["--version"]
            let pipe = Pipe()
            process.standardOutput = pipe
            do {
                try process.run()
                process.waitUntilExit()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let ver = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n").first ?? "unknown"
                return .installed(version: ver)
            } catch {}
        }
        return .notInstalled
    }

    nonisolated private func checkFontForge() async -> DependencyStatus {
        if let ffPath = resolveCommand("fontforge") {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: ffPath)
            process.arguments = ["--version"]
            let outPipe = Pipe()
            let errPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe
            do {
                try process.run()
                process.waitUntilExit()
                // fontforge --version prints a copyright block to stderr and version info
                // to both stdout and stderr. Collect both and look for the version line.
                let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                let outStr = String(data: outData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let errStr = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let combined = outStr + "\n" + errStr
                // Extract version from lines like "Version: 20251009" or "fontforge 20251009"
                for line in combined.components(separatedBy: "\n") {
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    if trimmed.hasPrefix("Version:") {
                        let ver = trimmed.replacingOccurrences(of: "Version:", with: "").trimmingCharacters(in: .whitespaces)
                        if !ver.isEmpty { return .installed(version: "FontForge \(ver)") }
                    }
                    if let match = trimmed.range(of: #"^fontforge\s+(\S+)$"#, options: .regularExpression) {
                        let ver = String(trimmed[match]).replacingOccurrences(of: "fontforge ", with: "")
                        return .installed(version: "FontForge \(ver)")
                    }
                }
                return .installed(version: "installed")
            } catch {}
        }
        return .notInstalled
    }

    /// Resolve a python3 that has fonttools available.
    nonisolated private func resolveFonttoolsPython() -> String? {
        // Try brew-installed fonttools venv first
        let brewPrefixes = ["/opt/homebrew", "/usr/local"]
        for prefix in brewPrefixes {
            let venvPython = "\(prefix)/opt/fonttools/libexec/bin/python3"
            if FileManager.default.fileExists(atPath: venvPython) {
                return venvPython
            }
        }
        // Try system python with fonttools on path
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        process.arguments = ["-c", "import fontTools"]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus == 0 {
                return "/usr/bin/python3"
            }
        } catch {}
        return nil
    }

    nonisolated private func checkFonttools() async -> DependencyStatus {
        if let pyPath = resolveFonttoolsPython() {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: pyPath)
            process.arguments = ["-c", "import fontTools; print(fontTools.version)"]
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = Pipe()
            do {
                try process.run()
                process.waitUntilExit()
                if process.terminationStatus == 0 {
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    let ver = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    return .installed(version: "fonttools \(ver.isEmpty ? "installed" : ver)")
                }
            } catch {}
        }
        return .notInstalled
    }

    func installHomebrew() {
        homebrewStatus = .installing
        Task.detached {
            let result = await self.runShell(
                "/bin/bash",
                arguments: ["-c", "NONINTERACTIVE=1 /bin/bash -c \"$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\""]
            )
            await MainActor.run {
                if result {
                    let _ = Task { await self.checkHomebrew() }
                } else {
                    self.homebrewStatus = .failed(message: "Installation failed. Check console for details.")
                }
            }
        }
    }

    func installFontForge() {
        fontforgeStatus = .installing
        Task.detached {
            let result = await self.runShell(
                "/bin/zsh",
                arguments: ["-l", "-c", "HOMEBREW_NO_AUTO_UPDATE=1 brew install fontforge 2>&1"]
            )
            await MainActor.run {
                if result {
                    let _ = Task { await self.checkFontForge() }
                } else {
                    self.fontforgeStatus = .failed(message: "Installation failed. Check console for details.")
                }
            }
        }
    }

    func installFonttools() {
        fonttoolsStatus = .installing
        Task.detached {
            let result = await self.runShell(
                "/bin/zsh",
                arguments: ["-l", "-c", "HOMEBREW_NO_AUTO_UPDATE=1 brew install fonttools 2>&1"]
            )
            await MainActor.run {
                if result {
                    let _ = Task { await self.checkFonttools() }
                } else {
                    self.fonttoolsStatus = .failed(message: "Installation failed. Try: brew install fonttools")
                }
            }
        }
    }

    nonisolated private func runShell(_ executable: String, arguments: [String]) async -> Bool {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.standardOutput = Pipe()
            process.standardError = Pipe()
            process.terminationHandler = { proc in
                continuation.resume(returning: proc.terminationStatus == 0)
            }
            do {
                try process.run()
            } catch {
                continuation.resume(returning: false)
            }
        }
    }

    /// Handle dropped font file URLs.
    func addFonts(from urls: [URL]) {
        let fontExtensions = ["ttf", "otf", "ttc", "otc"]
        let fontURLs = urls.filter { fontExtensions.contains($0.pathExtension.lowercased()) }

        for url in fontURLs {
            guard !fontItems.contains(where: { $0.url == url }) else { continue }
            let info = parseFontMetadata(url: url)
            fontItems.append(info)
        }
    }

    /// Detect if a font file is a variable font by checking for the 'fvar' SFNT table.
    private func detectVariableFont(url: URL) -> (isVariable: Bool, instanceCount: Int, labels: [String], axisTags: [String]) {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe),
              data.count > 12 else { return (false, 0, [], []) }

        let version = data[0..<4].map { $0 }
        let sfntVersion = (UInt32(version[0]) << 24) | (UInt32(version[1]) << 16) | (UInt32(version[2]) << 8) | UInt32(version[3])
        let isSFNT = sfntVersion == 0x4F54544F || sfntVersion == 0x74727565 || sfntVersion == 0x00010000
        if !isSFNT { return (false, 0, [], []) }

        let numTables = Int((UInt16(data[4]) << 8) | UInt16(data[5]))
        var hasFvar = false
        var instanceCount = 0
        var labels: [String] = []
        var axisTags: [String] = []

        let dirOffset = 12
        for i in 0..<numTables {
            let offset = dirOffset + i * 16
            guard offset + 16 <= data.count else { break }
            let tag = String(bytes: data[offset..<offset+4], encoding: .ascii) ?? ""
            if tag == "fvar" {
                hasFvar = true
                let tableOffset = Int((UInt32(data[offset+8]) << 24) | (UInt32(data[offset+9]) << 16) | (UInt32(data[offset+10]) << 8) | UInt32(data[offset+11]))
                let fvarStart = tableOffset
                guard fvarStart + 16 <= data.count else { break }
                let axOffset = Int((UInt16(data[fvarStart+4]) << 8) | UInt16(data[fvarStart+5]))
                let axCount = Int((UInt16(data[fvarStart+8]) << 8) | UInt16(data[fvarStart+9]))
                let axSize = Int((UInt16(data[fvarStart+10]) << 8) | UInt16(data[fvarStart+11]))
                let instCount = Int((UInt16(data[fvarStart+12]) << 8) | UInt16(data[fvarStart+13]))
                let instSize = Int((UInt16(data[fvarStart+14]) << 8) | UInt16(data[fvarStart+15]))
                instanceCount = instCount

                // Read axis tags
                for j in 0..<axCount {
                    let axRecOffset = fvarStart + axOffset + j * axSize
                    guard axRecOffset + 4 <= data.count else { break }
                    if let axTag = String(bytes: data[axRecOffset..<axRecOffset+4], encoding: .ascii) {
                        axisTags.append(axTag)
                    }
                }

                labels = (0..<instCount).map { i in
                    let instRecOffset = fvarStart + axOffset + axCount * axSize + i * instSize
                    guard instRecOffset + 2 <= data.count else { return "Instance \(i+1)" }
                    let nameID = Int((UInt16(data[instRecOffset]) << 8) | UInt16(data[instRecOffset+1]))
                    return "\(nameID)"
                }
                break
            }
        }
        return (hasFvar, instanceCount, labels, axisTags)
    }

    /// Read font metadata using CoreText.
    func parseFontMetadata(url: URL) -> FontItem {
        let fileName = url.lastPathComponent
        let fileType = url.pathExtension.uppercased()
        var familyName = fileName
        var postScriptName = fileName
        var styleName = "Regular"
        var weight = "Regular"
        var isMonospaced = false
        var version = ""
        var isVariable = false
        var instanceCount = 0
        var instanceLabels: [String] = []

        // Detect variable font
        let varInfo = detectVariableFont(url: url)
        isVariable = varInfo.isVariable
        instanceCount = varInfo.instanceCount
        instanceLabels = varInfo.labels

        let axisTags = varInfo.axisTags

        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] else {
            return FontItem(url: url, fileName: fileName, familyName: fileName,
                            postScriptName: fileName, styleName: "Unknown", weight: "Unknown",
                            isMonospaced: false, fileType: fileType, version: "",
                            isVariable: isVariable, namedInstanceCount: instanceCount,
                            namedInstanceLabels: instanceLabels, axisTags: axisTags)
        }

        if let first = descriptors.first {
            familyName = (CTFontDescriptorCopyAttribute(first, kCTFontFamilyNameAttribute) as? String) ?? fileName
            postScriptName = (CTFontDescriptorCopyAttribute(first, kCTFontPostScriptNameKey) as? String) ?? fileName
            styleName = (CTFontDescriptorCopyAttribute(first, kCTFontStyleNameAttribute) as? String) ?? "Regular"
            version = (CTFontDescriptorCopyAttribute(first, kCTFontVersionNameKey) as? String) ?? ""

            // Weight
            if let weightNumber = CTFontDescriptorCopyAttribute(first, kCTFontWeightTrait) as? NSNumber {
                let w = weightNumber.doubleValue
                switch w {
                case let val where val < -0.4: weight = "Thin"
                case let val where val < 0.0: weight = "Light"
                case let val where val < 0.23: weight = "Regular"
                case let val where val < 0.3: weight = "Medium"
                case let val where val < 0.4: weight = "SemiBold"
                case let val where val < 0.56: weight = "Bold"
                case let val where val < 0.7: weight = "Heavy"
                default: weight = "Black"
                }
            }

            // Monospace detection
            if let traits = CTFontDescriptorCopyAttribute(first, kCTFontTraitsAttribute) as? [String: Any] {
                if let symbolic = traits[kCTFontSymbolicTrait as String] as? NSNumber {
                    // kCTFontMonoSpaceTrait = 1 << 10 = 1024
                    isMonospaced = (symbolic.intValue & (1 << 10)) != 0
                }
            }
        }

        return FontItem(url: url, fileName: fileName, familyName: familyName,
                        postScriptName: postScriptName, styleName: styleName, weight: weight,
                        isMonospaced: isMonospaced, fileType: fileType, version: version,
                        isVariable: isVariable, namedInstanceCount: instanceCount,
                        namedInstanceLabels: instanceLabels, axisTags: axisTags)
    }

    /// Remove a font from the list.
    func removeFont(_ item: FontItem) {
        fontItems.removeAll { $0.id == item.id }
    }

    /// Clear the list.
    func removeAllFonts() {
        fontItems.removeAll()
    }

    /// Remove selected fonts (using a tracked selection set from the view).
    @Published var selectedIDs = Set<UUID>()
    func removeSelectedFonts() {
        guard !selectedIDs.isEmpty else { return }
        fontItems.removeAll { selectedIDs.contains($0.id) }
        selectedIDs.removeAll()
    }

    /// Process all pending fonts.
    func processAllFonts() {
        let pending = fontItems.indices.filter {
            if case .pending = fontItems[$0].state { return true }
            return false
        }
        guard !pending.isEmpty else { return }

        isProcessing = true
        processedCount = 0

        // Count total work items: variable fonts expand to their instance count
        var total = 0
        for idx in pending {
            let item = fontItems[idx]
            if item.isVariable && item.namedInstanceCount > 0 {
                total += item.namedInstanceCount
            } else {
                total += 1
            }
        }
        totalCount = total

        Task.detached {
            await self.runFontForge(indices: pending)
        }
    }

    private func resourceURL(forResource name: String, withExtension ext: String) -> URL? {
        if let url = Bundle.module.url(forResource: name, withExtension: ext) {
            return url
        }
        if let resourcesURL = Bundle.main.resourceURL {
            let url = resourcesURL.appendingPathComponent(name).appendingPathExtension(ext)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
            let flatName = (name as NSString).lastPathComponent
            let flatURL = resourcesURL.appendingPathComponent(flatName).appendingPathExtension(ext)
            if FileManager.default.fileExists(atPath: flatURL.path) {
                return flatURL
            }
        }
        return nil
    }

    private func runFontForge(indices: [Array<FontItem>.Index]) async {
        // Get bundled resource URLs
        guard let ligaturizePy = resourceURL(forResource: "ligaturize", withExtension: "py"),
              let decomposePy = resourceURL(forResource: "decompose_variable", withExtension: "py"),
              let rebundlePy = resourceURL(forResource: "rebundle_variable", withExtension: "py"),
              let mergePy = resourceURL(forResource: "merge_to_variable", withExtension: "py"),
              let firaRegular = resourceURL(forResource: "FiraCode-Regular", withExtension: "otf"),
              let firaBold = resourceURL(forResource: "FiraCode-Bold", withExtension: "otf"),
              let firaLight = resourceURL(forResource: "FiraCode-Light", withExtension: "otf"),
              let firaMedium = resourceURL(forResource: "FiraCode-Medium", withExtension: "otf"),
              let firaRetina = resourceURL(forResource: "FiraCode-Retina", withExtension: "otf"),
              let firaSemiBold = resourceURL(forResource: "FiraCode-SemiBold", withExtension: "otf")
        else {
            await MainActor.run {
                for idx in indices { fontItems[idx].state = .failed(message: "Missing bundled resources.") }
                isProcessing = false
            }
            return
        }

        let ffPath = resolveCommand("fontforge") ?? "/opt/homebrew/bin/fontforge"

        // Set up temp working directory
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("ligaturizer-\(UUID().uuidString)")
        let firaOTFDir = tempDir.appendingPathComponent("fonts/fira/distr/otf", isDirectory: true)

        do {
            try FileManager.default.createDirectory(at: firaOTFDir, withIntermediateDirectories: true)
            for (src, name) in [(ligaturizePy, "ligaturize.py"), (decomposePy, "decompose_variable.py"),
                                 (rebundlePy, "rebundle_variable.py"), (mergePy, "merge_to_variable.py")] {
                try FileManager.default.copyItem(at: src, to: tempDir.appendingPathComponent(name))
            }
            let ligaturesSrc = resourceURL(forResource: "ligatures", withExtension: "py")
            let charDictSrc = resourceURL(forResource: "char_dict", withExtension: "py")
            if let s = ligaturesSrc { try FileManager.default.copyItem(at: s, to: tempDir.appendingPathComponent("ligatures.py")) }
            if let s = charDictSrc { try FileManager.default.copyItem(at: s, to: tempDir.appendingPathComponent("char_dict.py")) }
            for (src, name) in [(firaRegular, "FiraCode-Regular.otf"), (firaBold, "FiraCode-Bold.otf"),
                                 (firaLight, "FiraCode-Light.otf"), (firaMedium, "FiraCode-Medium.otf"),
                                 (firaRetina, "FiraCode-Retina.otf"), (firaSemiBold, "FiraCode-SemiBold.otf")] {
                try FileManager.default.copyItem(at: src, to: firaOTFDir.appendingPathComponent(name))
            }
        } catch {
            await MainActor.run {
                for idx in indices { fontItems[idx].state = .failed(message: "Setup: \(error.localizedDescription)") }
                isProcessing = false
            }
            try? FileManager.default.removeItem(at: tempDir)
            return
        }

        let scriptPath = tempDir.appendingPathComponent("ligaturize.py").path
        let decomposePath = tempDir.appendingPathComponent("decompose_variable.py").path

        for idx in indices {
            let item = await MainActor.run { fontItems[idx] }
            let sourceURL = item.url
            let outputDir = sourceURL.deletingLastPathComponent()
            let inputPath = sourceURL.path

            // --- Handle variable fonts: decompose into static instances ---
            var firstDecomposedPath: String?
            var decomposedCount = 1

            if item.isVariable && item.namedInstanceCount > 0 {
                await MainActor.run {
                    fontItems[idx].state = .processing(progress: "Decomposing variable font...")
                }

                let decompDir = tempDir.appendingPathComponent("decomposed-\(item.id)", isDirectory: true)
                try? FileManager.default.createDirectory(at: decompDir, withIntermediateDirectories: true)

                let decProc = Process()
                let pythonPath = resolveFonttoolsPython() ?? "/usr/bin/python3"
                decProc.executableURL = URL(fileURLWithPath: pythonPath)
                decProc.arguments = [decomposePath, inputPath, decompDir.path]
                decProc.currentDirectoryURL = tempDir
                let outPipe = Pipe()
                let errPipe = Pipe()
                decProc.standardOutput = outPipe
                decProc.standardError = errPipe

                do {
                    try decProc.run()
                    decProc.waitUntilExit()
                    if decProc.terminationStatus == 0 {
                        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                        let outStr = String(data: outData, encoding: .utf8) ?? ""
                        var paths: [String] = []
                        for line in outStr.components(separatedBy: "\n") {
                            if line.hasPrefix("OUTPUT:") {
                                paths.append(String(line.dropFirst(7)))
                            }
                        }
                        firstDecomposedPath = paths.first
                        decomposedCount = paths.count
                        await MainActor.run {
                            totalCount = totalCount - 1 + decomposedCount
                        }
                    }
                } catch {
                    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    let errMsg = String(data: errData, encoding: .utf8) ?? ""
                    await MainActor.run {
                        fontItems[idx].state = .failed(message: "Decomposition failed: \(errMsg)")
                    }
                    _ = await MainActor.run { processedCount += 1 }
                    continue
                }
            }

            // --- Ligaturize one instance (first/default) ---
            let instanceToLigaturize = firstDecomposedPath ?? inputPath

            await MainActor.run {
                fontItems[idx].state = .processing(progress: "Ligaturizing...")
            }

            let ligaProc = Process()
            ligaProc.executableURL = URL(fileURLWithPath: ffPath)
            ligaProc.arguments = [
                "-lang=py", "-script", scriptPath,
                instanceToLigaturize,
                "--output-dir=\(outputDir.path)",
                "--output-name=Liga \(item.familyName)",
                "--prefix="
            ]
            ligaProc.currentDirectoryURL = tempDir
            let lErrPipe = Pipe()
            ligaProc.standardOutput = Pipe()
            ligaProc.standardError = lErrPipe

            var ligaOutputURL: URL?
            do {
                try ligaProc.run()
                ligaProc.waitUntilExit()
            } catch {
                await MainActor.run {
                    fontItems[idx].state = .failed(message: "FontForge error: \(error.localizedDescription)")
                }
                _ = await MainActor.run { processedCount += decomposedCount }
                continue
            }

            if ligaProc.terminationStatus != 0 {
                let errData = lErrPipe.fileHandleForReading.readDataToEndOfFile()
                let errMsg = String(data: errData, encoding: .utf8) ?? "Unknown error"
                await MainActor.run {
                    fontItems[idx].state = .failed(message: errMsg.count > 500 ? String(errMsg.prefix(500)) + "..." : errMsg)
                }
                _ = await MainActor.run { processedCount += decomposedCount }
                continue
            }

            // Find the ligaturized output file
            if let contents = try? FileManager.default.contentsOfDirectory(at: outputDir, includingPropertiesForKeys: [.creationDateKey]) {
                let candidates = contents.filter {
                    let n = $0.lastPathComponent
                    return n.hasPrefix("Liga") && (n.hasSuffix(".ttf") || n.hasSuffix(".otf"))
                }
                let sorted = candidates.sorted {
                    let d0 = (try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
                    let d1 = (try? $1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
                    return d0 > d1
                }
                ligaOutputURL = sorted.first
            }

            // --- For variable fonts: rebundle into a single variable font ---
            var outputURLs: [URL] = []

            if item.isVariable, let ligaURL = ligaOutputURL {
                await MainActor.run {
                    fontItems[idx].state = .processing(progress: "Rebundling variable font...")
                }

                let ext = item.fileType.lowercased()
                // Use the original filename (minus extension) to ensure unique output names
                // e.g. "GeistMono-Italic-VariableFont_wght.ttf" -> "LigaGeistMono-Italic-VariableFont_wght.ttf"
                let sourceBaseName = sourceURL.deletingPathExtension().lastPathComponent
                let rebundledName = "Liga\(sourceBaseName).\(ext)"
                let rebundledPath = outputDir.appendingPathComponent(rebundledName)

                let rbProc = Process()
                let pyPath = resolveFonttoolsPython() ?? "/usr/bin/python3"
                rbProc.executableURL = URL(fileURLWithPath: pyPath)
                rbProc.arguments = [rebundlePy.path, sourceURL.path, ligaURL.path, rebundledPath.path]
                rbProc.currentDirectoryURL = tempDir
                let rbErrPipe = Pipe()
                rbProc.standardOutput = Pipe()
                rbProc.standardError = rbErrPipe

                do {
                    try rbProc.run()
                    rbProc.waitUntilExit()
                    if rbProc.terminationStatus == 0, FileManager.default.fileExists(atPath: rebundledPath.path) {
                        // Clean up intermediate files
                        try? FileManager.default.removeItem(at: ligaURL)
                        if let d = firstDecomposedPath {
                            try? FileManager.default.removeItem(atPath: (d as NSString).deletingLastPathComponent)
                        }
                        outputURLs = [rebundledPath]
                    } else {
                        let errData = rbErrPipe.fileHandleForReading.readDataToEndOfFile()
                        let errMsg = String(data: errData, encoding: .utf8) ?? ""
                        print("Rebundle failed: \(errMsg), keeping static output")
                        outputURLs = [ligaURL]
                    }
                } catch {
                    print("Rebundle error: \(error.localizedDescription), keeping static output")
                    outputURLs = [ligaURL]
                }
            } else if let ligaURL = ligaOutputURL {
                // Static font: just the single output
                outputURLs = [ligaURL]
            }

            await MainActor.run {
                if outputURLs.isEmpty {
                    fontItems[idx].state = .failed(message: "No output produced")
                } else {
                    fontItems[idx].state = .completed(outputURLs: outputURLs)
                }
            }

            // Mark remaining work as done
            let remaining = decomposedCount - 1
            if remaining > 0 {
                _ = await MainActor.run { processedCount += remaining }
            }
        }

        // --- Post-processing: merge static fonts into variable if requested ---
        let shouldMerge = await MainActor.run { bundleAsVariable && canBundleAsVariable }
        if shouldMerge {
            await mergeToVariableFonts(tempDir: tempDir)
        }

        // Clean up temp dir after everything is done
        try? FileManager.default.removeItem(at: tempDir)

        await MainActor.run { isProcessing = false }
    }

    private func mergeToVariableFonts(tempDir: URL) async {
        let groups = await MainActor.run { familyGroups }

        guard let mergePy = resourceURL(forResource: "merge_to_variable", withExtension: "py") else { return }

        for group in groups {
            // Only merge completed items in this group
            let completedItems = group.filter {
                if case .completed = $0.state { return true }
                return false
            }
            guard completedItems.count >= 2 else { continue }

            let outputDir = completedItems.first!.url.deletingLastPathComponent()
            let familyName = completedItems.first!.familyName.replacingOccurrences(of: " ", with: "")
            let ext = completedItems.first!.fileType.lowercased()
            let mergedName = "Liga\(familyName)Variable.\(ext)"
            let mergedPath = outputDir.appendingPathComponent(mergedName)

            let inputPaths: [String] = completedItems.compactMap { item in
                if case .completed(let urls) = item.state, let first = urls.first {
                    return first.path
                }
                return nil
            }
            guard inputPaths.count >= 2 else { continue }

            let mergeProc = Process()
            let pythonPath = resolveFonttoolsPython() ?? "/usr/bin/python3"
            mergeProc.executableURL = URL(fileURLWithPath: pythonPath)
            mergeProc.arguments = [mergePy.path, mergedPath.path] + inputPaths
            mergeProc.currentDirectoryURL = tempDir
            let errPipe = Pipe()
            mergeProc.standardOutput = Pipe()
            mergeProc.standardError = errPipe

            do {
                try mergeProc.run()
                mergeProc.waitUntilExit()
            } catch {
                print("Merge failed: \(error.localizedDescription)")
                continue
            }

            if mergeProc.terminationStatus == 0, FileManager.default.fileExists(atPath: mergedPath.path) {
                // Add the merged variable font as a new item and remove the individual ones
                let mergedItem = FontItem(
                    url: mergedPath, fileName: mergedPath.lastPathComponent,
                    familyName: "Liga " + completedItems.first!.familyName,
                    postScriptName: "Liga\(familyName)Variable", styleName: "Variable",
                    weight: "Variable", isMonospaced: completedItems.first!.isMonospaced,
                    fileType: ext.uppercased(), version: "",
                    isVariable: true, namedInstanceCount: completedItems.count,
                    namedInstanceLabels: completedItems.map { $0.styleName },
                    axisTags: ["wght"]
                )
                // Remove old items from the list
                await MainActor.run {
                    let idsToRemove = Set(completedItems.map { $0.id })
                    fontItems.removeAll { idsToRemove.contains($0.id) }
                    var newItem = mergedItem
                    newItem.state = .completed(outputURLs: [mergedPath])
                    fontItems.append(newItem)
                }
            } else {
                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                let errMsg = String(data: errData, encoding: .utf8) ?? "Unknown error"
                print("Merge warning: \(errMsg)")
                await MainActor.run {
                    mergeWarning = "Could not merge \(completedItems.first?.familyName ?? "fonts") into a variable font. The masters are not compatible (different internal structures). Individual ligaturized files were kept instead."
                }
                // Auto-clear the warning after 10 seconds
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                await MainActor.run { mergeWarning = nil }
            }
        }
    }
}
