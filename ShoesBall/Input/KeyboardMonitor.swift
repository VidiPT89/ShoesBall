import Foundation
import GameController
#if os(macOS)
import AppKit
#endif

/// Tracks which keys are down, by name ("w", "space", "shift", "left", "escape"...), on the Mac and on an iPad with a keyboard.
/// Names are what the Settings screen stores, so bindings read the same on both platforms.
final class KeyboardMonitor {
    private(set) var pressed: Set<String> = []
    /// While true, plain key presses belong to the game and are not passed on (which would make the Mac beep).
    var capturing = false
    /// Called on the main thread for every new key press, with the key's name.
    var onKeyDown: ((String) -> Void)?

    #if os(macOS)
    private var monitor: Any?
    #else
    private var observers: [NSObjectProtocol] = []
    #endif

    func start() {
        #if os(macOS)
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
            self?.handle(event) ?? event
        }
        #else
        guard observers.isEmpty else { return }
        let centre = NotificationCenter.default
        observers.append(centre.addObserver(forName: .GCKeyboardDidConnect, object: nil, queue: .main) { [weak self] _ in self?.attach() })
        attach()
        #endif
    }

    func isDown(_ name: String) -> Bool { pressed.contains(name) }

    func releaseAll() { pressed.removeAll() }

    #if os(macOS)
    private func handle(_ event: NSEvent) -> NSEvent? {
        // Leave typing alone, and anything with Command or Control (menu shortcuts).
        if NSApp.keyWindow?.firstResponder is NSTextView { return event }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.type == .flagsChanged {
            set("shift", flags.contains(.shift))
            set("option", flags.contains(.option))
            return event
        }
        if flags.contains(.command) || flags.contains(.control) { return event }
        guard let name = KeyboardMonitor.name(for: event) else { return event }
        if event.type == .keyDown {
            if !event.isARepeat {
                pressed.insert(name)
                onKeyDown?(name)
            }
        } else {
            pressed.remove(name)
        }
        return capturing ? nil : event
    }

    private func set(_ name: String, _ down: Bool) {
        if down {
            if !pressed.contains(name) {
                pressed.insert(name)
                onKeyDown?(name)
            }
        } else {
            pressed.remove(name)
        }
    }

    private static func name(for event: NSEvent) -> String? {
        switch event.keyCode {
        case 123: return "left"
        case 124: return "right"
        case 125: return "down"
        case 126: return "up"
        case 49: return "space"
        case 53: return "escape"
        case 36, 76: return "return"
        case 48: return "tab"
        case 51: return "delete"
        default: break
        }
        guard let characters = event.charactersIgnoringModifiers?.lowercased(), let first = characters.first else { return nil }
        if first.isLetter || first.isNumber || ",.-;'[]/\\=".contains(first) { return String(first) }
        return nil
    }
    #else
    private func attach() {
        GCKeyboard.coalesced?.keyboardInput?.keyChangedHandler = { [weak self] _, _, code, down in
            guard let self, let name = KeyboardMonitor.name(for: code) else { return }
            DispatchQueue.main.async {
                if down {
                    if !self.pressed.contains(name) {
                        self.pressed.insert(name)
                        self.onKeyDown?(name)
                    }
                } else {
                    self.pressed.remove(name)
                }
            }
        }
    }

    private static let letters: [GCKeyCode: String] = [
        .keyA: "a", .keyB: "b", .keyC: "c", .keyD: "d", .keyE: "e", .keyF: "f", .keyG: "g", .keyH: "h", .keyI: "i",
        .keyJ: "j", .keyK: "k", .keyL: "l", .keyM: "m", .keyN: "n", .keyO: "o", .keyP: "p", .keyQ: "q", .keyR: "r",
        .keyS: "s", .keyT: "t", .keyU: "u", .keyV: "v", .keyW: "w", .keyX: "x", .keyY: "y", .keyZ: "z",
        .one: "1", .two: "2", .three: "3", .four: "4", .five: "5", .six: "6", .seven: "7", .eight: "8", .nine: "9", .zero: "0",
        .leftArrow: "left", .rightArrow: "right", .upArrow: "up", .downArrow: "down", .spacebar: "space",
        .escape: "escape", .returnOrEnter: "return", .tab: "tab", .leftShift: "shift", .rightShift: "shift",
        .leftAlt: "option", .rightAlt: "option", .comma: ",", .period: ".", .slash: "/", .semicolon: ";",
    ]

    private static func name(for code: GCKeyCode) -> String? { letters[code] }
    #endif

    /// How a key name is shown to the user.
    static func label(for name: String) -> String {
        switch name {
        case "left": return "←"
        case "right": return "→"
        case "up": return "↑"
        case "down": return "↓"
        case "space": return "Space"
        case "shift": return "Shift"
        case "option": return "Option"
        case "escape": return "Esc"
        case "return": return "Return"
        case "tab": return "Tab"
        default: return name.uppercased()
        }
    }
}
