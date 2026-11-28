import AppKit
import CoreImage
import CoreMedia
@preconcurrency import ScreenCaptureKit

@MainActor
enum StillCapture {
    static func capture(_ mode: CaptureMode, cursor: Bool) async throws -> CGImage? {
        if mode == .window || !CGPreflightScreenCaptureAccess() {
            return try await captureUsingPicker(mode, cursor: cursor)
        }

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main,
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let display = content.displays.first(where: { $0.displayID == number.uint32Value }) else {
            throw CaptureFailure.noDisplay
        }

        let region: CGRect?
        if mode.usesRegion {
            guard let chosen = RegionSelector.select(on: screen) else { return nil }
            region = chosen
        } else {
            region = nil
        }
        if mode == .timed {
            try await Task.sleep(for: .seconds(5))
        }
        let ownApps = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])
        return try await SCScreenshotManager.captureImage(
            contentFilter: filter, configuration: configuration(for: filter, region: region, cursor: cursor)
        )
    }

    private static func configuration(
        for filter: SCContentFilter, region: CGRect?, cursor: Bool
    ) -> SCStreamConfiguration {
        let configuration = SCStreamConfiguration()
        let dimensions = pixelSize(for: region?.size ?? filter.contentRect.size, scale: CGFloat(filter.pointPixelScale))
        configuration.width = Int(dimensions.width)
        configuration.height = Int(dimensions.height)
        configuration.showsCursor = cursor
        configuration.captureResolution = .best
        if let region { configuration.sourceRect = region }
        return configuration
    }

    nonisolated static func pixelSize(for size: CGSize, scale: CGFloat) -> CGSize {
        CGSize(width: max(1, (size.width * scale).rounded()), height: max(1, (size.height * scale).rounded()))
    }

    private static func captureUsingPicker(_ mode: CaptureMode, cursor: Bool) async throws -> CGImage? {
        let selection = CaptureSourcePicker()
        defer { SCContentSharingPicker.shared.isActive = false }
        guard let filter = try await selection.choose(mode) else { return nil }
        var region: CGRect?
        if mode.usesRegion {
            guard let screen = NSScreen.screens.first(where: { screen in
                guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                    return false
                }
                return CGDisplayBounds(number.uint32Value) == filter.contentRect
            }) else {
                throw CaptureFailure.noDisplay
            }
            guard let chosen = RegionSelector.select(on: screen) else { return nil }
            region = chosen
        }
        if mode == .timed { try await Task.sleep(for: .seconds(5)) }
        let configuration = configuration(for: filter, region: region, cursor: mode != .window && cursor)
        return try await capturePickerFrame(filter: filter, configuration: configuration)
    }

    private static func capturePickerFrame(
        filter: SCContentFilter, configuration: SCStreamConfiguration
    ) async throws -> CGImage {
        let receiver = FirstCaptureFrame()
        let stream = SCStream(filter: filter, configuration: configuration, delegate: receiver)
        try stream.addStreamOutput(receiver, type: .screen, sampleHandlerQueue: receiver.queue)
        try await stream.startCapture()

        receiver.queue.asyncAfter(deadline: .now() + .seconds(5)) {
            receiver.finish(throwing: CaptureFailure.noFrame)
        }
        do {
            let frame = try await receiver.value()
            try await stream.stopCapture()
            return frame
        } catch {
            try? await stream.stopCapture()
            throw error
        }
    }
}

final class FirstCaptureFrame: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "com.framecapture.first-frame")
    private let context = CIContext()
    private let frames = AsyncThrowingStream<CGImage, Error>.makeStream(bufferingPolicy: .bufferingOldest(1))

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, buffer.isValid,
              let metadata = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false)
                  as? [[SCStreamFrameInfo: Any]],
              let status = metadata.first?[.status] as? Int,
              SCFrameStatus(rawValue: status) == .complete,
              let pixelBuffer = buffer.imageBuffer else { return }
        let image = CIImage(cvPixelBuffer: pixelBuffer)
        if let frame = context.createCGImage(image, from: image.extent) {
            accept(frame)
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: any Error) {
        finish(throwing: error)
    }

    func accept(_ image: CGImage) {
        frames.continuation.yield(image)
        frames.continuation.finish()
    }

    func finish(throwing error: any Error) {
        frames.continuation.finish(throwing: error)
    }

    func value() async throws -> CGImage {
        var iterator = frames.stream.makeAsyncIterator()
        guard let frame = try await iterator.next() else { throw CaptureFailure.noFrame }
        return frame
    }
}

@MainActor
private final class CaptureSourcePicker: NSObject, SCContentSharingPickerObserver {
    private var continuation: CheckedContinuation<SCContentFilter?, Error>?

    func choose(_ mode: CaptureMode) async throws -> SCContentFilter? {
        let picker = SCContentSharingPicker.shared
        let style: SCShareableContentStyle = mode == .window ? .window : .display
        var configuration = SCContentSharingPickerConfiguration()
        configuration.allowedPickerModes = mode == .window ? [.singleWindow] : [.singleDisplay]
        if let identifier = Bundle.main.bundleIdentifier {
            configuration.excludedBundleIDs = [identifier]
        }
        picker.defaultConfiguration = configuration

        picker.add(self)
        picker.isActive = true
        defer {
            picker.remove(self)
        }
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            picker.present(using: style)
        }
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor in finish(.success(nil)) }
    }

    nonisolated func contentSharingPicker(
        _ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?
    ) {
        Task { @MainActor in finish(.success(filter)) }
    }

    nonisolated func contentSharingPickerStartDidFailWithError(_ error: any Error) {
        Task { @MainActor in finish(.failure(error)) }
    }

    private func finish(_ result: sending Result<SCContentFilter?, Error>) {
        let pending = continuation
        continuation = nil
        pending?.resume(with: result)
    }
}

enum CaptureFailure: LocalizedError, Equatable {
    case noDisplay, noFrame, missingOutput(Int32), invalidPNG

    var errorDescription: String? {
        switch self {
        case .noDisplay: "macOS did not make a display available for capture."
        case .noFrame: "No image arrived from the selected window or display. Keep it visible and try again."
        case .missingOutput(let code): "macOS did not create a recording (exit \(code)). Check screen recording permissions and try again."
        case .invalidPNG: "FrameCapture could not encode the screenshot as PNG."
        }
    }
}

private final class RegionWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

private final class RegionSelector: NSView {
    private var start: CGPoint?
    private var selection: CGRect?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    static func select(on screen: NSScreen) -> CGRect? {
        let panel = RegionWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .screenSaver
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let view = RegionSelector(frame: CGRect(origin: .zero, size: screen.frame.size))
        panel.contentView = view
        panel.makeFirstResponder(view)
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        NSCursor.crosshair.push()
        defer {
            NSCursor.pop()
            panel.close()
        }
        NSApp.runModal(for: panel)
        return view.selection
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.30).setFill()
        bounds.fill()
        guard let selection else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.compositingOperation = .copy
        NSColor.clear.setFill()
        selection.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor.white.setStroke()
        NSBezierPath(rect: selection.insetBy(dx: 0.5, dy: 0.5)).stroke()
    }

    override func mouseDown(with event: NSEvent) { start = point(of: event) }

    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        let p = point(of: event)
        selection = CGRect(x: min(p.x, start.x), y: min(p.y, start.y),
                           width: abs(p.x - start.x), height: abs(p.y - start.y)).integral.intersection(bounds)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        mouseDragged(with: event)
        if let selection, selection.width < 2 || selection.height < 2 { self.selection = nil }
        NSApp.stopModal()
    }

    override func cancelOperation(_ sender: Any?) {
        selection = nil
        NSApp.stopModal()
    }

    private func point(of event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }
}
