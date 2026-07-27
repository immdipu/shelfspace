import Cocoa

final class GeneralSettingsViewController: SettingsPaneViewController {
    private lazy var launchAtLoginToggle = makeSwitch(action: #selector(launchAtLoginChanged))
    private lazy var showInDockToggle = makeSwitch(action: #selector(showInDockChanged))
    private lazy var hotKeyEnabledToggle = makeSwitch(action: #selector(hotKeyEnabledChanged))
    private lazy var autoCloseToggle = makeSwitch(action: #selector(autoCloseChanged))
    private let hotKeyRecorder = HotKeyRecorderButton()

    init() {
        super.init(title: "General", symbolName: "gearshape")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildSections()
        applyState()
    }

    private func buildSections() {
        addSection(makeSection(
            title: "System",
            rows: [
                makeRow(label: "Launch at login", control: launchAtLoginToggle),
                makeRow(
                    label: "Show in Dock",
                    description: "Also show ShelfSpace in the Dock and app switcher",
                    control: showInDockToggle
                )
            ]
        ))

        addSection(makeSection(
            title: "Popover",
            rows: [
                makeRow(
                    label: "Close when pointer leaves",
                    description: "The popover closes on its own shortly after your cursor moves out of it",
                    control: autoCloseToggle
                )
            ]
        ))

        addSection(makeSection(
            title: "Keyboard Shortcut",
            rows: [
                makeRow(
                    label: "Open ShelfSpace anywhere",
                    description: "Toggle the popover from any app",
                    control: hotKeyEnabledToggle
                ),
                makeRow(
                    label: "Shortcut",
                    description: "Click, then press a new key combination",
                    control: hotKeyRecorder
                )
            ]
        ))
    }

    @objc private func launchAtLoginChanged() {
        let enabled = launchAtLoginToggle.state == .on
        let success = SettingsStore.shared.setLaunchAtLoginEnabled(enabled)
        if !success {
            showLaunchAtLoginError()
            applyState()
        }
    }

    @objc private func showInDockChanged() {
        SettingsStore.shared.showInDock = showInDockToggle.state == .on
    }

    @objc private func hotKeyEnabledChanged() {
        SettingsStore.shared.globalHotKeyEnabled = hotKeyEnabledToggle.state == .on
    }

    @objc private func autoCloseChanged() {
        SettingsStore.shared.autoClosePopover = autoCloseToggle.state == .on
    }

    override func applyState() {
        launchAtLoginToggle.state = SettingsStore.shared.launchAtLoginEnabled ? .on : .off
        showInDockToggle.state = SettingsStore.shared.showInDock ? .on : .off
        autoCloseToggle.state = SettingsStore.shared.autoClosePopover ? .on : .off
        hotKeyEnabledToggle.state = SettingsStore.shared.globalHotKeyEnabled ? .on : .off
        hotKeyRecorder.isEnabled = SettingsStore.shared.globalHotKeyEnabled
        hotKeyRecorder.refreshTitle()
    }

    private func showLaunchAtLoginError() {
        let alert = NSAlert()
        alert.messageText = "Couldn't update Launch at Login"
        alert.informativeText = "macOS didn't allow ShelfSpace to change the login item. Please try again in System Settings → General → Login Items."
        alert.alertStyle = .warning

        if let window = view.window {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }
}
