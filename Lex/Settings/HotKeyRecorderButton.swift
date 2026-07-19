import AppKit
import Carbon
import SwiftUI

struct HotKeyRecorderButton: View {
    let chord: HotKeyChord
    let isRecording: Bool
    let onTap: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: onTap) {
            Text(isRecording ? "按下快捷键…" : chord.display)
                .font(.system(size: 13, design: .monospaced).weight(.medium))
                .foregroundStyle(isRecording ? LexTheme.accent : Color.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: LexTheme.controlCorner, style: .continuous)
                        .fill(isRecording ? LexTheme.accent.opacity(0.1) : LexTheme.soft)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LexTheme.controlCorner, style: .continuous)
                        .strokeBorder(
                            isRecording ? LexTheme.accent : (hovering ? Color.secondary.opacity(0.35) : Color.clear),
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(LexPressButtonStyle())
        .onHover { hovering = $0 }
        .help(isRecording ? "按 Esc 取消" : "点击后按下新的快捷键")
    }
}

@MainActor
final class HotKeySettingsModel: ObservableObject {
    enum Slot: Equatable {
        case input
        case ocrTranslate
        case pureOCR
    }

    @Published var input: HotKeyChord
    @Published var ocrTranslate: HotKeyChord
    @Published var pureOCR: HotKeyChord
    @Published private(set) var activeSlot: Slot?
    @Published var statusMessage: String?

    private var localMonitor: Any?
    private var globalMonitor: Any?

    init() {
        let chords = HotKeyManager.shared.currentChords()
        input = chords.0
        ocrTranslate = chords.1
        pureOCR = chords.2
    }

    func reload() {
        let chords = HotKeyManager.shared.currentChords()
        input = chords.0
        ocrTranslate = chords.1
        pureOCR = chords.2
    }

    func toggle(_ slot: Slot) {
        if activeSlot == slot {
            cancelRecording()
            return
        }
        beginRecording(slot)
    }

    func cancelRecording() {
        stopMonitors()
        activeSlot = nil
        statusMessage = nil
        HotKeyManager.shared.resumeRegistration()
    }

    func restoreDefaults() {
        cancelRecording()
        apply(input: .inputTranslate, ocrTranslate: .ocrTranslate, pureOCR: .pureOCR)
    }

    private func beginRecording(_ slot: Slot) {
        stopMonitors()
        activeSlot = slot
        statusMessage = "按下新的快捷键，Esc 取消"
        HotKeyManager.shared.pauseRegistration()

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            DispatchQueue.main.async { self?.handle(event) }
            return nil
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            DispatchQueue.main.async { self?.handle(event) }
        }
    }

    private func stopMonitors() {
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
    }

    private func handle(_ event: NSEvent) {
        if event.keyCode == UInt16(kVK_Escape) {
            cancelRecording()
            return
        }

        guard let chord = HotKeyChord.from(event: event) else {
            statusMessage = "需包含 ⌘ / ⌥ / ⌃ 之一"
            return
        }

        guard let slot = activeSlot else { return }
        stopMonitors()
        activeSlot = nil
        statusMessage = nil
        applyRecorded(slot: slot, chord: chord)
    }

    private func applyRecorded(slot: Slot, chord: HotKeyChord) {
        var nextInput = input
        var nextOCR = ocrTranslate
        var nextPure = pureOCR
        switch slot {
        case .input: nextInput = chord
        case .ocrTranslate: nextOCR = chord
        case .pureOCR: nextPure = chord
        }

        if nextInput == nextOCR || nextInput == nextPure || nextOCR == nextPure {
            HotKeyManager.shared.resumeRegistration()
            statusMessage = "与其他快捷键冲突"
            return
        }

        apply(input: nextInput, ocrTranslate: nextOCR, pureOCR: nextPure)
    }

    private func apply(input: HotKeyChord, ocrTranslate: HotKeyChord, pureOCR: HotKeyChord) {
        let ok = HotKeyManager.shared.updateAndValidate(
            input: input,
            ocrTranslate: ocrTranslate,
            pureOCR: pureOCR
        )
        if ok {
            self.input = input
            self.ocrTranslate = ocrTranslate
            self.pureOCR = pureOCR
            statusMessage = nil
        } else {
            reload()
            statusMessage = "快捷键无法注册，可能已被系统或其他应用占用"
        }
    }
}

extension HotKeyChord {
    static func from(event: NSEvent) -> HotKeyChord? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }

        let strong = modifiers & UInt32(cmdKey | optionKey | controlKey)
        guard strong != 0 else { return nil }

        switch Int(event.keyCode) {
        case kVK_Command, kVK_RightCommand,
             kVK_Option, kVK_RightOption,
             kVK_Control, kVK_RightControl,
             kVK_Shift, kVK_RightShift,
             kVK_Function, kVK_CapsLock:
            return nil
        default:
            break
        }

        return HotKeyChord(keyCode: UInt32(event.keyCode), modifiers: modifiers)
    }
}
