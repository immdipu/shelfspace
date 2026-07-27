import Cocoa

final class AdvancedSettingsViewController: SettingsPaneViewController {
    init() {
        super.init(title: "Advanced", symbolName: "gearshape.2")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        addSection(makeSection(
            title: "Reset",
            rows: [
                makeActionRow(
                    title: "Reset all settings",
                    description: "Restore every preference to its default and turn off Launch at Login",
                    buttonTitle: "Reset",
                    action: #selector(resetSettings)
                )
            ]
        ))
    }

    @objc private func resetSettings() {
        confirm(
            "Reset all settings?",
            informative: "This restores every ShelfSpace preference to its default. Your clipboard history is not affected.",
            confirmTitle: "Reset",
            destructive: true
        ) {
            SettingsStore.shared.resetToDefaults()
        }
    }
}
