import Cocoa
import Carbon.HIToolbox

/// Button showing the current global shortcut; click to record a new one.
/// Press the new combo to save, Escape to cancel.
final class HotKeyRecorderButton: NSButton {
    private var eventMonitor: Any?
    private var isRecording = false

    init() {
        super.init(frame: .zero)
        bezelStyle = .rounded
        controlSize = .small
        font = NSFont.monospacedSystemFont(ofSize: 11, weight: .medium)
        target = self
        action = #selector(toggleRecording)
        refreshTitle()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit { stopRecording() }

    func refreshTitle() {
        guard !isRecording else { return }
        title = HotKeyManager.displayString(
            keyCode: SettingsStore.shared.globalHotKeyKeyCode,
            carbonModifiers: SettingsStore.shared.globalHotKeyModifiers
        )
    }

    @objc private func toggleRecording() {
        isRecording ? cancelRecording() : startRecording()
    }

    private func startRecording() {
        isRecording = true
        title = "Press shortcut…"
        contentTintColor = AppColors.accent
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self else { return event }
            if event.keyCode == UInt16(kVK_Escape) {
                self.cancelRecording()
                return nil
            }
            let modifiers = HotKeyManager.carbonModifiers(from: event.modifierFlags)
            // Require at least one of ⌘⌃⌥ so plain typing can't become a hotkey
            guard modifiers & (cmdKey | controlKey | optionKey) != 0 else {
                NSSound.beep()
                return nil
            }
            SettingsStore.shared.setGlobalHotKey(keyCode: Int(event.keyCode), modifiers: modifiers)
            self.stopRecordingAndRefresh()
            return nil
        }
    }

    private func cancelRecording() {
        stopRecordingAndRefresh()
    }

    private func stopRecordingAndRefresh() {
        stopRecording()
        isRecording = false
        contentTintColor = nil
        refreshTitle()
    }

    private func stopRecording() {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }
}
