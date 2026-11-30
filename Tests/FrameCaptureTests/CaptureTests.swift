import AppKit
import CoreGraphics
import Foundation
import Testing
@testable import FrameCapture

@Test func captureModeArguments() {
    #expect(CaptureMode.area.arguments(cursor: true, microphone: true, systemAudio: true) == ["-i", "-s"])
    #expect(CaptureMode.window.arguments(cursor: false, microphone: false, systemAudio: false) == ["-i", "-w"])
    #expect(CaptureMode.display.arguments(cursor: true, microphone: false, systemAudio: false) == ["-m", "-C"])
    #expect(CaptureMode.timed.arguments(cursor: false, microphone: false, systemAudio: false) == ["-m", "-T", "5"])
    #expect(CaptureMode.recording.arguments(cursor: false, microphone: true, systemAudio: true) == ["-i", "-Jvideo", "-g", "-A"])
}

@Test func libraryOnlyShowsCompletedCaptures() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let library = CaptureLibrary(directory: directory)
    defer { try? FileManager.default.removeItem(at: directory) }
    #expect(try library.contents().isEmpty)
    let output = library.temporaryOutput(for: .recording)
    try Data([1, 2, 3]).write(to: output)
    #expect(try library.contents().isEmpty)
    let saved = try library.save(output)
    #expect(saved.isVideo)
    #expect(try library.contents() == [saved])
    #expect(try Data(contentsOf: saved.url) == Data([1, 2, 3]))
}

@Test func cloudClientRestrictsShareLinksToItsWorker() throws {
    #expect(CloudClient.origin("http://share.example") == nil)
    #expect(CloudClient.origin("https://share.example/?untrusted") == nil)
    #expect(CloudClient.origin("https://user@share.example") == nil)
    let client = try CloudClient(database: "https://db.example", publishableKey: "public", worker: "https://share.example")
    let id = UUID().uuidString.lowercased()
    #expect(client.owns(URL(string: "https://share.example/s/" + id)!))
    #expect(!client.owns(URL(string: "https://other.example/s/" + id)!))
    #expect(!client.owns(URL(string: "https://share.example/s/" + id + "/media")!))
}

@Test func redactionExportsOpaquePixels() throws {
    let context = try #require(CGContext(
        data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
    let original = try #require(context.makeImage())
    let redaction = ImageMark(kind: .redact, start: .zero, end: CGPoint(x: 0.5, y: 0.5))
    let output = try MarkupRenderer.render(original, marks: [redaction])
    let data = try #require(output.dataProvider?.data) as Data
    #expect(Array(data[0..<4]) == [0, 0, 0, 255])
    #expect(Array(data[16..<20]) == [255, 255, 255, 255])
    #expect(Array(data[(output.bytesPerRow * 7)..<(output.bytesPerRow * 7 + 4)]) == [255, 255, 255, 255])
}

@Test func capturePixelBoundsRespectDisplayScale() {
    #expect(StillCapture.pixelSize(for: CGSize(width: 1440, height: 900), scale: 2) == CGSize(width: 2880, height: 1800))
    #expect(StillCapture.pixelSize(for: CGSize(width: 321, height: 101), scale: 1) == CGSize(width: 321, height: 101))
}

@Test func scopedCaptureFinishesWithOneFrame() async throws {
    let context = try #require(CGContext(
        data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    let fixture = try #require(context.makeImage())
    let receiver = FirstCaptureFrame()
    receiver.accept(fixture)
    receiver.finish(throwing: CaptureFailure.noFrame)
    let image = try await receiver.value()
    #expect(image.width == 2)
    let timedOut = FirstCaptureFrame()
    timedOut.finish(throwing: CaptureFailure.noFrame)
    await #expect(throws: CaptureFailure.noFrame) { try await timedOut.value() }
}

@Test func originalImageZoomUsesBackingPixels() {
    let image = ImageZoom(pixels: CGSize(width: 3840, height: 2160), backingScale: 2)
    #expect(image.size(at: 1) == CGSize(width: 1920, height: 1080))
    #expect(image.size(at: 2) == CGSize(width: 3840, height: 2160))
    #expect(image.fittedScale(in: CGSize(width: 960, height: 540)) == 0.5)
    #expect(image.fittedScale(in: CGSize(width: 2560, height: 1440)) == 1)
}

@Test func markupTextRendersGlyphsAtOriginalSize() throws {
    let context = try #require(CGContext(
        data: nil, width: 640, height: 320, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.setFillColor(CGColor(gray: 0.5, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 640, height: 320))
    let input = try #require(context.makeImage())
    let point = CGPoint(x: 0.25, y: 0.25)
    let mark = ImageMark(kind: .text, start: point, end: point, text: "FrameCapture")
    let output = try MarkupRenderer.render(input, marks: [mark])
    #expect(output.width == 640)
    #expect(output.height == 320)

    let data = try #require(output.dataProvider?.data) as Data
    let purple = [UInt8(64), 51, 130, 255]
    let white = [UInt8(255), 255, 255, 255]
    var colors: Set<[UInt8]> = []
    for y in 80..<111 {
        for x in 160..<300 {
            let offset = y * output.bytesPerRow + x * 4
            colors.insert(Array(data[offset..<offset + 4]))
        }
    }
    #expect(colors.contains(purple))
    #expect(colors.contains(white))
}

@MainActor @Test func textMarkupUndoRevertsMovesEditsAndInsertion() throws {
    let session = MarkupSession()
    let pixels = CGSize(width: 1024, height: 512)
    let point = CGPoint(x: 0.2, y: 0.3)
    session.addOrSelectText(at: point, pixels: pixels)
    session.text = "First label"
    session.finishText()
    #expect(session.marks.map(\.text) == ["First label"])

    session.addOrSelectText(at: point, pixels: pixels)
    session.text = "Edited label"
    session.finishText(keepSelected: true)
    let destination = CGPoint(x: 0.55, y: 0.6)
    session.moveText(to: destination)
    session.finishText(keepSelected: true)
    #expect(try #require(session.marks.first).start == destination)

    session.undo()
    #expect(try #require(session.marks.first).start == point)
    #expect(try #require(session.marks.first).text == "Edited label")
    session.undo()
    #expect(try #require(session.marks.first).text == "First label")
    session.undo()
    #expect(session.marks.isEmpty)
}

@MainActor @Test func markupTextSizeAndColorReachExport() throws {
    let session = MarkupSession()
    let pixels = CGSize(width: 640, height: 320)
    let point = CGPoint(x: 0.25, y: 0.25)
    session.addOrSelectText(at: point, pixels: pixels)
    session.text = "Resize me"
    session.finishText(keepSelected: true)
    let original = try #require(session.marks.first)
    session.textSize = 40
    let red = MarkupTextColor(red: 1, green: 0, blue: 0)
    session.textColor = red.color
    session.finishText()
    let styled = try #require(session.marks.first)
    #expect(styled.textSize == 40)
    #expect(styled.textColor == red)
    #expect(MarkupRenderer.textBounds(for: styled, size: pixels).height >
            MarkupRenderer.textBounds(for: original, size: pixels).height)

    let context = try #require(CGContext(
        data: nil, width: 640, height: 320, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    let source = try #require(context.makeImage())
    let output = try MarkupRenderer.render(source, marks: [styled])
    let bytes = try #require(output.dataProvider?.data) as Data
    var redPixelCount = 0
    for y in 80..<140 {
        for x in 165..<450 {
            let offset = y * output.bytesPerRow + x * 4
            if bytes[offset] == 255 && bytes[offset + 1] == 0 && bytes[offset + 2] == 0 && bytes[offset + 3] == 255 {
                redPixelCount += 1
            }
        }
    }
    #expect(redPixelCount > 100)
    session.undo()
    #expect(session.marks == [original])
}

@MainActor @Test func markupFontAndTransparentBackgroundReachExport() throws {
    let session = MarkupSession()
    let pixels = CGSize(width: 640, height: 320)
    let point = CGPoint(x: 0.25, y: 0.25)
    session.addOrSelectText(at: point, pixels: pixels)
    session.text = "Wide text"
    session.textSize = 40
    session.finishText(keepSelected: true)
    let original = try #require(session.marks.first)
    session.textFont = MarkupTextFont(name: "Menlo", postScriptName: "Menlo-Regular")
    session.textBackground = false
    session.finishText()

    let changed = try #require(session.marks.first)
    #expect(changed.textFont.postScriptName == "Menlo-Regular")
    #expect(!changed.textBackground)
    var sameStyleDefaultFont = changed
    sameStyleDefaultFont.textFont = .standard
    #expect(MarkupRenderer.textBounds(for: changed, size: pixels).width !=
            MarkupRenderer.textBounds(for: sameStyleDefaultFont, size: pixels).width)

    let context = try #require(CGContext(
        data: nil, width: 640, height: 320, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    let originalImage = try #require(context.makeImage())
    let output = try MarkupRenderer.render(originalImage, marks: [changed])
    let bytes = try #require(output.dataProvider?.data) as Data
    var opaquePixels = 0
    for i in stride(from: 0, to: bytes.count, by: 4) where bytes[i + 3] == 255 {
        #expect(bytes[i] == 255 && bytes[i + 1] == 255 && bytes[i + 2] == 255)
        opaquePixels += 1
    }
    #expect(opaquePixels > 100)
    let corner = 80 * output.bytesPerRow + 160 * 4
    #expect(bytes[corner + 3] == 0)
    session.undo()
    #expect(session.marks == [original])
}

@Test func captureShortcutsMatchRequestedKeys() {
    #expect(CaptureShortcut.allCases.map(\.label) == ["⌘⇧2", "⌘⇧3", "⌘⇧4"])
    #expect(CaptureShortcut.allCases.map(\.mode) == [.text, .display, .area])
    #expect(Set(CaptureShortcut.allCases.map(\.keyCode)).count == 3)
}

@MainActor @Test func clipboardPreservesOriginalPNGAndRecognizedText() async throws {
    let context = try #require(CGContext(
        data: nil, width: 640, height: 320, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    let base = try #require(context.makeImage())
    let anchor = CGPoint(x: 0.15, y: 0.4)
    let mark = ImageMark(kind: .text, start: anchor, end: anchor, text: "FRAMECAPTURE OCR", textSize: 42)
    let image = try MarkupRenderer.render(base, marks: [mark])
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
    defer { try? FileManager.default.removeItem(at: file) }
    try CaptureLibrary.writePNG(image, to: file)
    let clipboard = NSPasteboard.withUniqueName()
    defer { clipboard.releaseGlobally() }
    try CaptureClipboard.copyImage(at: file, to: clipboard)
    #expect(clipboard.data(forType: .png) == (try Data(contentsOf: file)))
    #expect(clipboard.data(forType: .tiff) != nil)
    let text = try await ScreenCapture.recognizeText(in: image)
    #expect(text.contains("FRAMECAPTURE OCR"))
    try CaptureClipboard.copyText(text, to: clipboard)
    #expect(clipboard.string(forType: .string) == text)
    #expect(clipboard.data(forType: .png) == nil)
}

@Test func shortcutCapturesRequirePersistentScreenRecordingAccess() {
    for shortcut in CaptureShortcut.allCases {
        #expect(shortcut.mode.needsScreenRecordingAccess)
    }
    #expect(CaptureMode.timed.needsScreenRecordingAccess)
    #expect(CaptureMode.recording.needsScreenRecordingAccess)
    #expect(!CaptureMode.window.needsScreenRecordingAccess)
}

@Test func regionCropKeepsSnapshotColorsAndBackingPixels() throws {
    let context = try #require(CGContext(
        data: nil, width: 16, height: 12, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.setFillColor(NSColor.blue.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: 16, height: 12))
    context.setFillColor(NSColor.red.cgColor)
    context.fill(CGRect(x: 4, y: 8, width: 6, height: 4))
    let snapshot = try #require(context.makeImage())
    let region = try #require(StillCapture.crop(snapshot, to: CGRect(x: 2, y: 0, width: 3, height: 2),
                                                 displaySize: CGSize(width: 8, height: 6)))
    #expect(region.width == 6)
    #expect(region.height == 4)
    let pixel = try #require(NSBitmapImageRep(cgImage: region).colorAt(x: 2, y: 2)?.usingColorSpace(.deviceRGB))
    #expect(pixel.redComponent > 0.99)
    #expect(pixel.blueComponent < 0.01)
}

@Test func textCaptureFeedbackDistinguishesThreeOutcomes() {
    #expect(TextCaptureResult.copied.emoji == "👍")
    #expect(TextCaptureResult.failed.emoji == "👎")
    #expect(TextCaptureResult.canceled.emoji == "❌")
}

@Test func screenshotShortcutsRevealTheLibraryAndTextCaptureDoesNot() {
    #expect(CaptureShortcut.display.revealsScreenshot)
    #expect(CaptureShortcut.area.revealsScreenshot)
    #expect(!CaptureShortcut.text.revealsScreenshot)
}

@Test @MainActor func connectedCommentsFollowEditsAndUndoInOneStep() throws {
    let session = MarkupSession()
    let pixels = CGSize(width: 1000, height: 700)
    let box = ImageMark(kind: .rectangle, start: CGPoint(x: 0.3, y: 0.3), end: CGPoint(x: 0.55, y: 0.6))
    session.add(box)
    session.connect(.text, to: box, side: .right, at: CGPoint(x: 0.76, y: 0.48), pixels: pixels)
    #expect(session.finishedMarks == [box])
    session.text = "Check this value"
    let oldMark = try #require(session.finishedMarks.last)
    let oldPath = try #require(MarkupRenderer.connectorPath(for: oldMark, size: pixels))
    session.moveText(to: CGPoint(x: 0.7, y: 0.2))
    session.finishText()
    let newMark = try #require(session.marks.last)
    #expect(newMark.connectorStart == oldMark.connectorStart)
    let newPath = try #require(MarkupRenderer.connectorPath(for: newMark, size: pixels))
    #expect(oldPath.boundingBoxOfPath != newPath.boundingBoxOfPath)
    session.undo()
    #expect(session.marks == [box])
}

@Test func connectedBoxesFitAndRenderArrowsFromAllFourEdges() throws {
    let size = CGSize(width: 1000, height: 700)
    let box = ImageMark(kind: .rectangle, start: CGPoint(x: 0.4, y: 0.4), end: CGPoint(x: 0.6, y: 0.6))
    for side in BoxSide.allCases {
        let toward = side.direction
        let next = side.connectedMark(.rectangle, from: box,
                                      at: CGPoint(x: 0.5 + toward.x * 0.3, y: 0.5 + toward.y * 0.3))
        #expect(next.connectorStart == side.midpoint(of: box.rect(in: CGSize(width: 1, height: 1))))
        let bounds = next.rect(in: size)
        #expect(CGRect(origin: .zero, size: size).contains(bounds))
        let arrow = try #require(MarkupRenderer.connectorPath(for: next, size: size))
        #expect(arrow.boundingBoxOfPath.width > 0)
        #expect(arrow.boundingBoxOfPath.height > 0)
    }
}

@Test func sidebarHintsMatchTheRegisteredCaptureShortcuts() {
    #expect(CaptureShortcut.forMode(.text)?.label == "⌘⇧2")
    #expect(CaptureShortcut.forMode(.display)?.label == "⌘⇧3")
    #expect(CaptureShortcut.forMode(.area)?.label == "⌘⇧4")
    #expect(CaptureShortcut.forMode(.window) == nil)
    #expect(CaptureShortcut.forMode(.timed) == nil)
    #expect(CaptureShortcut.forMode(.recording) == nil)
}

@Test func captureDestinationsKeepTheLibraryAndSaveReadableText() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let library = CaptureLibrary(directory: root.appendingPathComponent("Library"))
    let folder = root.appendingPathComponent("Selected")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: library.directory, withIntermediateDirectories: true)
    let temporary = library.temporaryOutput(for: .area)
    let bytes = Data([1, 2, 3])
    try bytes.write(to: temporary)
    let capture = try library.save(temporary)
    try library.copyScreenshot(capture, to: library.directory)
    try library.copyScreenshot(capture, to: folder)
    #expect(try Data(contentsOf: capture.url) == bytes)
    #expect(try Data(contentsOf: folder.appendingPathComponent(capture.url.lastPathComponent)) == bytes)
    #expect(throws: (any Error).self) { try library.copyScreenshot(capture, to: folder) }
    try library.saveText("Design review ✓", to: folder)
    let text = try #require(FileManager.default.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: nil
    ).first { $0.pathExtension == "txt" })
    #expect(try String(contentsOf: text, encoding: .utf8) == "Design review ✓")
    try library.saveText("Local text", to: library.directory)
    #expect(try library.contents() == [capture])
}

@Test func fullScreenshotIncludesFrameCaptureOnlyWhenItIsFrontmost() {
    #expect(CaptureMode.display.includesFrameCapture(whenFrontmost: true))
    #expect(!CaptureMode.display.includesFrameCapture(whenFrontmost: false))
    for mode in CaptureMode.allCases where mode != .display {
        #expect(!mode.includesFrameCapture(whenFrontmost: true))
    }
}

@Test @MainActor func markupDragUsesCanvasScaleAndUpdatesConnectedArrowsInOneUndo() throws {
    let session = MarkupSession()
    let pixels = CGSize(width: 1600, height: 1000)
    let canvas = CGSize(width: 800, height: 500)
    let box = ImageMark(kind: .rectangle, start: CGPoint(x: 0.1, y: 0.2), end: CGPoint(x: 0.3, y: 0.4))
    session.add(box)
    session.connect(.text, to: box, side: .right, at: CGPoint(x: 0.76, y: 0.48), pixels: pixels)
    session.text = "Check this"
    session.finishText()
    let initial = session.marks
    #expect(session.mark(at: CGPoint(x: 160, y: 150), canvas: canvas, pixels: pixels)?.id == box.id)

    let moved = box.moved(by: CGSize(width: 80, height: 50), canvas: canvas, pixels: pixels)
    let preview = session.preview(replacing: moved)
    #expect(session.marks == initial)
    #expect(preview[1].connectorStart == BoxSide.right.midpoint(of: moved.rect(in: CGSize(width: 1, height: 1))))
    session.replace(moved)
    #expect(session.marks == preview)
    #expect(abs(session.marks[0].start.x - 0.2) < 0.0001)
    #expect(abs(session.marks[0].start.y - 0.3) < 0.0001)
    #expect(session.marks[1].start == initial[1].start)
    session.undo()
    #expect(session.marks == initial)
}

@Test @MainActor func markupSelectsTopmostTextAndClampsDraggingToImageEdges() throws {
    let session = MarkupSession()
    let pixels = CGSize(width: 1200, height: 800)
    let canvas = CGSize(width: 600, height: 400)
    let box = ImageMark(kind: .rectangle, start: CGPoint(x: 0.1, y: 0.1), end: CGPoint(x: 0.8, y: 0.8))
    let text = ImageMark(kind: .text, start: CGPoint(x: 0.2, y: 0.2), end: CGPoint(x: 0.2, y: 0.2),
                         text: "Drag me")
    session.add(box)
    session.add(text)
    let hit = try #require(session.mark(at: CGPoint(x: 125, y: 85), canvas: canvas, pixels: pixels))
    #expect(hit.id == text.id)
    let moved = hit.moved(by: CGSize(width: 900, height: 900), canvas: canvas, pixels: pixels)
    session.replace(moved)
    let bounds = MarkupRenderer.textBounds(for: moved, size: pixels)
    #expect(abs(bounds.maxX - pixels.width) < 0.0001)
    #expect(abs(bounds.maxY - pixels.height) < 0.0001)
    #expect(session.marks.count == 2)
    session.undo()
    #expect(session.marks == [box, text])
}

@Test @MainActor func markupArrowHitTestingFollowsTheShaftAndResizeKeepsOppositeCorner() throws {
    let session = MarkupSession()
    let canvas = CGSize(width: 500, height: 400)
    let arrow = ImageMark(kind: .arrow, start: CGPoint(x: 0.2, y: 0.25), end: CGPoint(x: 0.8, y: 0.75))
    session.add(arrow)
    #expect(session.mark(at: CGPoint(x: 250, y: 200), canvas: canvas, pixels: canvas)?.id == arrow.id)
    #expect(session.mark(at: CGPoint(x: 110, y: 290), canvas: canvas, pixels: canvas) == nil)
    let resized = MarkupHandle.start.resized(arrow, to: CGPoint(x: 0.1, y: 0.1))
    #expect(resized.id == arrow.id)
    #expect(resized.start == CGPoint(x: 0.1, y: 0.1))
    #expect(resized.end == arrow.end)
}

@Test @MainActor func selectedMarkupEdgesResizeOneAxisAndKeepConnections() throws {
    let canvas = CGSize(width: 500, height: 400)
    let session = MarkupSession()
    let box = ImageMark(kind: .rectangle, start: CGPoint(x: 0.2, y: 0.25), end: CGPoint(x: 0.6, y: 0.75))
    session.add(box)
    session.connect(.rectangle, to: box, side: .right, at: CGPoint(x: 0.85, y: 0.5), pixels: canvas)
    let original = session.marks
    let cases: [(MarkupHandle, CGPoint, CGRect)] = [
        (.top, CGPoint(x: 170, y: 100), CGRect(x: 100, y: 50, width: 200, height: 250)),
        (.right, CGPoint(x: 300, y: 150), CGRect(x: 100, y: 100, width: 250, height: 200)),
        (.bottom, CGPoint(x: 180, y: 300), CGRect(x: 100, y: 100, width: 200, height: 250)),
        (.left, CGPoint(x: 100, y: 150), CGRect(x: 50, y: 100, width: 250, height: 200))
    ]
    for (handle, location, expected) in cases {
        #expect(box.resizeHandle(at: location, in: canvas) == handle)
        let point = CGPoint(x: handle == .left ? 0.1 : 0.7, y: handle == .top ? 0.125 : 0.875)
        let updated = handle.resized(box, to: point)
        #expect(updated.rect(in: canvas) == expected)
        session.replace(updated)
        #expect(session.marks[1].connectorStart == BoxSide.right.midpoint(of: updated.rect(in: CGSize(width: 1, height: 1))))
        #expect(session.marks[1].start == original[1].start)
        session.undo()
        #expect(session.marks == original)
    }
    #expect(box.resizeHandle(at: CGPoint(x: 100, y: 100), in: canvas) == .topLeft)
    #expect(box.resizeHandle(at: CGPoint(x: 200, y: 180), in: canvas) == nil)
    let blocked = MarkupHandle.left.resized(box, to: CGPoint(x: 1, y: 0.25),
                                           minimum: CGSize(width: 0.02, height: 0.02))
    #expect(blocked.start.x == 0.58)
    #expect(blocked.end == box.end)
}

@Test @MainActor func droppedConnectionCopiesTheBoxAndExportsACurve() throws {
    let session = MarkupSession()
    let pixels = CGSize(width: 1200, height: 800)
    let box = ImageMark(kind: .rectangle, start: CGPoint(x: 0.15, y: 0.2), end: CGPoint(x: 0.35, y: 0.45))
    let drop = CGPoint(x: 0.55, y: 0.36)
    session.add(box)
    session.connect(.rectangle, to: box, side: .right, at: drop, pixels: pixels)
    let child = try #require(session.marks.last)
    #expect(abs(child.rect(in: pixels).width - box.rect(in: pixels).width) < 0.001)
    #expect(abs(child.rect(in: pixels).height - box.rect(in: pixels).height) < 0.001)
    #expect(abs(child.rect(in: pixels).minX - drop.x * pixels.width) < 0.001)
    #expect(abs(child.rect(in: pixels).midY - drop.y * pixels.height) < 0.001)
    let path = try #require(MarkupRenderer.connectorPath(for: child, size: pixels))
    var curves = 0
    path.applyWithBlock { if $0.pointee.type == .addCurveToPoint { curves += 1 } }
    #expect(curves == 1)
    session.undo()
    #expect(session.marks == [box])
}

@Test @MainActor func droppedTextCommentStartsTransparentAndStaysEditable() throws {
    let session = MarkupSession()
    let pixels = CGSize(width: 1200, height: 800)
    let box = ImageMark(kind: .rectangle, start: CGPoint(x: 0.15, y: 0.2), end: CGPoint(x: 0.35, y: 0.45))
    let drop = CGPoint(x: 0.55, y: 0.36)
    session.add(box)
    session.connect(.text, to: box, side: .right, at: drop, pixels: pixels)
    #expect(!session.textBackground)
    #expect(session.draft?.mark.start == drop)
    #expect(session.selectedID == session.draft?.mark.id)
    session.text = "Review this"
    session.textBackground = true
    let previewed = try #require(session.finishedMarks.last)
    #expect(previewed.connectorSource == box.id)
    #expect(previewed.text == "Review this")
    #expect(previewed.start == drop)
    session.finishText()
    let comment = try #require(session.marks.last)
    #expect(comment.textBackground)
    #expect(comment.text == "Review this")
    #expect(comment.connectorSource == box.id)
}

@Test func markupSideHandlesUseDirectionalCursors() {
    #expect(MarkupHandle.left.cursor === NSCursor.resizeLeftRight)
    #expect(MarkupHandle.right.cursor === NSCursor.resizeLeftRight)
    #expect(MarkupHandle.top.cursor === NSCursor.resizeUpDown)
    #expect(MarkupHandle.bottom.cursor === NSCursor.resizeUpDown)
}


@MainActor @Test func regionSelectionCanRetryAfterWindowCloses() async throws {
    _ = NSApplication.shared
    let rect = CGRect(x: 40, y: 40, width: 100, height: 100)
    func makeWindow() -> RegionWindow {
        let window = RegionWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        return window
    }

    let interrupted = makeWindow()
    let closeWindow = Task { @MainActor in interrupted.close() }
    #expect(await interrupted.selectRegion() == nil)
    await closeWindow.value
    #expect(!interrupted.isVisible)

    let retry = makeWindow()
    let chosen = CGRect(x: 4, y: 6, width: 60, height: 40)
    let finish = Task { @MainActor in retry.finishSelection(chosen) }
    #expect(await retry.selectRegion() == chosen)
    await finish.value
    #expect(!retry.isVisible)
}


@MainActor @Test func escapeCancelsRegionSelectionBeforeAnotherAttempt() async throws {
    _ = NSApplication.shared
    let frame = CGRect(x: 40, y: 40, width: 100, height: 100)
    let region = CGRect(x: 4, y: 6, width: 60, height: 40)
    for cancel in [true, false] {
        let window = RegionWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let escape = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "\u{1B}",
            charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53
        ))
        let input = Task { @MainActor in
            if cancel { window.sendEvent(escape) }
            // A later mouse-up must not override the cancellation.
            window.finishSelection(region)
        }
        #expect(await window.selectRegion() == (cancel ? nil : region))
        await input.value
        #expect(!window.isVisible)
    }
}
