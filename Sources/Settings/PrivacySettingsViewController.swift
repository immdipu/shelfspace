import Cocoa
import UniformTypeIdentifiers

final class PrivacySettingsViewController: SettingsPaneViewController {
    private lazy var concealedToggle = makeSwitch(action: #selector(concealedToggled))
    private let excludedAppsStack = NSStackView()

    init() {
        super.init(title: "Privacy", symbolName: "lock.shield")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildSections()
        applyState()
        rebuildExcludedAppsList()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(excludedAppsChanged),
            name: .settingsExcludedAppsChanged,
            object: nil
        )
    }

    private func buildSections() {
        addSection(makeSection(
            title: "Sensitive Content",
            rows: [
                makeRow(
                    label: "Skip passwords and sensitive data",
                    description: "Never capture content that password managers and autofill mark as concealed",
                    control: concealedToggle
                )
            ]
        ))

        excludedAppsStack.orientation = .vertical
        excludedAppsStack.spacing = 0
        excludedAppsStack.translatesAutoresizingMaskIntoConstraints = false

        let addButton = NSButton(title: "Add App…", target: self, action: #selector(addExcludedApp))
        addButton.bezelStyle = .rounded
        addButton.controlSize = .small
        addButton.font = NSFont.systemFont(ofSize: 11)

        addSection(makeSection(
            title: "Excluded Apps",
            rows: [
                makeRow(
                    label: "Never capture from these apps",
                    description: "Anything copied while an excluded app is frontmost is ignored",
                    control: addButton
                ),
                excludedAppsStack
            ]
        ))
    }

    private func rebuildExcludedAppsList() {
        excludedAppsStack.arrangedSubviews.forEach {
            excludedAppsStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        let bundleIDs = SettingsStore.shared.excludedAppBundleIDs
        let names = SettingsStore.shared.excludedAppNames

        if bundleIDs.isEmpty {
            let emptyLabel = NSTextField(labelWithString: "No excluded apps")
            emptyLabel.font = NSFont.systemFont(ofSize: 11)
            emptyLabel.textColor = AppColors.textTertiary
            excludedAppsStack.addArrangedSubview(emptyLabel)
        }

        for (index, bundleID) in bundleIDs.enumerated() {
            let name = index < names.count ? names[index] : bundleID
            excludedAppsStack.addArrangedSubview(makeAppRow(bundleID: bundleID, name: name, index: index))
        }

        // The stack lives inside a section row; make rows span its width
        for rowView in excludedAppsStack.arrangedSubviews where !(rowView is NSTextField) {
            rowView.widthAnchor.constraint(equalTo: excludedAppsStack.widthAnchor).isActive = true
        }

        view.window?.layoutIfNeeded()
    }

    private func makeAppRow(bundleID: String, name: String, index: Int) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let iconView = NSImageView()
        iconView.translatesAutoresizingMaskIntoConstraints = false
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            iconView.image = NSWorkspace.shared.icon(forFile: appURL.path)
        } else {
            iconView.image = NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil)
        }

        let nameLabel = NSTextField(labelWithString: name)
        nameLabel.font = NSFont.systemFont(ofSize: 12)
        nameLabel.textColor = AppColors.textPrimary
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.translatesAutoresizingMaskIntoConstraints = false

        let idLabel = NSTextField(labelWithString: bundleID)
        idLabel.font = NSFont.systemFont(ofSize: 10)
        idLabel.textColor = AppColors.textTertiary
        idLabel.lineBreakMode = .byTruncatingMiddle
        idLabel.translatesAutoresizingMaskIntoConstraints = false

        let removeButton = NSButton(
            image: NSImage(systemSymbolName: "minus.circle", accessibilityDescription: "Remove")!,
            target: self,
            action: #selector(removeExcludedApp(_:))
        )
        removeButton.bezelStyle = .inline
        removeButton.isBordered = false
        removeButton.contentTintColor = AppColors.textSecondary
        removeButton.tag = index
        removeButton.translatesAutoresizingMaskIntoConstraints = false

        row.addSubview(iconView)
        row.addSubview(nameLabel)
        row.addSubview(idLabel)
        row.addSubview(removeButton)

        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(equalToConstant: 40),

            iconView.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            iconView.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 24),
            iconView.heightAnchor.constraint(equalToConstant: 24),

            nameLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: DesignSystem.Spacing.sm),
            nameLabel.topAnchor.constraint(equalTo: row.topAnchor, constant: 5),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: removeButton.leadingAnchor, constant: -DesignSystem.Spacing.sm),

            idLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            idLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 1),
            idLabel.trailingAnchor.constraint(lessThanOrEqualTo: removeButton.leadingAnchor, constant: -DesignSystem.Spacing.sm),

            removeButton.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            removeButton.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            removeButton.widthAnchor.constraint(equalToConstant: 20),
            removeButton.heightAnchor.constraint(equalToConstant: 20),
        ])

        return row
    }

    @objc private func concealedToggled() {
        SettingsStore.shared.skipConcealedContent = concealedToggle.state == .on
    }

    @objc private func excludedAppsChanged() {
        rebuildExcludedAppsList()
    }

    @objc private func addExcludedApp() {
        guard let window = view.window else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Exclude"
        panel.message = "Choose apps whose copies ShelfSpace should ignore"

        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK else { return }
            self?.excludeApps(at: panel.urls)
        }
    }

    private func excludeApps(at urls: [URL]) {
        var bundleIDs = SettingsStore.shared.excludedAppBundleIDs
        var names = SettingsStore.shared.excludedAppNames

        for url in urls {
            guard let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier else { continue }
            guard !bundleIDs.contains(bundleID) else { continue }
            let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? url.deletingPathExtension().lastPathComponent
            bundleIDs.append(bundleID)
            names.append(name)
        }

        SettingsStore.shared.excludedAppNames = names
        SettingsStore.shared.excludedAppBundleIDs = bundleIDs
    }

    @objc private func removeExcludedApp(_ sender: NSButton) {
        var bundleIDs = SettingsStore.shared.excludedAppBundleIDs
        var names = SettingsStore.shared.excludedAppNames
        guard bundleIDs.indices.contains(sender.tag) else { return }
        bundleIDs.remove(at: sender.tag)
        if names.indices.contains(sender.tag) {
            names.remove(at: sender.tag)
        }
        SettingsStore.shared.excludedAppNames = names
        SettingsStore.shared.excludedAppBundleIDs = bundleIDs
    }

    override func applyState() {
        concealedToggle.state = SettingsStore.shared.skipConcealedContent ? .on : .off
    }
}
