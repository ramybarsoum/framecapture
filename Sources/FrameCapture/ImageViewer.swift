import AppKit
import ImageIO
import SwiftUI

struct ImageZoom {
    let pixels: CGSize
    let backingScale: CGFloat

    func size(at zoom: CGFloat) -> CGSize {
        CGSize(width: pixels.width * zoom / backingScale, height: pixels.height * zoom / backingScale)
    }

    func fittedScale(in viewport: CGSize) -> CGFloat {
        let actual = size(at: 1)
        return max(0.001, min(1, viewport.width / actual.width, viewport.height / actual.height))
    }
}

struct OriginalImageViewer: View {
    let url: URL
    var markup: MarkupSession? = nil
    @Environment(\.displayScale) private var backingScale
    @State private var image: CGImage?
    @State private var zoom: CGFloat?
    @State private var failed = false
    @State private var openFailed = false

    var body: some View {
        Group {
            if let image {
                viewer(image)
            } else if failed {
                ContentUnavailableView("Screenshot unavailable", systemImage: "photo",
                                       description: Text("FrameCapture could not read the original file."))
            } else {
                ProgressView()
            }
        }
        .task(id: url) {
            image = await Task.detached(priority: .userInitiated) {
                Self.loadOriginal(at: url)
            }.value
            failed = image == nil
        }
        .alert("Could not open the original screenshot", isPresented: $openFailed) {
            Button("OK", role: .cancel) {}
        }
    }

    nonisolated static func loadOriginal(at url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private func viewer(_ image: CGImage) -> some View {
        let geometry = ImageZoom(pixels: CGSize(width: image.width, height: image.height), backingScale: backingScale)
        return GeometryReader { layout in
            let viewport = CGSize(width: layout.size.width, height: max(1, layout.size.height - 40))
            let scale = zoom ?? geometry.fittedScale(in: viewport)
            let size = geometry.size(at: scale)

            VStack(spacing: 8) {
                ScrollView([.horizontal, .vertical]) {
                    Image(decorative: image, scale: backingScale)
                        .resizable()
                        .interpolation(scale < 1 ? .high : .none)
                        .frame(width: size.width, height: size.height)
                        .overlay {
                            if let markup { MarkupCanvas(session: markup, pixels: geometry.pixels) }
                        }
                        .clipped()
                        .frame(minWidth: viewport.width, minHeight: viewport.height)
                        .accessibilityLabel("Captured image")
                }
                .frame(height: viewport.height)

                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        Text("\(image.width) × \(image.height) px")
                            .foregroundStyle(CaptureTheme.muted)
                            .monospacedDigit()
                        Button("Fit") { zoom = nil }
                        Button("Actual Size") { zoom = 1 }
                        Button("Zoom Out", systemImage: "minus.magnifyingglass") { zoom = max(0.1, scale / 1.25) }
                            .labelStyle(.iconOnly)
                            .disabled(scale <= 0.1)
                        Text(scale, format: .percent.precision(.fractionLength(0)))
                            .monospacedDigit()
                        Button("Zoom In", systemImage: "plus.magnifyingglass") { zoom = min(8, scale * 1.25) }
                            .labelStyle(.iconOnly)
                            .disabled(scale >= 8)
                        Button("Open Original", systemImage: "arrow.up.forward.app") {
                            openFailed = !NSWorkspace.shared.open(url)
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 2)
                }
                .frame(height: 32)
            }
        }
    }
}
