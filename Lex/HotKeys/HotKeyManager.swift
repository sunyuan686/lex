import AppKit
import Carbon
import Foundation

enum LexHotKeyID: UInt32 {
    case inputTranslate = 1
    case ocrTranslate = 2
    case pureOCR = 3
}

struct HotKeyChord: Equatable, Codable {
    var keyCode: UInt32
    var modifiers: UInt32

    static let inputTranslate = HotKeyChord(keyCode: UInt32(kVK_ANSI_A), modifiers: UInt32(optionKey))
    static let ocrTranslate = HotKeyChord(keyCode: UInt32(kVK_ANSI_S), modifiers: UInt32(optionKey))
    static let pureOCR = HotKeyChord(keyCode: UInt32(kVK_ANSI_S), modifiers: UInt32(optionKey | shiftKey))

    var display: String {
        var parts: [String] = []
        if modifiers & UInt32(controlKey) != 0 { parts.append("⌃") }
        if modifiers & UInt32(optionKey) != 0 { parts.append("⌥") }
        if modifiers & UInt32(shiftKey) != 0 { parts.append("⇧") }
        if modifiers & UInt32(cmdKey) != 0 { parts.append("⌘") }
        parts.append(Self.keyName(keyCode))
        return parts.joined(separator: " ")
    }

    private static func keyName(_ keyCode: UInt32) -> String {
        switch Int(keyCode) {
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_B: return "B"
        case kVK_ANSI_C: return "C"
        case kVK_ANSI_D: return "D"
        case kVK_ANSI_E: return "E"
        case kVK_ANSI_F: return "F"
        case kVK_ANSI_G: return "G"
        case kVK_ANSI_H: return "H"
        case kVK_ANSI_I: return "I"
        case kVK_ANSI_J: return "J"
        case kVK_ANSI_K: return "K"
        case kVK_ANSI_L: return "L"
        case kVK_ANSI_M: return "M"
        case kVK_ANSI_N: return "N"
        case kVK_ANSI_O: return "O"
        case kVK_ANSI_P: return "P"
        case kVK_ANSI_Q: return "Q"
        case kVK_ANSI_R: return "R"
        case kVK_ANSI_S: return "S"
        case kVK_ANSI_T: return "T"
        case kVK_ANSI_U: return "U"
        case kVK_ANSI_V: return "V"
        case kVK_ANSI_W: return "W"
        case kVK_ANSI_X: return "X"
        case kVK_ANSI_Y: return "Y"
        case kVK_ANSI_Z: return "Z"
        case kVK_ANSI_0: return "0"
        case kVK_ANSI_1: return "1"
        case kVK_ANSI_2: return "2"
        case kVK_ANSI_3: return "3"
        case kVK_ANSI_4: return "4"
        case kVK_ANSI_5: return "5"
        case kVK_ANSI_6: return "6"
        case kVK_ANSI_7: return "7"
        case kVK_ANSI_8: return "8"
        case kVK_ANSI_9: return "9"
        case kVK_Space: return "Space"
        case kVK_Return: return "↩"
        case kVK_Escape: return "Esc"
        case kVK_Tab: return "⇥"
        case kVK_Delete: return "⌫"
        case kVK_ForwardDelete: return "⌦"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        case kVK_F1: return "F1"
        case kVK_F2: return "F2"
        case kVK_F3: return "F3"
        case kVK_F4: return "F4"
        case kVK_F5: return "F5"
        case kVK_F6: return "F6"
        case kVK_F7: return "F7"
        case kVK_F8: return "F8"
        case kVK_F9: return "F9"
        case kVK_F10: return "F10"
        case kVK_F11: return "F11"
        case kVK_F12: return "F12"
        case kVK_ANSI_Grave: return "`"
        case kVK_ANSI_Minus: return "-"
        case kVK_ANSI_Equal: return "="
        case kVK_ANSI_LeftBracket: return "["
        case kVK_ANSI_RightBracket: return "]"
        case kVK_ANSI_Backslash: return "\\"
        case kVK_ANSI_Semicolon: return ";"
        case kVK_ANSI_Quote: return "'"
        case kVK_ANSI_Comma: return ","
        case kVK_ANSI_Period: return "."
        case kVK_ANSI_Slash: return "/"
        default: return "Key\(keyCode)"
        }
    }
}

/// Global hotkeys via Carbon. Keep this off the SwiftUI render path.
final class HotKeyManager {
    static let shared = HotKeyManager()

    var onInputTranslate: (() -> Void)?
    var onOCRTranslate: (() -> Void)?
    var onPureOCR: (() -> Void)?

    private var hotKeys: [LexHotKeyID: EventHotKeyRef] = [:]
    private var handler: EventHandlerRef?
    private var started = false
    private var inputChord = HotKeyChord.inputTranslate
    private var ocrTranslateChord = HotKeyChord.ocrTranslate
    private var pureOCRChord = HotKeyChord.pureOCR

    private init() {}

    func start() {
        guard !started else { return }
        started = true
        loadChords()
        installHandlerIfNeeded()
        registerAll()
    }

    func update(input: HotKeyChord, ocrTranslate: HotKeyChord, pureOCR: HotKeyChord) {
        inputChord = input
        ocrTranslateChord = ocrTranslate
        pureOCRChord = pureOCR
        persist()
        unregisterAll()
        registerAll()
    }

    /// Temporarily unregister so the recorder can receive the next key combo.
    func pauseRegistration() {
        unregisterAll()
    }

    func resumeRegistration() {
        registerAll()
    }

    /// Returns false if Carbon rejects the registration (often already taken).
    @discardableResult
    func updateAndValidate(input: HotKeyChord, ocrTranslate: HotKeyChord, pureOCR: HotKeyChord) -> Bool {
        let previous = (inputChord, ocrTranslateChord, pureOCRChord)
        inputChord = input
        ocrTranslateChord = ocrTranslate
        pureOCRChord = pureOCR
        unregisterAll()
        let ok =
            register(id: .inputTranslate, chord: inputChord)
            && register(id: .ocrTranslate, chord: ocrTranslateChord)
            && register(id: .pureOCR, chord: pureOCRChord)
        if ok {
            persist()
            return true
        }
        // Roll back chords and bindings if any registration failed.
        inputChord = previous.0
        ocrTranslateChord = previous.1
        pureOCRChord = previous.2
        unregisterAll()
        registerAll()
        return false
    }

    func currentChords() -> (HotKeyChord, HotKeyChord, HotKeyChord) {
        (inputChord, ocrTranslateChord, pureOCRChord)
    }

    private func installHandlerIfNeeded() {
        guard handler == nil else { return }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let status = InstallEventHandler(
            GetEventDispatcherTarget(),
            { (_, event, userData) -> OSStatus in
                guard let userData, let event else { return noErr }
                let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                var hotKeyID = EventHotKeyID()
                GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                manager.handle(id: hotKeyID.id)
                return noErr
            },
            1,
            &eventType,
            UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque()),
            &handler
        )
        if status != noErr {
            NSLog("LEX hotkey handler install failed: \(status)")
        }
    }

    private func handle(id: UInt32) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            switch LexHotKeyID(rawValue: id) {
            case .inputTranslate: self.onInputTranslate?()
            case .ocrTranslate: self.onOCRTranslate?()
            case .pureOCR: self.onPureOCR?()
            case .none: break
            }
        }
    }

    private func registerAll() {
        unregisterAll()
        _ = register(id: .inputTranslate, chord: inputChord)
        _ = register(id: .ocrTranslate, chord: ocrTranslateChord)
        _ = register(id: .pureOCR, chord: pureOCRChord)
    }

    @discardableResult
    private func register(id: LexHotKeyID, chord: HotKeyChord) -> Bool {
        var hotKeyRef: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: fourCharCode("LEX!"), id: id.rawValue)
        let status = RegisterEventHotKey(
            chord.keyCode,
            chord.modifiers,
            hotKeyID,
            GetEventDispatcherTarget(),
            0,
            &hotKeyRef
        )
        if status == noErr, let hotKeyRef {
            hotKeys[id] = hotKeyRef
            return true
        }
        NSLog("LEX register hotkey \(id.rawValue) failed: \(status)")
        return false
    }

    private func unregisterAll() {
        for (_, ref) in hotKeys {
            UnregisterEventHotKey(ref)
        }
        hotKeys.removeAll()
    }

    private func loadChords() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: "hotkey.input"),
           let chord = try? JSONDecoder().decode(HotKeyChord.self, from: data) {
            inputChord = chord
        }
        if let data = defaults.data(forKey: "hotkey.ocrTranslate"),
           let chord = try? JSONDecoder().decode(HotKeyChord.self, from: data) {
            ocrTranslateChord = chord
        }
        if let data = defaults.data(forKey: "hotkey.pureOCR"),
           let chord = try? JSONDecoder().decode(HotKeyChord.self, from: data) {
            pureOCRChord = chord
        }
    }

    private func persist() {
        let defaults = UserDefaults.standard
        defaults.set(try? JSONEncoder().encode(inputChord), forKey: "hotkey.input")
        defaults.set(try? JSONEncoder().encode(ocrTranslateChord), forKey: "hotkey.ocrTranslate")
        defaults.set(try? JSONEncoder().encode(pureOCRChord), forKey: "hotkey.pureOCR")
    }
}

private func fourCharCode(_ string: String) -> OSType {
    var result: UInt32 = 0
    for char in string.utf8.prefix(4) {
        result = (result << 8) + UInt32(char)
    }
    return result
}
