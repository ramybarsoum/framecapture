import Carbon
import Foundation
import OSLog

enum CaptureShortcut: UInt32, CaseIterable, Identifiable, Sendable {
    case text = 2, display = 3, area = 4

    var id: UInt32 { rawValue }
    var label: String { "⌘⇧" + String(rawValue) }
    var spokenLabel: String { "Command Shift " + String(rawValue) }

    static func forMode(_ mode: CaptureMode) -> Self? {
        allCases.first { $0.mode == mode }
    }

    var mode: CaptureMode {
        switch self {
        case .text: .text
        case .display: .display
        case .area: .area
        }
    }

    var revealsScreenshot: Bool { self != .text }

    var title: String {
        switch self {
        case .text: "Text Capture"
        case .display: "Full Screenshot"
        case .area: "Custom Screenshot"
        }
    }

    var keyCode: UInt32 {
        switch self {
        case .text: UInt32(kVK_ANSI_2)
        case .display: UInt32(kVK_ANSI_3)
        case .area: UInt32(kVK_ANSI_4)
        }
    }
}

@MainActor
final class CaptureShortcuts {
    private static let logger = Logger(subsystem: "com.framecapture.desktop", category: "Shortcuts")
    private let action: (CaptureShortcut) -> Void
    private var handler: EventHandlerRef?
    private var registered: [CaptureShortcut: EventHotKeyRef] = [:]

    init(action: @escaping (CaptureShortcut) -> Void) {
        self.action = action
    }

    func register() -> [CaptureShortcut] {
        let target = GetApplicationEventTarget()
        if handler == nil {
            var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            let status = InstallEventHandler(target, { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                               EventParamType(typeEventHotKeyID), nil,
                                               MemoryLayout<EventHotKeyID>.size, nil, &id)
                guard status == noErr, id.signature == 0x4672616D, let shortcut = CaptureShortcut(rawValue: id.id) else {
                    return OSStatus(eventNotHandledErr)
                }
                let owner = Unmanaged<CaptureShortcuts>.fromOpaque(context).takeUnretainedValue()
                Task { @MainActor in
                    CaptureShortcuts.logger.info("Received shortcut \(shortcut.rawValue, privacy: .public)")
                    owner.action(shortcut)
                }
                return noErr
            }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
            guard status == noErr else {
                Self.logger.error("Hotkey handler installation failed: \(status, privacy: .public)")
                return CaptureShortcut.allCases
            }
        }

        for shortcut in CaptureShortcut.allCases where registered[shortcut] == nil {
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(
                shortcut.keyCode, UInt32(cmdKey | shiftKey),
                EventHotKeyID(signature: 0x4672616D, id: shortcut.rawValue),
                target, UInt32(kEventHotKeyExclusive), &reference
            )
            if let reference, status == noErr {
                registered[shortcut] = reference
            }
            Self.logger.info("Register shortcut \(shortcut.rawValue, privacy: .public): \(status, privacy: .public)")
        }
        return CaptureShortcut.allCases.filter { registered[$0] == nil }
    }
}
