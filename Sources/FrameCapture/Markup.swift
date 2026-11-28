import AppKit
import CoreText
import SwiftUI

enum MarkKind: String, CaseIterable, Identifiable {
    case line = "Line", rectangle = "Box", redact = "Redact", text = "Text"
    var id: Self { self }
}

struct MarkupTextColor: Equatable {
    let red: CGFloat
    let green: CGFloat
    let blue: CGFloat

    static let white = Self(red: 1, green: 1, blue: 1)
    static let purple = Self(red: 64 / 255, green: 51 / 255, blue: 130 / 255)
    static let black = Self(red: 0, green: 0, blue: 0)

    var cgColor: CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: 1) }
    var color: Color { Color(cgColor: cgColor) }

    var background: Self {
        let purple = Self.purple.luminance
        let contrast = (max(luminance, purple) + 0.05) / (min(luminance, purple) + 0.05)
        return contrast >= 4.5 ? .purple : luminance > 0.179 ? .black : .white
    }

    private var luminance: CGFloat {
        func linear(_ channel: CGFloat) -> CGFloat {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

struct MarkupTextFont: Equatable {
    let name: String
    let postScriptName: String

    static let standard = Self(name: "Helvetica Bold", postScriptName: "Helvetica-Bold")
}

struct ImageMark: Equatable {
    let kind: MarkKind
    var start: CGPoint
    let end: CGPoint
    var text = ""
    var textSize: Int? = nil
    var textColor = MarkupTextColor.white
    var textFont = MarkupTextFont.standard
    var textBackground = true
    var connectorStart: CGPoint? = nil

    func points(in size: CGSize) -> (CGPoint, CGPoint) {
        (CGPoint(x: start.x * size.width, y: start.y * size.height),
         CGPoint(x: end.x * size.width, y: end.y * size.height))
    }

    func path(in size: CGSize) -> Path {
        let (a, b) = points(in: size)
        if kind == .line {
            return Path { path in
                path.move(to: a)
                path.addLine(to: b)
            }
        }
        return Path(rect(in: size))
    }

    func rect(in size: CGSize) -> CGRect {
        let (a, b) = points(in: size)
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }
}

enum MarkupRenderer {
    static func render(_ original: CGImage, marks: [ImageMark]) throws -> CGImage {
        let size = CGSize(width: original.width, height: original.height)
        guard let context = CGContext(
            data: nil, width: original.width, height: original.height, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw CocoaError(.fileWriteUnknown) }

        context.draw(original, in: CGRect(origin: .zero, size: size))
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        draw(marks, in: context, size: size)
        guard let image = context.makeImage() else { throw CocoaError(.fileWriteUnknown) }
        return image
    }

    private static let strokeColor = CGColor(red: 0.97, green: 0.32, blue: 0.12, alpha: 1)

    static func connectorPath(for mark: ImageMark, size: CGSize) -> CGPath? {
        guard let origin = mark.connectorStart else { return nil }
        let start = CGPoint(x: origin.x * size.width, y: origin.y * size.height)
        let bounds = mark.kind == .text ? textBounds(for: mark, size: size) : mark.rect(in: size)
        let dx = bounds.midX - start.x
        let dy = bounds.midY - start.y
        let length = hypot(dx, dy)
        guard length > 0, !bounds.contains(start) else { return nil }

        let edge = min(bounds.width / 2 / abs(dx), bounds.height / 2 / abs(dy))
        let tip = CGPoint(x: bounds.midX - dx * edge, y: bounds.midY - dy * edge)
        let shaft = hypot(tip.x - start.x, tip.y - start.y)
        guard shaft > 1 else { return nil }
        let head = min(shaft * 0.5, max(9, size.width * 0.015))
        let unit = CGPoint(x: dx / length, y: dy / length)
        let base = CGPoint(x: tip.x - unit.x * head, y: tip.y - unit.y * head)
        let halfWidth = head * 0.48
        let path = CGMutablePath()
        path.move(to: start)
        path.addLine(to: tip)
        path.move(to: CGPoint(x: base.x - unit.y * halfWidth, y: base.y + unit.x * halfWidth))
        path.addLine(to: tip)
        path.addLine(to: CGPoint(x: base.x + unit.y * halfWidth, y: base.y - unit.x * halfWidth))
        return path
    }

    static func drawConnector(_ mark: ImageMark, in context: CGContext, size: CGSize) {
        guard let path = connectorPath(for: mark, size: size) else { return }
        context.saveGState()
        context.setStrokeColor(strokeColor)
        context.setLineWidth(max(2, size.width * 0.004))
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.addPath(path)
        context.strokePath()
        context.restoreGState()
    }

    static func draw(_ marks: [ImageMark], in context: CGContext, size: CGSize) {
        for mark in marks {
            drawConnector(mark, in: context, size: size)
            context.saveGState()
            switch mark.kind {
            case .text:
                let label = label(for: mark, size: size)
                if mark.textBackground {
                    context.setFillColor(mark.textColor.background.cgColor)
                    context.addPath(CGPath(roundedRect: label.rect, cornerWidth: label.padding / 2,
                                           cornerHeight: label.padding / 2, transform: nil))
                    context.fillPath()
                }
                context.translateBy(x: label.rect.minX + label.padding,
                                    y: label.rect.minY + label.padding + label.ascent)
                context.scaleBy(x: 1, y: -1)
                context.textMatrix = .identity
                context.textPosition = .zero
                CTLineDraw(label.line, context)
            case .redact:
                context.setFillColor(CGColor(gray: 0, alpha: 1))
                context.setShouldAntialias(false)
                context.addPath(mark.path(in: size).cgPath)
                context.fillPath()
            case .line, .rectangle:
                context.setStrokeColor(strokeColor)
                context.setLineWidth(max(2, size.width * 0.004))
                context.setLineCap(.round)
                context.addPath(mark.path(in: size).cgPath)
                context.strokePath()
            }
            context.restoreGState()
        }
    }

    static func textBounds(for mark: ImageMark, size: CGSize) -> CGRect {
        label(for: mark, size: size).rect
    }

    static func defaultTextSize(for size: CGSize) -> Int {
        max(1, Int(min(size.height / 3, max(18, size.width * 0.027)).rounded()))
    }

    private static func label(
        for mark: ImageMark, size: CGSize
    ) -> (line: CTLine, rect: CGRect, padding: CGFloat, ascent: CGFloat) {
        let fontSize = CGFloat(mark.textSize ?? defaultTextSize(for: size))
        let padding = mark.textBackground ? max(1, fontSize / 3) : 0
        let font = CTFontCreateWithName(mark.textFont.postScriptName as CFString, fontSize, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): mark.textColor.cgColor
        ]
        let text = mark.text.isEmpty ? "Text" : mark.text
        let fullLine = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        let ellipsis = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: attributes))
        let maxWidth = max(1, size.width - padding * 2)
        let line = CTLineCreateTruncatedLine(fullLine, maxWidth, .end, ellipsis) ?? fullLine
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        let width = min(size.width, CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, nil)) + 2 * padding)
        let height = min(size.height, ascent + descent + 2 * padding)
        let origin = mark.points(in: size).0
        let rect = CGRect(x: min(origin.x, size.width - width), y: min(origin.y, size.height - height),
                          width: width, height: height)
        return (line, rect, padding, ascent)
    }
}

enum BoxSide: String, CaseIterable {
    case top, right, bottom, left

    func midpoint(of box: CGRect) -> CGPoint {
        switch self {
        case .top: CGPoint(x: box.midX, y: box.minY)
        case .right: CGPoint(x: box.maxX, y: box.midY)
        case .bottom: CGPoint(x: box.midX, y: box.maxY)
        case .left: CGPoint(x: box.minX, y: box.midY)
        }
    }

    func connectedMark(_ kind: MarkKind, from box: ImageMark) -> ImageMark {
        let rect = box.rect(in: CGSize(width: 1, height: 1))
        let anchor = midpoint(of: rect)
        let width: CGFloat = kind == .text ? 0.18 : 0.14
        let height: CGFloat = kind == .text ? 0.075 : 0.12
        let gap: CGFloat = 0.06
        var x = anchor.x - width / 2
        var y = anchor.y - height / 2
        switch self {
        case .top:
            y = anchor.y >= height + gap ? anchor.y - height - gap : anchor.y + gap
        case .right:
            x = anchor.x + width + gap <= 1 ? anchor.x + gap : anchor.x - width - gap
        case .bottom:
            y = anchor.y + height + gap <= 1 ? anchor.y + gap : anchor.y - height - gap
        case .left:
            x = anchor.x >= width + gap ? anchor.x - width - gap : anchor.x + gap
        }
        let start = CGPoint(x: min(1 - width, max(0, x)), y: min(1 - height, max(0, y)))
        return ImageMark(kind: kind, start: start,
                         end: CGPoint(x: start.x + width, y: start.y + height), connectorStart: anchor)
    }
}

@MainActor @Observable
final class MarkupSession {
    struct TextDraft {
        var mark: ImageMark
        let index: Int?
        let pixels: CGSize
    }

    var kind = MarkKind.rectangle
    private(set) var marks: [ImageMark] = []
    private(set) var draft: TextDraft?
    var failure: String?
    private var history: [[ImageMark]] = []

    var text: String {
        get { draft?.mark.text ?? "" }
        set { draft?.mark.text = newValue }
    }

    var textSize: Int {
        get {
            guard let draft else { return 18 }
            return draft.mark.textSize ?? MarkupRenderer.defaultTextSize(for: draft.pixels)
        }
        set { draft?.mark.textSize = min(256, max(8, newValue)) }
    }

    var textColor: Color {
        get { (draft?.mark.textColor ?? .white).color }
        set {
            guard let color = NSColor(newValue).usingColorSpace(.sRGB) else { return }
            draft?.mark.textColor = MarkupTextColor(red: color.redComponent, green: color.greenComponent,
                                                   blue: color.blueComponent)
        }
    }

    var textFont: MarkupTextFont {
        get { draft?.mark.textFont ?? .standard }
        set { draft?.mark.textFont = newValue }
    }

    var textBackground: Bool {
        get { draft?.mark.textBackground ?? true }
        set { draft?.mark.textBackground = newValue }
    }

    var visibleMarks: [ImageMark] {
        marks.enumerated().filter { $0.offset != draft?.index }.map(\.element)
    }

    var finishedMarks: [ImageMark] {
        guard let draft else { return marks }
        var result = marks
        let isEmpty = draft.mark.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if let index = draft.index {
            if isEmpty {
                result.remove(at: index)
            } else {
                result[index] = draft.mark
            }
        } else if !isEmpty {
            result.append(draft.mark)
        }
        return result
    }

    var canUndo: Bool { !history.isEmpty || draft != nil }

    func addOrSelectText(at point: CGPoint, pixels: CGSize) {
        finishText()
        let location = CGPoint(x: point.x * pixels.width, y: point.y * pixels.height)
        if let index = marks.indices.last(where: {
            marks[$0].kind == .text && MarkupRenderer.textBounds(for: marks[$0], size: pixels).contains(location)
        }) {
            draft = TextDraft(mark: marks[index], index: index, pixels: pixels)
        } else {
            draft = TextDraft(mark: ImageMark(kind: .text, start: point, end: point), index: nil, pixels: pixels)
        }
    }

    func finishText(keepSelected: Bool = false) {
        guard let draft else { return }
        let updated = finishedMarks
        let hasText = !draft.mark.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        self.draft = keepSelected && hasText
            ? TextDraft(mark: draft.mark, index: draft.index ?? marks.count, pixels: draft.pixels)
            : nil
        commit(updated)
    }

    func connect(_ kind: MarkKind, to box: ImageMark, side: BoxSide, pixels: CGSize) {
        finishText()
        let mark = side.connectedMark(kind, from: box)
        if kind == .text {
            self.kind = .text
            draft = TextDraft(mark: mark, index: nil, pixels: pixels)
        } else {
            commit(marks + [mark])
        }
    }

    func moveText(to point: CGPoint) {
        draft?.mark.start = point
    }

    func add(_ mark: ImageMark) {
        finishText()
        commit(marks + [mark])
    }

    func undo() {
        if draft != nil && marks == finishedMarks {
            draft = nil
            if history.isEmpty { return }
        }
        finishText()
        if let previous = history.popLast() {
            marks = previous
        }
    }

    private func commit(_ updated: [ImageMark]) {
        guard updated != marks else { return }
        history.append(marks)
        marks = updated
    }
}

struct InlineMarkupBar: View {
    @Bindable var session: MarkupSession
    let cancel: () -> Void
    let save: () -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                Picker("Markup tool", selection: $session.kind) {
                    ForEach(MarkKind.allCases) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 232)
                if session.kind == .text {
                    if session.draft != nil {
                        HStack(spacing: 4) {
                            TextField("Text size", value: $session.textSize, format: .number)
                                .labelsHidden()
                                .monospacedDigit()
                                .frame(width: 42)
                                .help("Text size in pixels")
                            Text("px").foregroundStyle(CaptureTheme.muted)
                            Stepper("Adjust text size", value: $session.textSize, in: 8...256)
                                .labelsHidden()
                                .accessibilityValue("\(session.textSize) pixels")
                        }
                        MarkupFontControl(selection: $session.textFont)
                        MarkupColorControl(selection: $session.textColor)
                        Toggle("Background", isOn: $session.textBackground)
                            .toggleStyle(.checkbox)
                            .help("Show a background behind the text")
                    } else {
                        Text("Click the screenshot to add or edit text")
                            .foregroundStyle(CaptureTheme.muted)
                    }
                }
                Button("Undo", action: session.undo).disabled(!session.canUndo)
                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                Button("Save Copy", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(session.finishedMarks.isEmpty)
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 8)
        }
        .frame(height: 40)
        .background(CaptureTheme.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12).strokeBorder(CaptureTheme.border).allowsHitTesting(false)
        }
        .onChange(of: session.kind) { _, _ in session.finishText() }
    }
}

private struct MarkupFontControl: View {
    @Binding var selection: MarkupTextFont
    @State private var showingFonts = false
    @State private var query = ""

    private static let families = NSFontManager.shared.availableFontFamilies.sorted {
        $0.localizedStandardCompare($1) == .orderedAscending
    }

    private var matchingFamilies: [String] {
        let names = Self.families
        return query.isEmpty ? names : names.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        Button {
            query = ""
            showingFonts.toggle()
        } label: {
            Text(selection.name)
                .lineLimit(1)
                .frame(width: 108, alignment: .leading)
        }
        .accessibilityLabel("Text font")
        .accessibilityValue(selection.name)
        .popover(isPresented: $showingFonts, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Search fonts", text: $query)
                List {
                    if query.isEmpty || MarkupTextFont.standard.name.localizedCaseInsensitiveContains(query) {
                        Button(MarkupTextFont.standard.name) { choose(.standard) }
                            .buttonStyle(.plain)
                    }
                    ForEach(matchingFamilies, id: \.self) { family in
                        Button(family) {
                            let font = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: 13)
                            if let font {
                                choose(MarkupTextFont(name: family, postScriptName: font.fontName))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(height: 210)
            }
            .padding(12)
            .frame(width: 250)
        }
    }

    private func choose(_ font: MarkupTextFont) {
        selection = font
        showingFonts = false
    }
}

private struct MarkupColorControl: View {
    @Binding var selection: Color
    @State private var showingColors = false

    private let presets: [(name: String, color: MarkupTextColor)] = [
        ("White", .white),
        ("Black", .black),
        ("Purple", MarkupTextColor(red: 113 / 255, green: 112 / 255, blue: 1)),
        ("Red", MarkupTextColor(red: 1, green: 0, blue: 0)),
        ("Yellow", MarkupTextColor(red: 1, green: 209 / 255, blue: 102 / 255)),
        ("Blue", MarkupTextColor(red: 20 / 255, green: 115 / 255, blue: 230 / 255))
    ]

    var body: some View {
        Button {
            showingColors.toggle()
        } label: {
            HStack(spacing: 4) {
                Circle().fill(selection).strokeBorder(CaptureTheme.border).frame(width: 12, height: 12)
                Text("Color")
            }
        }
        .accessibilityLabel("Text color")
        .popover(isPresented: $showingColors, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    ForEach(presets, id: \.name) { preset in
                        Button {
                            selection = preset.color.color
                            showingColors = false
                        } label: {
                            Circle().fill(preset.color.color)
                                .strokeBorder(CaptureTheme.border)
                                .frame(width: 22, height: 22)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(preset.name)
                        .help(preset.name)
                    }
                }
                ColorPicker("Custom color", selection: $selection, supportsOpacity: false)
            }
            .padding(12)
        }
    }
}

struct MarkupCanvas: View {
    let session: MarkupSession
    let pixels: CGSize
    @State private var pending: ImageMark?
    @State private var hoveredBox: ImageMark?
    @State private var activeSide: BoxSide?

    var body: some View {
        GeometryReader { layout in
            let size = layout.size
            drawingSurface(in: size)
                .overlay(alignment: .topLeading) {
                    if pending == nil, let box = hoveredBox, session.marks.contains(box) {
                        connectorHandles(for: box, in: size)
                    }
                    if let draft = session.draft {
                        OnImageTextField(session: session, imageSize: size, pixels: pixels, draft: draft)
                    }
                }
                .onContinuousHover { phase in
                    guard activeSide == nil else { return }
                    switch phase {
                    case .active(let point):
                        hoveredBox = session.marks.last { mark in
                            mark.kind == .rectangle && mark.rect(in: size).insetBy(dx: -24, dy: -24).contains(point)
                        }
                    case .ended:
                        hoveredBox = nil
                    }
                }
        }
    }

    @ViewBuilder
    private func drawingSurface(in size: CGSize) -> some View {
        if session.kind == .text {
            artwork.gesture(SpatialTapGesture().onEnded { value in
                session.addOrSelectText(at: normalized(value.location, in: size), pixels: pixels)
            })
        } else {
            artwork.highPriorityGesture(DragGesture(minimumDistance: 2)
                .onChanged { value in pending = shape(value, in: size) }
                .onEnded { value in
                    let mark = shape(value, in: size)
                    session.add(mark)
                    if mark.kind == .rectangle { hoveredBox = mark }
                    pending = nil
                })
        }
    }

    private func connectorHandles(for box: ImageMark, in size: CGSize) -> some View {
        let rect = box.rect(in: size)
        return ForEach(BoxSide.allCases, id: \.self) { side in
            let anchor = side.midpoint(of: rect)
            let shown = Binding(get: { activeSide == side }, set: { if !$0 { activeSide = nil } })
            Button { activeSide = side } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .foregroundStyle(.white)
                    .background(CaptureTheme.accent, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Add a connected comment or box")
            .accessibilityLabel("Add connection from \(side.rawValue) side")
            .popover(isPresented: shown) {
                VStack(alignment: .leading, spacing: 8) {
                    Button("Text Comment", systemImage: "text.bubble") { connect(.text, box: box, side: side) }
                    Button("Box", systemImage: "rectangle") { connect(.rectangle, box: box, side: side) }
                }
                .padding(10)
            }
            .position(x: min(max(11, anchor.x), max(11, size.width - 11)),
                      y: min(max(11, anchor.y), max(11, size.height - 11)))
        }
    }

    private func connect(_ kind: MarkKind, box: ImageMark, side: BoxSide) {
        session.connect(kind, to: box, side: side, pixels: pixels)
        activeSide = nil
        hoveredBox = nil
    }

    private var artwork: some View {
        Rectangle()
            .fill(.clear)
            .overlay {
                Canvas { context, size in
                    context.withCGContext { graphics in
                        graphics.scaleBy(x: size.width / pixels.width, y: size.height / pixels.height)
                        MarkupRenderer.draw(session.visibleMarks + (pending.map { [$0] } ?? []), in: graphics, size: pixels)
                        if let draft = session.draft {
                            MarkupRenderer.drawConnector(draft.mark, in: graphics, size: pixels)
                        }
                    }
                }
                .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
    }

    private func shape(_ value: DragGesture.Value, in size: CGSize) -> ImageMark {
        ImageMark(kind: session.kind, start: normalized(value.startLocation, in: size),
                  end: normalized(value.location, in: size))
    }

    private func normalized(_ point: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(x: min(1, max(0, point.x / max(size.width, 1))),
                y: min(1, max(0, point.y / max(size.height, 1))))
    }
}

private struct OnImageTextField: View {
    @Bindable var session: MarkupSession
    let imageSize: CGSize
    let pixels: CGSize
    let draft: MarkupSession.TextDraft
    @FocusState private var focused: Bool
    @State private var dragOrigin: CGPoint?

    var body: some View {
        let label = MarkupRenderer.textBounds(for: draft.mark, size: pixels)
        let imageScale = imageSize.width / max(1, pixels.width)
        let width = min(imageSize.width, max(178, label.width * imageScale + 45))
        let fontSize = max(12, CGFloat(session.textSize) * imageScale)
        let height = min(imageSize.height, max(32, fontSize * 1.4))
        let position = CGPoint(
            x: min(max(0, imageSize.width - width), label.minX * imageScale),
            y: min(max(0, imageSize.height - height), label.minY * imageScale)
        )
        HStack(spacing: 4) {
            Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                .frame(width: 25, height: height)
                .contentShape(Rectangle())
                .accessibilityLabel("Move text")
                .help("Drag to move text")
                .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .onChanged { value in
                        if dragOrigin == nil {
                            dragOrigin = position
                            if !session.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                session.finishText(keepSelected: true)
                            }
                        }
                        guard let dragOrigin else { return }
                        session.moveText(to: CGPoint(
                            x: min(1, max(0, (dragOrigin.x + value.translation.width) / max(1, imageSize.width))),
                            y: min(1, max(0, (dragOrigin.y + value.translation.height) / max(1, imageSize.height)))
                        ))
                    }
                    .onEnded { _ in
                        dragOrigin = nil
                        if !session.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            session.finishText(keepSelected: true)
                        }
                    })
            TextField("Annotation text", text: $session.text)
                .textFieldStyle(.plain)
                .font(.custom(draft.mark.textFont.postScriptName, fixedSize: fontSize))
                .focused($focused)
                .onSubmit { session.finishText() }
                .accessibilityLabel("Annotation text")
            Button { session.finishText() } label: {
                Image(systemName: "checkmark")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Finish editing text")
            .padding(.trailing, 6)
        }
        .frame(width: width, height: height)
        .foregroundStyle(draft.mark.textColor.color)
        .background(draft.mark.textBackground ? draft.mark.textColor.background.color : .clear,
                    in: RoundedRectangle(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(CaptureTheme.accent).allowsHitTesting(false) }
        .offset(x: position.x, y: position.y)
        .task(id: draft.index) {
            await Task.yield()
            focused = true
        }
    }
}
