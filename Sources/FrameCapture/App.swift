import AppKit
import AVKit
import Sparkle
import SwiftUI

@main
enum FrameCaptureEntry {
    @MainActor static func main() {
        if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--verify-local-workflow" {
            do {
                try verifyLocalWorkflow(at: URL(fileURLWithPath: CommandLine.arguments[2]))
                print("PASS: executable persisted, reopened and decoded a synthetic PNG")
            } catch {
                FileHandle.standardError.write(Data("\(error)\n".utf8))
                exit(1)
            }
            return
        }
        CaptureTheme.registerFonts()
        FrameCaptureApp.main()
    }
}

@MainActor
final class CaptureAppDelegate: NSObject, NSApplicationDelegate {
    let model = CaptureModel()
    let updateReadiness = UpdateReadiness()
    lazy var updates = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: updateReadiness, userDriverDelegate: nil
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.enableShortcuts()
        updates.startUpdater()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard let openLibrary = model.openLibrary else { return true }
        openLibrary()
        return false
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if !model.unavailableShortcuts.isEmpty {
            model.enableShortcuts()
        }
    }
}

struct FrameCaptureApp: App {
    @NSApplicationDelegateAdaptor(CaptureAppDelegate.self) private var delegate

    var body: some Scene {
        @Bindable var model = delegate.model
        Window("rCapture", id: "library") {
            LibraryView(model: model)
                .font(CaptureTheme.body)
                .tint(CaptureTheme.accent)
        }
        .defaultSize(width: 920, height: 620)
        .commands {
            CommandGroup(after: .appInfo) {
                CheckForUpdatesButton(controller: delegate.updates)
            }
            CommandMenu("Capture") {
                ForEach(CaptureShortcut.allCases) { shortcut in
                    Button(shortcut.title) { model.capture(shortcut.mode) }
                }
                Button("Capture Window") { model.capture(.window) }
            }
        }

        MenuBarExtra {
            if let version = delegate.updateReadiness.version {
                CheckForUpdatesButton(controller: delegate.updates, title: "Install rCapture \(version)…")
                    .disabled(model.activeMode != nil)
                Divider()
            }
            CaptureMenu(model: model)
        } label: {
            if delegate.updateReadiness.version != nil {
                Image(systemName: "arrow.down.circle.fill")
                    .accessibilityLabel("rCapture, update ready")
            } else {
                Image(systemName: "viewfinder")
                    .accessibilityLabel("rCapture")
            }
        }

        Settings {
            TabView {
                Form {
                    Section("Screenshots") {
                        LabeledContent("Save copies to") {
                            HStack {
                                if let folder = model.captureFolder {
                                    Text(folder.lastPathComponent)
                                        .lineLimit(1)
                                        .help(folder.path)
                                } else {
                                    Text("FrameCapture Library")
                                        .foregroundStyle(.secondary)
                                }
                                Button("Choose Folder…") { model.chooseCaptureFolder() }
                            }
                        }
                        if model.captureFolder != nil {
                            Button("Use FrameCapture Library Only") { model.captureFolder = nil }
                        }
                        Toggle("Copy screenshots and saved edits automatically", isOn: $model.autoCopyScreenshots)
                        Toggle("Include cursor in display captures", isOn: $model.cursor)
                    }
                    Section("Text Capture") {
                        Picker("When text is captured", selection: $model.textDestination) {
                            Text("Copy to Clipboard").tag(TextCaptureDestination.clipboard)
                            Text("Save as Text File").tag(TextCaptureDestination.file)
                        }
                        if model.textDestination == .file {
                            Text("Text files go to the selected folder or the FrameCapture Library folder.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Section("Recording") {
                        Toggle("Record microphone", isOn: $model.microphone)
                        Toggle("Record system audio", isOn: $model.systemAudio)
                    }
                }
                .formStyle(.grouped)
                .tabItem { Label("Capture", systemImage: "viewfinder") }
                Form {
                    ForEach(CaptureShortcut.allCases) { shortcut in
                        LabeledContent(shortcut.title, value: shortcut.label)
                    }
                    if !model.unavailableShortcuts.isEmpty {
                        Text("Unavailable: " + model.unavailableShortcuts.map(\.label).joined(separator: ", "))
                        Text("Turn off the matching system shortcuts under Keyboard → Keyboard Shortcuts → Screenshots. If another app uses ⌘⇧2, change that app’s shortcut.")
                            .foregroundStyle(.secondary)
                        Button("Open Keyboard Settings") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        Button("Retry Shortcuts") { model.enableShortcuts() }
                    }
                }
                .formStyle(.grouped)
                .tabItem { Label("Shortcuts", systemImage: "keyboard") }
                UpdatesSettings(controller: delegate.updates)
                    .tabItem { Label("Updates", systemImage: "arrow.down.circle") }
                SharingSettings(model: model)
                    .tabItem { Label("Sharing", systemImage: "link") }
            }
            .padding(12)
            .frame(minWidth: 490, minHeight: 440)
            .font(CaptureTheme.body)
            .tint(CaptureTheme.accent)
            .background(CaptureTheme.background)
        }
    }
}

@MainActor @Observable
final class CaptureModel {
    @ObservationIgnored @AppStorage("autoCopyScreenshots") var autoCopyScreenshots = true
    @ObservationIgnored @AppStorage("captureCursor") var cursor = false
    @ObservationIgnored @AppStorage("captureMicrophone") var microphone = false
    @ObservationIgnored @AppStorage("captureSystemAudio") var systemAudio = false

    var captureFolder = UserDefaults.standard.url(forKey: "captureFolder") {
        didSet { UserDefaults.standard.set(captureFolder, forKey: "captureFolder") }
    }
    var textDestination = TextCaptureDestination(
        rawValue: UserDefaults.standard.string(forKey: "textCaptureDestination") ?? ""
    ) ?? .clipboard {
        didSet { UserDefaults.standard.set(textDestination.rawValue, forKey: "textCaptureDestination") }
    }

    let cloud = CloudModel()

    @ObservationIgnored private lazy var shortcuts = CaptureShortcuts { [weak self] shortcut in
        self?.capture(shortcut.mode, revealSavedScreenshot: shortcut.revealsScreenshot)
    }
    @ObservationIgnored var openLibrary: (() -> Void)?
    var unavailableShortcuts: [CaptureShortcut] = []

    func enableShortcuts() {
        unavailableShortcuts = shortcuts.register()
    }

    private var pinnedWindows: [URL: NSWindow] = [:]

    private let library = CaptureLibrary(directory: URL.applicationSupportDirectory
        .appendingPathComponent("FrameCapture/Captures", isDirectory: true))
    var files: [CaptureFile] = []
    var selection: URL?
    var activeMode: CaptureMode?
    var status = ""
    var failure: String?
    private var showingPermissionNotice = false
    @ObservationIgnored private let textFeedback = TextCaptureFeedback()

    func chooseCaptureFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose Capture Folder"
        panel.prompt = "Choose"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = captureFolder
        if panel.runModal() == .OK { captureFolder = panel.url }
    }

    func refresh() {
        do { files = try library.contents() }
        catch { failure = error.localizedDescription }
    }

    func capture(_ mode: CaptureMode, revealSavedScreenshot: Bool = false) {
        guard activeMode == nil, !showingPermissionNotice else { return }
        textFeedback.dismiss()
        guard !mode.needsScreenRecordingAccess || CGPreflightScreenCaptureAccess() else {
            showScreenRecordingSetup()
            if mode == .text { textFeedback.show(.failed) }
            return
        }
        activeMode = mode
        status = ""
        let output = library.temporaryOutput(for: mode)
        let previousApp = NSWorkspace.shared.frontmostApplication
        let includesFrameCapture = mode.includesFrameCapture(
            whenFrontmost: previousApp?.processIdentifier == ProcessInfo.processInfo.processIdentifier
        )
        Task {
            let windows = includesFrameCapture ? [] : NSApp.windows.filter { $0.isVisible && $0.canBecomeKey }
            windows.forEach { $0.orderOut(nil) }
            var textResult: TextCaptureResult?
            var didSaveScreenshot = false
            defer {
                try? FileManager.default.removeItem(at: output)
                windows.forEach { $0.orderFront(nil) }
                activeMode = nil
                if didSaveScreenshot && revealSavedScreenshot {
                    openLibrary?()
                    NSApp.activate()
                } else if mode.usesRegion, NSApp.isActive,
                          previousApp?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                    previousApp?.activate()
                }
                if let textResult { textFeedback.show(textResult) }
            }
            do {
                if mode == .text {
                    try await Task.sleep(for: .milliseconds(250))
                    guard let image = try await StillCapture.capture(.text, cursor: false) else {
                        status = "Capture canceled"
                        textResult = .canceled
                        return
                    }
                    if NSApp.isActive, previousApp?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                        previousApp?.activate()
                    }
                    textResult = try await deliverRecognizedText(
                        ScreenCapture.recognizeText(in: image), to: textDestination
                    )
                    return
                }
                try FileManager.default.createDirectory(at: library.directory, withIntermediateDirectories: true)
                try await Task.sleep(for: .milliseconds(250))
                let completed: Bool
                if mode == .recording {
                    completed = try await ScreenCapture.run(
                        mode, cursor: cursor, microphone: microphone, systemAudio: systemAudio, output: output
                    )
                } else if let image = try await StillCapture.capture(
                    mode, cursor: cursor, includesFrameCapture: includesFrameCapture
                ) {
                    try CaptureLibrary.writePNG(image, to: output)
                    completed = true
                } else {
                    completed = false
                }
                if completed {
                    let file = try library.save(output)
                    refresh()
                    selection = file.url
                    didSaveScreenshot = !file.isVideo
                    status = "Capture saved"
                    if !file.isVideo {
                        if autoCopyScreenshots { copyImage(file, savedStatus: "Capture saved and copied") }
                        saveScreenshotCopy(file)
                    }
                } else {
                    status = "Capture canceled"
                }
            } catch {
                if mode == .text {
                    textResult = .failed
                    status = "Text capture failed"
                } else {
                    failure = error.localizedDescription
                }
            }
        }
    }

    private func showScreenRecordingSetup() {
        showingPermissionNotice = true
        defer { showingPermissionNotice = false }
        status = "Screen recording permission required"
        let alert = NSAlert()
        alert.messageText = "Allow FrameCapture to capture your screen"
        alert.informativeText = "In Screen & System Audio Recording, enable FrameCapture. If it isn’t listed, click + and select FrameCapture from Applications. Quit and reopen FrameCapture after granting access."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    func saveMarkup(_ image: CGImage) throws {
        let output = library.temporaryOutput(for: .area)
        defer { try? FileManager.default.removeItem(at: output) }
        try CaptureLibrary.writePNG(image, to: output)
        let saved = try library.save(output)
        refresh()
        selection = saved.id
        status = "Markup saved as a new capture"
        if autoCopyScreenshots {
            copyImage(saved, savedStatus: "Markup saved and copied")
        }
        saveScreenshotCopy(saved)
    }

    private func saveScreenshotCopy(_ file: CaptureFile) {
        guard let captureFolder else { return }
        do {
            try library.copyScreenshot(file, to: captureFolder)
        } catch {
            failure = "The screenshot is in your library. Its copy couldn’t be saved to \(captureFolder.lastPathComponent)."
        }
    }

    func togglePin(_ file: CaptureFile) {
        if let window = pinnedWindows.removeValue(forKey: file.id), window.isVisible {
            window.close()
            return
        }
        guard let image = NSImage(contentsOf: file.url) else { return }
        let ratio = min(1, 480 / max(image.size.width, 1), 340 / max(image.size.height, 1))
        let window = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: image.size.width * ratio, height: image.size.height * ratio),
            styleMask: [.titled, .closable, .resizable, .utilityWindow], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.hidesOnDeactivate = false
        window.title = "Pinned Capture"
        let view = NSImageView(image: image)
        view.imageScaling = .scaleProportionallyUpOrDown
        window.contentView = view
        pinnedWindows[file.id] = window
        window.center()
        window.orderFrontRegardless()
    }

    func copy(_ file: CaptureFile) {
        if file.isVideo {
            let clipboard = NSPasteboard.general
            clipboard.clearContents()
            status = clipboard.writeObjects([file.url as NSURL]) ? "Copied to clipboard" : "Could not copy the recording"
        } else {
            copyImage(file, savedStatus: "Copied to clipboard")
        }
    }

    private func copyImage(_ file: CaptureFile, savedStatus: String) {
        do {
            try CaptureClipboard.copyImage(at: file.url)
            status = savedStatus
        } catch {
            failure = "Could not copy the image. The file is still in the library."
        }
    }

    @discardableResult
    private func deliverRecognizedText(_ text: String, to destination: TextCaptureDestination) throws -> TextCaptureResult {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            status = "No text found"
            return .failed
        }
        switch destination {
        case .clipboard:
            try CaptureClipboard.copyText(text)
            status = "Text copied"
            return .copied
        case .file:
            try library.saveText(text, to: captureFolder ?? library.directory)
            status = "Text file saved"
            return .saved
        }
    }

    func extractText(_ file: CaptureFile) {
        Task {
            do {
                try await deliverRecognizedText(ScreenCapture.recognizeText(in: file.url), to: .clipboard)
            } catch { failure = error.localizedDescription }
        }
    }

    func trash(_ file: CaptureFile) {
        do {
            try FileManager.default.trashItem(at: file.url, resultingItemURL: nil)
            selection = nil
            refresh()
        } catch { failure = error.localizedDescription }
    }
}

private struct CaptureMenu: View {
    @Environment(\.openWindow) private var openWindow
    let model: CaptureModel

    var body: some View {
        Button("Open FrameCapture") {
            openWindow(id: "library")
            NSApp.activate()
        }
        Divider()
        ForEach(CaptureMode.allCases) { mode in
            Button(mode.rawValue, systemImage: mode.icon) { model.capture(mode) }
                .disabled(model.activeMode != nil)
        }
        Divider()
        SettingsLink { Text("Settings") }
        Button("Quit FrameCapture") { NSApp.terminate(nil) }
    }
}

private struct LibraryView: View {
    @Environment(\.openWindow) private var openWindow
    @FocusState private var libraryDetailFocused: Bool
    @Bindable var model: CaptureModel

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Capture")
                        .font(CaptureTheme.small.weight(.semibold))
                        .foregroundStyle(CaptureTheme.muted)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(CaptureMode.allCases) { mode in
                        Button {
                            model.capture(mode)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: mode.icon)
                                    .foregroundStyle(CaptureTheme.accentText)
                                    .frame(width: 16)
                                    .accessibilityHidden(true)
                                Text(mode.rawValue)
                                    .foregroundStyle(CaptureTheme.ink)
                                    .lineLimit(1)
                                Spacer(minLength: 6)
                                if let shortcut = CaptureShortcut.forMode(mode) {
                                    Text(shortcut.label)
                                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(CaptureTheme.surface, in: RoundedRectangle(cornerRadius: 4))
                                        .fixedSize()
                                        .accessibilityLabel(shortcut.spokenLabel)
                                }
                            }
                            .accessibilityElement(children: .combine)
                            .padding(.horizontal, 10)
                            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(CaptureSidebarButtonStyle())
                        .disabled(model.activeMode != nil)
                    }
                }
                .padding(12)
                Rectangle().fill(CaptureTheme.border).frame(height: 1)
                List(selection: $model.selection) {
                    Section("Library") {
                        ForEach(model.files) { file in
                            Label(file.title, systemImage: file.isVideo ? "film" : "photo")
                                .lineLimit(1)
                                .tag(file.id)
                                .listRowBackground(CaptureTheme.sidebar)
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .background(CaptureTheme.sidebar)
            .navigationSplitViewColumnWidth(min: 205, ideal: 272)
        } detail: {
            Group {
                if let file = model.files.first(where: { $0.id == model.selection }) {
                    CaptureDetail(file: file, model: model)
                        .id(file.id)
                } else {
                    CaptureEmptyState()
                }
            }
            .focusable()
            .focusEffectDisabled()
            .focused($libraryDetailFocused)
            .defaultFocus($libraryDetailFocused, true)
        }
        .background(CaptureTheme.background)
        .navigationTitle("rCapture")
        .toolbar {
            if let mode = model.activeMode {
                ProgressView().controlSize(.small).accessibilityLabel("Capturing \(mode.rawValue)")
            }
            if !model.status.isEmpty { Text(model.status).foregroundStyle(.secondary) }
        }
        .onAppear {
            let action = openWindow
            model.openLibrary = { action(id: "library") }
        }
        .task { model.refresh() }
        .alert("rCapture", isPresented: Binding(
            get: { model.failure != nil },
            set: { if !$0 { model.failure = nil } }
        )) {
            Button("OK", role: .cancel) { model.failure = nil }
        } message: {
            Text(model.failure ?? "")
        }
    }
}

private struct CaptureEmptyState: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "viewfinder")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(CaptureTheme.accentText)
                .accessibilityHidden(true)
            Text("Capture your screen")
                .font(CaptureTheme.display)
                .foregroundStyle(CaptureTheme.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Choose an area, window, or display to start.")
                .foregroundStyle(CaptureTheme.muted)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CaptureTheme.background)
    }
}

private struct CaptureDetail: View {
    let file: CaptureFile
    let model: CaptureModel
    @State private var markup: MarkupSession?

    var body: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    Button("Copy", systemImage: "doc.on.doc") { model.copy(file) }
                    if !file.isVideo {
                        Button("Copy Text", systemImage: "text.viewfinder") { model.extractText(file) }
                        Button("Markup", systemImage: "pencil.tip") { markup = MarkupSession() }
                            .disabled(markup != nil)
                        Button("Pin", systemImage: "pin") { model.togglePin(file) }
                    }
                    Button("Reveal", systemImage: "folder") {
                        NSWorkspace.shared.activateFileViewerSelecting([file.url])
                    }
                    CloudActions(file: file, model: model)
                    Button("Move to Trash", systemImage: "trash", role: .destructive) { model.trash(file) }
                        .disabled(model.cloud.link(for: file) != nil || model.cloud.busy)
                }
                .fixedSize(horizontal: true, vertical: false)
                .padding(8)
            }
            .scrollIndicators(.visible)
            .frame(height: 40)
            .background(CaptureTheme.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12).strokeBorder(CaptureTheme.border)
                    .allowsHitTesting(false)
            }
            if let markup {
                InlineMarkupBar(session: markup, cancel: { self.markup = nil }, save: saveMarkup)
                if let error = markup.failure {
                    Text(error).foregroundStyle(.red)
                }
            }
            if file.isVideo {
                RecordingPreview(url: file.url)
            } else {
                OriginalImageViewer(url: file.url, markup: markup)
            }
        }
        .padding(20)
        .background(CaptureTheme.background)
    }

    private func saveMarkup() {
        guard let markup else { return }
        do {
            guard let original = OriginalImageViewer.loadOriginal(at: file.url) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            try model.saveMarkup(MarkupRenderer.render(original, marks: markup.finishedMarks))
            self.markup = nil
        } catch {
            markup.failure = error.localizedDescription
        }
    }
}

private struct RecordingPreview: View {
    let url: URL
    @State private var player: AVPlayer?

    var body: some View {
        VideoPlayer(player: player)
            .task(id: url) { player = AVPlayer(url: url) }
            .onDisappear { player?.pause() }
    }
}

@MainActor
private func verifyLocalWorkflow(at root: URL) throws {
    let directory = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let library = CaptureLibrary(directory: directory)
    _ = try library.contents()
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = library.temporaryOutput(for: .area)
    let pixel = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 1, pixelsHigh: 1, bitsPerSample: 8,
        samplesPerPixel: 3, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )
    guard let pixel else { throw CocoaError(.fileWriteUnknown) }
    pixel.setColor(.red, atX: 0, y: 0)
    guard let png = pixel.representation(using: .png, properties: [:]) else {
        throw CocoaError(.fileWriteUnknown)
    }
    try png.write(to: file)
    let saved = try library.save(file)
    let reopened = try library.contents()
    guard reopened == [saved], !saved.isVideo, NSImage(contentsOf: saved.url)?.isValid == true else {
        throw CocoaError(.fileReadCorruptFile)
    }
}
