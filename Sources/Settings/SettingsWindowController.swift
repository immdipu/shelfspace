import Cocoa

final class SettingsWindowController: NSWindowController {
    static let shared = SettingsWindowController()

    private init() {
        let tabViewController = SettingsTabViewController()
        let window = NSWindow(contentViewController: tabViewController)
        window.title = "Settings"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: SettingsPaneViewController.paneWidth, height: 420))
        window.isReleasedWhenClosed = false
        // The app's palette is dark; pin the window so system controls
        // (switches, popups, toolbar, sheets) match in Light Mode too
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = AppColors.background
        // Honor the saved position; center only on first-ever launch
        if !window.setFrameUsingName("SettingsWindow") {
            window.center()
        }
        window.setFrameAutosaveName("SettingsWindow")

        super.init(window: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        guard let window = window else { return }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

final class SettingsTabViewController: NSTabViewController {
    override func viewDidLoad() {
        super.viewDidLoad()

        view.wantsLayer = true
        view.layer?.backgroundColor = AppColors.background.cgColor

        tabStyle = .toolbar
        canPropagateSelectedChildViewControllerTitle = true

        let controllers: [SettingsPaneViewController] = [
            GeneralSettingsViewController(),
            AppearanceSettingsViewController(),
            ClipboardSettingsViewController(),
            PrivacySettingsViewController(),
            StorageSettingsViewController(),
            AdvancedSettingsViewController(),
            AboutSettingsViewController()
        ]

        controllers.forEach { addChild($0) }

        // Toolbar icons come from each pane's own symbol
        for (index, item) in tabViewItems.enumerated() {
            guard controllers.indices.contains(index) else { continue }
            item.image = NSImage(
                systemSymbolName: controllers[index].paneSymbolName,
                accessibilityDescription: item.label
            )
        }
    }
}
