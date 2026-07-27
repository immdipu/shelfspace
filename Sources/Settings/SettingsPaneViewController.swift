import Cocoa

// Flipped view so content starts at the top (macOS default is bottom-up)
private class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

class SettingsPaneViewController: NSViewController {
    private let paneTitle: String
    let paneSymbolName: String

    private let scrollView = NSScrollView()
    private let stackView = NSStackView()

    static let paneWidth: CGFloat = 560
    private static let contentInset = DesignSystem.Spacing.xl
    private static let rowInset: CGFloat = 14

    init(title: String, symbolName: String) {
        self.paneTitle = title
        self.paneSymbolName = symbolName
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let container = FlippedView(frame: NSRect(x: 0, y: 0, width: Self.paneWidth, height: 400))
        container.wantsLayer = true
        container.layer?.backgroundColor = AppColors.background.cgColor
        view = container
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = paneTitle
        setupScrollView()

        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged), name: .settingsDidChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged), name: .settingsDidReset, object: nil)
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    /// Re-reads state from SettingsStore into controls. Subclasses override.
    /// Called on viewWillAppear and whenever settings change anywhere.
    @objc func applyState() {}

    @objc private func settingsChanged() {
        applyState()
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        applyState()
        // Size the window to this pane's content so short panes aren't
        // stranded in a tall fixed window (NSTabViewController animates this)
        view.layoutSubtreeIfNeeded()
        let fittingHeight = stackView.fittingSize.height
        let height = min(max(fittingHeight, 260), 640)
        preferredContentSize = NSSize(width: Self.paneWidth, height: height)
    }

    private func setupScrollView() {
        // Document view (flipped so content flows top-to-bottom)
        let documentView = FlippedView()
        documentView.translatesAutoresizingMaskIntoConstraints = false

        // Stack view holds all sections
        stackView.orientation = .vertical
        stackView.alignment = .leading
        stackView.spacing = DesignSystem.Spacing.lg
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.edgeInsets = NSEdgeInsets(
            top: 20,
            left: Self.contentInset,
            bottom: 20,
            right: Self.contentInset
        )
        documentView.addSubview(stackView)

        // Scroll view setup
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        // Use the app's themed scroller
        let themedScroller = ThemedScroller()
        themedScroller.controlSize = .mini
        themedScroller.knobStyle = .light
        scrollView.verticalScroller = themedScroller
        scrollView.scrollerKnobStyle = .light
        scrollView.scrollerInsets = NSEdgeInsets(top: 4, left: 0, bottom: 4, right: 2)

        // Flipped clip view
        let clipView = FlippedClipView()
        clipView.drawsBackground = false
        scrollView.contentView = clipView
        scrollView.documentView = documentView

        view.addSubview(scrollView)

        NSLayoutConstraint.activate([
            // Scroll view fills parent
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            // Document view width matches scroll view
            documentView.leadingAnchor.constraint(equalTo: clipView.leadingAnchor),
            documentView.trailingAnchor.constraint(equalTo: clipView.trailingAnchor),
            documentView.topAnchor.constraint(equalTo: clipView.topAnchor),

            // Stack view fills document view
            stackView.topAnchor.constraint(equalTo: documentView.topAnchor),
            stackView.leadingAnchor.constraint(equalTo: documentView.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: documentView.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: documentView.bottomAnchor),
        ])
    }

    // MARK: - Section / Row Builders

    func addSection(_ section: NSView) {
        section.translatesAutoresizingMaskIntoConstraints = false
        stackView.addArrangedSubview(section)
        section.widthAnchor.constraint(
            equalTo: stackView.widthAnchor,
            constant: -(Self.contentInset * 2)
        ).isActive = true
    }

    func makeSection(title: String, rows: [NSView]) -> NSView {
        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false

        // Section header
        let headerLabel = NSTextField(labelWithString: title.uppercased())
        headerLabel.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        headerLabel.textColor = AppColors.textTertiary
        headerLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(headerLabel)

        let cardView = makeCard()
        container.addSubview(cardView)

        // Stack to hold rows
        let rowStack = NSStackView()
        rowStack.orientation = .vertical
        rowStack.spacing = 0
        rowStack.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(rowStack)

        // Add rows with separators
        for (index, row) in rows.enumerated() {
            let rowWrapper = NSView()
            rowWrapper.translatesAutoresizingMaskIntoConstraints = false

            row.translatesAutoresizingMaskIntoConstraints = false
            rowWrapper.addSubview(row)

            NSLayoutConstraint.activate([
                row.topAnchor.constraint(equalTo: rowWrapper.topAnchor, constant: 10),
                row.leadingAnchor.constraint(equalTo: rowWrapper.leadingAnchor, constant: Self.rowInset),
                row.trailingAnchor.constraint(equalTo: rowWrapper.trailingAnchor, constant: -Self.rowInset),
                row.bottomAnchor.constraint(equalTo: rowWrapper.bottomAnchor, constant: -10),
            ])

            rowStack.addArrangedSubview(rowWrapper)

            // Inset separator between rows (not merging into the card border)
            if index < rows.count - 1 {
                let sepWrapper = NSView()
                sepWrapper.translatesAutoresizingMaskIntoConstraints = false
                let sep = NSView()
                sep.wantsLayer = true
                sep.layer?.backgroundColor = AppColors.border.cgColor
                sep.translatesAutoresizingMaskIntoConstraints = false
                sepWrapper.addSubview(sep)
                NSLayoutConstraint.activate([
                    sep.leadingAnchor.constraint(equalTo: sepWrapper.leadingAnchor, constant: Self.rowInset),
                    sep.trailingAnchor.constraint(equalTo: sepWrapper.trailingAnchor),
                    sep.topAnchor.constraint(equalTo: sepWrapper.topAnchor),
                    sep.bottomAnchor.constraint(equalTo: sepWrapper.bottomAnchor),
                    sepWrapper.heightAnchor.constraint(equalToConstant: 1),
                ])
                rowStack.addArrangedSubview(sepWrapper)
            }
        }

        NSLayoutConstraint.activate([
            headerLabel.topAnchor.constraint(equalTo: container.topAnchor),
            headerLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 2),

            cardView.topAnchor.constraint(equalTo: headerLabel.bottomAnchor, constant: 6),
            cardView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: container.bottomAnchor),

            rowStack.topAnchor.constraint(equalTo: cardView.topAnchor),
            rowStack.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            rowStack.trailingAnchor.constraint(equalTo: cardView.trailingAnchor),
            rowStack.bottomAnchor.constraint(equalTo: cardView.bottomAnchor),
        ])

        return container
    }

    func makeCard() -> NSView {
        let cardView = NSView()
        cardView.wantsLayer = true
        cardView.layer?.backgroundColor = AppColors.cardBackground.cgColor
        cardView.layer?.cornerRadius = DesignSystem.CornerRadius.md
        cardView.layer?.borderColor = AppColors.border.cgColor
        cardView.layer?.borderWidth = 1
        cardView.translatesAutoresizingMaskIntoConstraints = false
        return cardView
    }

    func makeRow(label: String, control: NSView) -> NSView {
        return makeRow(label: label, description: nil, control: control)
    }

    func makeRow(label: String, description: String?, control: NSView) -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let labelView = NSTextField(labelWithString: label)
        labelView.font = NSFont.systemFont(ofSize: 13)
        labelView.textColor = AppColors.textPrimary
        labelView.lineBreakMode = .byTruncatingTail
        labelView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        labelView.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(labelView)

        control.translatesAutoresizingMaskIntoConstraints = false
        control.setContentHuggingPriority(.required, for: .horizontal)
        control.setContentCompressionResistancePriority(.required, for: .horizontal)
        row.addSubview(control)

        var constraints = [
            labelView.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            control.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            control.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            // Label may never run underneath the control
            control.leadingAnchor.constraint(greaterThanOrEqualTo: labelView.trailingAnchor, constant: DesignSystem.Spacing.md),
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 26),
        ]

        if let description = description {
            let descLabel = NSTextField(wrappingLabelWithString: description)
            descLabel.font = NSFont.systemFont(ofSize: 10)
            descLabel.textColor = AppColors.textTertiary
            descLabel.isSelectable = false
            descLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            descLabel.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(descLabel)
            constraints += [
                labelView.topAnchor.constraint(equalTo: row.topAnchor, constant: 2),
                descLabel.topAnchor.constraint(equalTo: labelView.bottomAnchor, constant: 2),
                descLabel.leadingAnchor.constraint(equalTo: row.leadingAnchor),
                descLabel.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -2),
                control.leadingAnchor.constraint(greaterThanOrEqualTo: descLabel.trailingAnchor, constant: DesignSystem.Spacing.md),
            ]
        } else {
            constraints.append(labelView.centerYAnchor.constraint(equalTo: row.centerYAnchor))
        }

        NSLayoutConstraint.activate(constraints)
        return row
    }

    func makeActionRow(title: String, description: String, buttonTitle: String, action: Selector, isDestructive: Bool = false) -> NSView {
        let button = NSButton(title: buttonTitle, target: self, action: action)
        button.bezelStyle = .rounded
        button.controlSize = .small
        button.font = NSFont.systemFont(ofSize: 11)
        if isDestructive {
            button.contentTintColor = AppColors.error
        }
        return makeRow(label: title, description: description, control: button)
    }

    // MARK: - Helpers

    /// Sheet-based confirmation; `onConfirm` runs only when the first button is chosen.
    func confirm(_ message: String, informative: String, confirmTitle: String, destructive: Bool = false, onConfirm: @escaping () -> Void) {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = informative
        alert.alertStyle = .warning
        let confirmButton = alert.addButton(withTitle: confirmTitle)
        if #available(macOS 11.0, *), destructive {
            confirmButton.hasDestructiveAction = true
        }
        alert.addButton(withTitle: "Cancel")

        if let window = view.window {
            alert.beginSheetModal(for: window) { response in
                if response == .alertFirstButtonReturn { onConfirm() }
            }
        } else if alert.runModal() == .alertFirstButtonReturn {
            onConfirm()
        }
    }

    /// Selects the popup item for `value`; falls back to showing the raw value
    /// instead of silently displaying the wrong preset.
    func select<T: Equatable>(_ value: T, in popup: NSPopUpButton, options: [T], format: (T) -> String) {
        if let index = options.firstIndex(of: value) {
            // Drop a stale custom item if present
            if popup.numberOfItems > options.count {
                popup.removeItem(at: popup.numberOfItems - 1)
            }
            popup.selectItem(at: index)
        } else {
            if popup.numberOfItems == options.count {
                popup.addItem(withTitle: format(value))
            } else {
                popup.item(at: popup.numberOfItems - 1)?.title = format(value)
            }
            popup.selectItem(at: popup.numberOfItems - 1)
        }
    }

    func makeSmallPopup(titles: [String], action: Selector) -> NSPopUpButton {
        let popup = NSPopUpButton()
        popup.controlSize = .small
        popup.font = NSFont.systemFont(ofSize: 11)
        popup.addItems(withTitles: titles)
        popup.target = self
        popup.action = action
        return popup
    }

    func makeSwitch(action: Selector) -> NSSwitch {
        let toggle = NSSwitch()
        toggle.controlSize = .small
        toggle.target = self
        toggle.action = action
        return toggle
    }
}

// Flipped clip view so scroll origin is at the top
private class FlippedClipView: NSClipView {
    override var isFlipped: Bool { true }
}
