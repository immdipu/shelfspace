import Cocoa
import Carbon.HIToolbox

/// Registers a system-wide hotkey (default ⌘⇧V) that toggles the popover.
/// Uses Carbon RegisterEventHotKey so no Accessibility permission is needed.
final class HotKeyManager {
    static let shared = HotKeyManager()

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var onActivate: (() -> Void)?

    private init() {}

    func start(onActivate: @escaping () -> Void) {
        self.onActivate = onActivate
        installHandlerIfNeeded()
        applyCurrentSetting()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(hotKeySettingChanged),
            name: .settingsHotKeyChanged,
            object: nil
        )
    }

    @objc private func hotKeySettingChanged() {
        applyCurrentSetting()
    }

    private func applyCurrentSetting() {
        unregister()
        guard SettingsStore.shared.globalHotKeyEnabled else { return }
        register(
            keyCode: UInt32(SettingsStore.shared.globalHotKeyKeyCode),
            modifiers: UInt32(SettingsStore.shared.globalHotKeyModifiers)
        )
    }

    private func installHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let callback: EventHandlerUPP = { _, _, userData in
            guard let userData = userData else { return noErr }
            let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async {
                manager.onActivate?()
            }
            return noErr
        }
        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandlerRef
        )
    }

    private func register(keyCode: UInt32, modifiers: UInt32) {
        let hotKeyID = EventHotKeyID(signature: OSType(0x5348_4C46) /* 'SHLF' */, id: 1)
        RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    private func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
    }

    /// Human-readable description of the current shortcut, e.g. "⌘⇧V"
    static func displayString(keyCode: Int, carbonModifiers: Int) -> String {
        var parts = ""
        if carbonModifiers & controlKey != 0 { parts += "⌃" }
        if carbonModifiers & optionKey != 0 { parts += "⌥" }
        if carbonModifiers & shiftKey != 0 { parts += "⇧" }
        if carbonModifiers & cmdKey != 0 { parts += "⌘" }
        return parts + keyName(for: keyCode)
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> Int {
        var result = 0
        if flags.contains(.command) { result |= cmdKey }
        if flags.contains(.shift) { result |= shiftKey }
        if flags.contains(.option) { result |= optionKey }
        if flags.contains(.control) { result |= controlKey }
        return result
    }

    private static func keyName(for keyCode: Int) -> String {
        let special: [Int: String] = [
            kVK_Return: "↩", kVK_Tab: "⇥", kVK_Space: "Space", kVK_Delete: "⌫",
            kVK_Escape: "⎋", kVK_ForwardDelete: "⌦", kVK_Home: "↖", kVK_End: "↘",
            kVK_PageUp: "⇞", kVK_PageDown: "⇟", kVK_LeftArrow: "←", kVK_RightArrow: "→",
            kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5",
            kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
            kVK_F11: "F11", kVK_F12: "F12"
        ]
        if let name = special[keyCode] { return name }

        guard let layout = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let layoutDataRef = TISGetInputSourceProperty(layout, kTISPropertyUnicodeKeyLayoutData) else {
            return "?"
        }
        let layoutData = Unmanaged<CFData>.fromOpaque(layoutDataRef).takeUnretainedValue() as Data
        var chars = [UniChar](repeating: 0, count: 4)
        var actualLength = 0
        var deadKeyState: UInt32 = 0
        let status = layoutData.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> OSStatus in
            guard let keyboardLayout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else {
                return OSStatus(-1)
            }
            return UCKeyTranslate(
                keyboardLayout,
                UInt16(keyCode),
                UInt16(kUCKeyActionDisplay),
                0,
                UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit),
                &deadKeyState,
                chars.count,
                &actualLength,
                &chars
            )
        }
        guard status == noErr, actualLength > 0 else { return "?" }
        return String(utf16CodeUnits: chars, count: actualLength).uppercased()
    }
}
