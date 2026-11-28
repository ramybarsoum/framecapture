import AppKit
import Foundation
import Vision

enum CaptureMode: String, CaseIterable, Identifiable, Sendable {
    case area = "Area", window = "Window", display = "Display", timed = "Timer", recording = "Recording", text = "Text Capture"

    var id: Self { self }
    var needsScreenRecordingAccess: Bool { self != .window }
    func includesFrameCapture(whenFrontmost frontmost: Bool) -> Bool {
        self == .display && frontmost
    }

    var usesRegion: Bool { self == .area || self == .text }
    var fileExtension: String { self == .recording ? "mov" : "png" }

    func arguments(cursor: Bool, microphone: Bool, systemAudio: Bool) -> [String] {
        switch self {
        case .area, .text: ["-i", "-s"]
        case .window: ["-i", "-w"]
        case .display: cursor ? ["-m", "-C"] : ["-m"]
        case .timed: cursor ? ["-m", "-T", "5", "-C"] : ["-m", "-T", "5"]
        case .recording: ["-i", "-Jvideo"] + (microphone ? ["-g"] : []) + (systemAudio ? ["-A"] : [])
        }
    }

    var icon: String {
        switch self {
        case .area: "viewfinder"
        case .text: "text.viewfinder"
        case .window: "macwindow"
        case .display: "display"
        case .timed: "timer"
        case .recording: "record.circle"
        }
    }
}

struct CaptureFile: Identifiable, Hashable {
    let url: URL

    init(url: URL) {
        self.url = url.resolvingSymlinksInPath()
    }

    var id: URL { url }
    var isVideo: Bool { url.pathExtension == "mov" }
    var title: String { url.deletingPathExtension().lastPathComponent }
}

enum TextCaptureDestination: String {
    case clipboard, file
}

struct CaptureLibrary {
    let directory: URL

    func contents() throws -> [CaptureFile] {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]
        )
        .filter { url in
            ["png", "mov"].contains(url.pathExtension)
                && (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }
        .sorted { $0.lastPathComponent > $1.lastPathComponent }
        .map(CaptureFile.init)
    }

    func temporaryOutput(for mode: CaptureMode) -> URL {
        directory.appendingPathComponent(".\(UUID().uuidString).\(mode.fileExtension)")
    }

    static func writePNG(_ image: CGImage, to url: URL) throws {
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw CaptureFailure.invalidPNG
        }
        try png.write(to: url, options: [.atomic])
    }

    func save(_ temporary: URL) throws -> CaptureFile {
        let destination = directory.appendingPathComponent(filename(extension: temporary.pathExtension))
        try FileManager.default.moveItem(at: temporary, to: destination)
        return CaptureFile(url: destination)
    }

    func copyScreenshot(_ file: CaptureFile, to folder: URL) throws {
        let destination = folder.appendingPathComponent(file.url.lastPathComponent).resolvingSymlinksInPath()
        guard destination != file.url else { return }
        let temporary = folder.appendingPathComponent(".\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: temporary) }
        try FileManager.default.copyItem(at: file.url, to: temporary)
        try FileManager.default.moveItem(at: temporary, to: destination)
    }

    func saveText(_ text: String, to folder: URL) throws {
        if folder == directory {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let destination = folder.appendingPathComponent(filename(extension: "txt"))
        try text.write(to: destination, atomically: true, encoding: .utf8)
    }

    private func filename(extension fileExtension: String) -> String {
        let date = Date.now.ISO8601Format().replacingOccurrences(of: ":", with: "-")
        return "\(date) \(UUID().uuidString.prefix(8)).\(fileExtension)"
    }
}

enum ScreenCapture {
    nonisolated static func run(
        _ mode: CaptureMode, cursor: Bool, microphone: Bool, systemAudio: Bool, output: URL
    ) async throws -> Bool {
        try await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = mode.arguments(cursor: cursor, microphone: microphone, systemAudio: systemAudio)
                + [output.path]
            try process.run()
            process.waitUntilExit()
            let size = try? output.resourceValues(forKeys: [.fileSizeKey]).fileSize
            guard process.terminationStatus == 0 else {
                if process.terminationStatus == 1, size == nil,
                   [.area, .window, .recording].contains(mode) { return false }
                throw CocoaError(.fileWriteUnknown)
            }
            return (size ?? 0) > 0
        }.value
    }

    nonisolated static func recognizeText(in url: URL) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            try recognize(using: VNImageRequestHandler(url: url))
        }.value
    }

    nonisolated static func recognizeText(in image: CGImage) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            try recognize(using: VNImageRequestHandler(cgImage: image))
        }.value
    }

    private nonisolated static func recognize(using handler: VNImageRequestHandler) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        try handler.perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}
