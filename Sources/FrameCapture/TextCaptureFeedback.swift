import AppKit
import SwiftUI

enum TextCaptureResult {
    case copied, saved, failed, canceled

    var emoji: String {
        switch self {
        case .copied, .saved: "👍"
        case .failed: "👎"
        case .canceled: "❌"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .copied: "Text copied"
        case .saved: "Text file saved"
        case .failed: "Text capture failed"
        case .canceled: "Text capture canceled"
        }
    }
}

@MainActor
final class TextCaptureFeedback {
    private var panel: NSPanel?
    private var dismissal: Task<Void, Never>?

    func show(_ result: TextCaptureResult) {
        dismiss()
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { return }

        let size: CGFloat = 94
        let panel = NSPanel(
            contentRect: NSRect(x: frame.midX - size / 2, y: frame.minY + 72, width: size, height: size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView:
            Text(result.emoji)
                .font(.system(size: 43))
                .frame(width: size, height: size)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 23))
                .accessibilityLabel(result.accessibilityLabel)
        )

        self.panel = panel
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.alphaValue = reduceMotion ? 1 : 0
        panel.orderFrontRegardless()
        if !reduceMotion { fade(panel, to: 1, duration: 0.18) }
        dismissal = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(2))
                if !reduceMotion {
                    self?.fade(panel, to: 0, duration: 0.28)
                    try await Task.sleep(for: .milliseconds(280))
                }
                self?.dismiss()
            } catch {
                // A new capture already dismissed this panel.
            }
        }
    }

    func dismiss() {
        dismissal?.cancel()
        dismissal = nil
        panel?.close()
        panel = nil
    }

    private func fade(_ panel: NSPanel, to alpha: CGFloat, duration: TimeInterval) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            panel.animator().alphaValue = alpha
        }
    }
}
