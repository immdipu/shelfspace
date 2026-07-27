import Cocoa

final class StorageSettingsViewController: SettingsPaneViewController {
    private lazy var maxItemsPopup = makeSmallPopup(titles: maxItemsOptions.map { "\($0)" }, action: #selector(maxItemsChanged))
    private lazy var autoClearPopup = makeSmallPopup(titles: autoClearOptions.map { $0.label }, action: #selector(autoClearChanged))
    private lazy var maxTextPopup = makeSmallPopup(titles: perTypeTitles, action: #selector(maxTextItemsChanged))
    private lazy var maxImagesPopup = makeSmallPopup(titles: perTypeTitles, action: #selector(maxImageItemsChanged))
    private lazy var maxFilesPopup = makeSmallPopup(titles: perTypeTitles, action: #selector(maxFileItemsChanged))
    private let storageUsedLabel = NSTextField(labelWithString: "—")

    private let maxItemsOptions = [200, 500, 1000, 2000]
    // 0 = no per-type cap; the overall limit still applies
    private let perTypeOptions = [0, 50, 100, 200, 500, 1000, 2000]
    private var perTypeTitles: [String] {
        perTypeOptions.map { $0 == 0 ? "No limit" : "\($0)" }
    }
    private func perTypeTitle(_ value: Int) -> String {
        value == 0 ? "No limit" : "\(value)"
    }

    private let autoClearOptions: [(label: String, days: Int)] = [
        ("Never", 0),
        ("1 day", 1),
        ("7 days", 7),
        ("30 days", 30)
    ]

    init() {
        super.init(title: "Storage", symbolName: "tray.full")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        storageUsedLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        storageUsedLabel.textColor = AppColors.textSecondary
        buildSections()
        applyState()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(storageDidChange),
            name: .storageDidChange,
            object: nil
        )
    }

    private var storageRefreshScheduled = false

    @objc private func storageDidChange() {
        // Saves fire on every capture; coalesce so we scan the folder at
        // most once per second while the pane is open
        guard !storageRefreshScheduled else { return }
        storageRefreshScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.storageRefreshScheduled = false
            self?.updateStorageUsage()
        }
    }

    private func buildSections() {
        addSection(makeSection(
            title: "Retention",
            rows: [
                makeRow(
                    label: "Maximum items",
                    description: "Oldest unpinned items are removed past this; pinned items are never touched",
                    control: maxItemsPopup
                ),
                makeRow(label: "Auto-clear items older than", control: autoClearPopup)
            ]
        ))

        addSection(makeSection(
            title: "Per-Type Limits",
            rows: [
                makeRow(label: "Text clips", control: maxTextPopup),
                makeRow(label: "Images", control: maxImagesPopup),
                makeRow(label: "Files", control: maxFilesPopup)
            ]
        ))

        addSection(makeSection(
            title: "Actions",
            rows: [
                makeActionRow(
                    title: "Clear unpinned",
                    description: "Remove all unpinned items",
                    buttonTitle: "Clear",
                    action: #selector(clearUnpinned)
                ),
                makeActionRow(
                    title: "Clear all history",
                    description: "Delete everything including pinned",
                    buttonTitle: "Clear All",
                    action: #selector(clearAll),
                    isDestructive: true
                )
            ]
        ))

        addSection(makeSection(
            title: "Storage",
            rows: [
                makeRow(label: "Storage used", control: storageUsedLabel),
                makeActionRow(
                    title: "Storage folder",
                    description: "View files in Finder",
                    buttonTitle: "Show",
                    action: #selector(openStorageFolder)
                )
            ]
        ))
    }

    @objc private func maxItemsChanged() {
        let index = maxItemsPopup.indexOfSelectedItem
        guard maxItemsOptions.indices.contains(index) else { return }
        SettingsStore.shared.maxItems = maxItemsOptions[index]
    }

    @objc private func autoClearChanged() {
        let index = autoClearPopup.indexOfSelectedItem
        guard autoClearOptions.indices.contains(index) else { return }
        SettingsStore.shared.autoClearDays = autoClearOptions[index].days
    }

    @objc private func maxTextItemsChanged() {
        let index = maxTextPopup.indexOfSelectedItem
        guard perTypeOptions.indices.contains(index) else { return }
        SettingsStore.shared.maxTextItems = perTypeOptions[index]
    }

    @objc private func maxImageItemsChanged() {
        let index = maxImagesPopup.indexOfSelectedItem
        guard perTypeOptions.indices.contains(index) else { return }
        SettingsStore.shared.maxImageItems = perTypeOptions[index]
    }

    @objc private func maxFileItemsChanged() {
        let index = maxFilesPopup.indexOfSelectedItem
        guard perTypeOptions.indices.contains(index) else { return }
        SettingsStore.shared.maxFileItems = perTypeOptions[index]
    }

    @objc private func clearUnpinned() {
        confirm(
            "Clear unpinned items?",
            informative: "All items except pinned ones will be removed. This can't be undone.",
            confirmTitle: "Clear",
            destructive: true
        ) {
            NotificationCenter.default.post(name: .settingsDidRequestClearUnpinned, object: nil)
        }
    }

    @objc private func clearAll() {
        confirm(
            "Clear all history?",
            informative: "This removes all items, including pinned ones. This action can't be undone.",
            confirmTitle: "Clear All",
            destructive: true
        ) {
            NotificationCenter.default.post(name: .settingsDidRequestClearAll, object: nil)
        }
    }

    @objc private func openStorageFolder() {
        let url = PersistenceManager.shared.appSupportURL
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    override func applyState() {
        let settings = SettingsStore.shared

        select(settings.maxItems, in: maxItemsPopup, options: maxItemsOptions) { "\($0)" }
        select(settings.maxTextItems, in: maxTextPopup, options: perTypeOptions, format: perTypeTitle)
        select(settings.maxImageItems, in: maxImagesPopup, options: perTypeOptions, format: perTypeTitle)
        select(settings.maxFileItems, in: maxFilesPopup, options: perTypeOptions, format: perTypeTitle)

        if let index = autoClearOptions.firstIndex(where: { $0.days == settings.autoClearDays }) {
            autoClearPopup.selectItem(at: index)
        }

        updateStorageUsage()
    }

    private func updateStorageUsage() {
        // Off the main thread — walking the storage folder can be slow
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let bytes = PersistenceManager.shared.storageUsageBytes()
            let formatter = ByteCountFormatter()
            formatter.countStyle = .file
            let text = formatter.string(fromByteCount: bytes)
            DispatchQueue.main.async {
                self?.storageUsedLabel.stringValue = text
            }
        }
    }
}
