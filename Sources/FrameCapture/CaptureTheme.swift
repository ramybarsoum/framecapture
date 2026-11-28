import AppKit
import CoreText
import SwiftUI

enum CaptureTheme {
    // RBrain App · Design System v3. Use its dark tokens when macOS switches appearance.
    static let background = adaptive(0xFCFCFC, 0x141414)
    static let sidebar = adaptive(0xF5F5F5, 0x181818)
    static let surface = adaptive(0xFFFFFF, 0x1C1C1C)
    static let ink = adaptive(0x1C1C1C, 0xF5F5F5)
    static let muted = adaptive(0x6F6E77, 0xB4B4B4)
    static let border = adaptive(0xE9E8EA, 0xFFFFFF, darkOpacity: 0.08)
    static let hover = adaptive(0xF3F3F3, 0x232323)
    static let accent = rgb(0x7170FF)
    static let accentText = adaptive(0x5755BF, 0xB1AFFF)
    static let body = Font.custom("Inter", size: 13, relativeTo: .body)
    static let small = Font.custom("Inter", size: 12, relativeTo: .caption)
    static let display = Font.custom("PlusJakartaSans", size: 24, relativeTo: .title).weight(.bold)

    static func registerFonts() {
        for family in ["Inter", "PlusJakartaSans"] {
            if let url = Bundle.main.url(forResource: family, withExtension: "ttf", subdirectory: "Fonts") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }

    private static func adaptive(_ light: UInt32, _ dark: UInt32, darkOpacity: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? nsColor(dark, opacity: darkOpacity)
                : nsColor(light)
        })
    }

    private static func rgb(_ hex: UInt32) -> Color { Color(nsColor: nsColor(hex)) }

    private static func nsColor(_ hex: UInt32, opacity: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: opacity)
    }
}

struct CaptureSidebarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Row(label: configuration.label, pressed: configuration.isPressed)
    }

    private struct Row<Label: View>: View {
        let label: Label
        let pressed: Bool
        @Environment(\.isEnabled) private var enabled
        @State private var hovered = false

        var body: some View {
            label
                .background(
                    pressed ? CaptureTheme.accent.opacity(0.08) : hovered && enabled ? CaptureTheme.hover : .clear,
                    in: RoundedRectangle(cornerRadius: 8)
                )
                .opacity(enabled ? 1 : 0.55)
                .onHover { hovered = $0 }
        }
    }
}
