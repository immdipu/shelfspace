import Cocoa

class FileShelfItemCell: NSCollectionViewItem {
    static let reuseIdentifier = NSUserInterfaceItemIdentifier("FileShelfItemCell")

    weak var delegate: FileShelfItemCellDelegate?

    // MARK: - Shared State

    var fileItem: FileShelfItem?
    var isHovering = false
    var currentViewMode: DesignSystem.ViewMode = .list
    /// Which constraint set is currently active, so reuse skips the swap
    private var appliedViewMode: DesignSystem.ViewMode?
    var thumbnailLoadToken = UUID()
    var listIconLoadToken = UUID()
    var textLoadToken = UUID()

    // MARK: - Grid Mode Views

    let gridContainer = NSView()
    let previewArea = NSView()
    let thumbnailImageView = NSImageView()
    let textPreviewLabel = NSTextField()
    let fileIconContainer = NSView()
    let fileIconView = NSImageView()
    let fileSizeInPreview = NSTextField()
    let previewTypeIcon = NSImageView()  // Large standalone icon for text/file preview
    let gradientLayer = CAGradientLayer()
    let hoverOverlay = HoverOverlayView()
    let gridActionStack = NSStackView()
    let gridPreviewButton = GridActionButton(symbolName: "eye", label: "Preview")
    let gridCopyButton = GridActionButton(symbolName: "doc.on.doc", label: "Copy")
    let gridPinButton = GridActionButton(symbolName: "pin", label: "Pin")
    let gridDeleteButton = GridActionButton(symbolName: "trash", label: "Delete", isDanger: true)
    let pinBadge = NSView()
    let pinBadgeIcon = NSImageView()
    let gridFooter = NSView()
    let gridTypeIconContainer = NSView()
    let gridTypeIcon = NSImageView()
    let gridNameLabel = NSTextField()
    let gridSizeLabel = NSTextField()
    let gridSourceAppIcon = NSImageView()

    // MARK: - List Mode Views

    let listContainer = NSView()
    let listIconContainer = NSView()
    let listIconView = NSImageView()
    let listIconImageView = NSImageView()
    let listNameLabel = NSTextField()
    let listSubtitleLabel = NSTextField()
    let listActionsContainer = NSStackView()
    let listPreviewButton = ListActionButton(symbolName: "eye", label: "Preview")
    let listCopyButton = ListActionButton(symbolName: "doc.on.doc", label: "Copy")
    let listPinButton = ListActionButton(symbolName: "pin", label: "Pin")
    let listDeleteButton = ListActionButton(symbolName: "trash", label: "Delete", isDanger: true)
    let listPinIndicator = NSImageView()
    let listPinnedBorder = NSView()
    let listSourceAppIcon = NSImageView()

    // MARK: - Constraint Sets

    private var gridConstraints: [NSLayoutConstraint] = []
    private var listConstraints: [NSLayoutConstraint] = []
    
    // Dynamic constraints that change with density
    var previewHeightConstraint: NSLayoutConstraint?
    var footerHeightConstraint: NSLayoutConstraint?

    // MARK: - Initialization

    override func loadView() {
        view = NSView()
        view.wantsLayer = true
        setupGridViews()
        setupListViews()
        setupConstraints()
        setupDragAndDrop()
        // Activate the correct constraint set now that they're populated
        applyViewMode(currentViewMode)
    }

    // MARK: - Grid Setup

    private func setupGridViews() {
        // Grid container: rounded-xl, bg #15151E
        gridContainer.wantsLayer = true
        gridContainer.layer?.cornerRadius = DesignSystem.GridCard.cornerRadius
        gridContainer.layer?.backgroundColor = AppColors.cardBackground.cgColor
        gridContainer.layer?.borderWidth = 1
        gridContainer.layer?.borderColor = AppColors.whiteOverlay4.cgColor
        gridContainer.layer?.masksToBounds = true
        gridContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(gridContainer)

        // Preview area: dynamic height, bg #111119, clips subviews
        previewArea.wantsLayer = true
        previewArea.layer?.backgroundColor = AppColors.previewBackground.cgColor
        previewArea.layer?.masksToBounds = true  // Clip overflowing text/content
        previewArea.translatesAutoresizingMaskIntoConstraints = false
        gridContainer.addSubview(previewArea)

        // Thumbnail for images - default to contain, will be updated by thumbnail style setting
        thumbnailImageView.imageScaling = .scaleProportionallyUpOrDown
        thumbnailImageView.imageAlignment = .alignCenter
        thumbnailImageView.translatesAutoresizingMaskIntoConstraints = false
        thumbnailImageView.isHidden = true
        previewArea.addSubview(thumbnailImageView)

        // Text preview for text items — show actual text content with wrapping
        textPreviewLabel.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        textPreviewLabel.textColor = AppColors.textPrimary
        textPreviewLabel.isEditable = false
        textPreviewLabel.isSelectable = false
        textPreviewLabel.isBordered = false
        textPreviewLabel.drawsBackground = false
        textPreviewLabel.usesSingleLineMode = false
        textPreviewLabel.cell?.wraps = true
        textPreviewLabel.cell?.isScrollable = false
        textPreviewLabel.maximumNumberOfLines = 0  // Unlimited lines, clipped by preview bounds
        textPreviewLabel.lineBreakMode = .byWordWrapping
        textPreviewLabel.cell?.lineBreakMode = .byWordWrapping
        textPreviewLabel.cell?.truncatesLastVisibleLine = true
        textPreviewLabel.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        textPreviewLabel.setContentHuggingPriority(.defaultLow, for: .vertical)
        textPreviewLabel.translatesAutoresizingMaskIntoConstraints = false
        textPreviewLabel.isHidden = true
        previewArea.addSubview(textPreviewLabel)

        // File icon for file items (centered icon in preview)
        fileIconContainer.wantsLayer = true
        fileIconContainer.layer?.backgroundColor = AppColors.accentIconBg.cgColor
        fileIconContainer.layer?.cornerRadius = 8
        fileIconContainer.translatesAutoresizingMaskIntoConstraints = false
        fileIconContainer.isHidden = true
        previewArea.addSubview(fileIconContainer)

        fileIconView.contentTintColor = AppColors.accent
        fileIconView.imageScaling = .scaleProportionallyUpOrDown
        fileIconView.translatesAutoresizingMaskIntoConstraints = false
        fileIconContainer.addSubview(fileIconView)

        fileSizeInPreview.font = DesignSystem.Typography.small
        fileSizeInPreview.textColor = AppColors.textDim
        fileSizeInPreview.alignment = .center
        fileSizeInPreview.isEditable = false
        fileSizeInPreview.isBordered = false
        fileSizeInPreview.drawsBackground = false
        fileSizeInPreview.translatesAutoresizingMaskIntoConstraints = false
        fileSizeInPreview.isHidden = true
        previewArea.addSubview(fileSizeInPreview)

        // Large standalone type icon for text/file preview
        previewTypeIcon.imageScaling = .scaleProportionallyUpOrDown
        previewTypeIcon.contentTintColor = AppColors.accent
        previewTypeIcon.translatesAutoresizingMaskIntoConstraints = false
        previewTypeIcon.isHidden = true
        previewTypeIcon.wantsLayer = true
        previewArea.addSubview(previewTypeIcon)

        // Gradient fade at bottom of preview
        gradientLayer.colors = [NSColor.clear.cgColor, AppColors.cardBackground.cgColor]
        gradientLayer.startPoint = CGPoint(x: 0.5, y: 0)
        gradientLayer.endPoint = CGPoint(x: 0.5, y: 1)
        previewArea.layer?.addSublayer(gradientLayer)

        // Hover overlay with blur
        hoverOverlay.wantsLayer = true
        hoverOverlay.layer?.backgroundColor = AppColors.hoverOverlay.cgColor
        hoverOverlay.alphaValue = 0
        hoverOverlay.translatesAutoresizingMaskIntoConstraints = false
        previewArea.addSubview(hoverOverlay)

        // Grid action buttons inside hover overlay (stack keeps row centered
        // when the preview button is hidden)
        gridActionStack.orientation = .horizontal
        gridActionStack.spacing = 8
        gridActionStack.translatesAutoresizingMaskIntoConstraints = false
        hoverOverlay.addSubview(gridActionStack)
        for button in [gridPreviewButton, gridCopyButton, gridPinButton, gridDeleteButton] {
            button.translatesAutoresizingMaskIntoConstraints = false
            gridActionStack.addArrangedSubview(button)
        }
        gridPreviewButton.target = self
        gridPreviewButton.action = #selector(previewClicked)
        gridCopyButton.target = self
        gridCopyButton.action = #selector(copyClicked)
        gridPinButton.target = self
        gridPinButton.action = #selector(pinClicked)
        gridDeleteButton.target = self
        gridDeleteButton.action = #selector(deleteClicked)

        // Pin badge (top-right, only visible when pinned and not hovered)
        pinBadge.wantsLayer = true
        pinBadge.layer?.backgroundColor = AppColors.accentBorder.cgColor
        pinBadge.layer?.cornerRadius = 10
        pinBadge.isHidden = true
        pinBadge.translatesAutoresizingMaskIntoConstraints = false
        previewArea.addSubview(pinBadge)

        if let pinIcon = NSImage(systemSymbolName: "pin.fill", accessibilityDescription: "Pinned") {
            let config = NSImage.SymbolConfiguration(pointSize: 10, weight: .regular)
            pinBadgeIcon.image = pinIcon.withSymbolConfiguration(config)
        }
        pinBadgeIcon.contentTintColor = AppColors.accent
        pinBadgeIcon.translatesAutoresizingMaskIntoConstraints = false
        pinBadge.addSubview(pinBadgeIcon)

        // Footer: type icon + name + size
        gridFooter.translatesAutoresizingMaskIntoConstraints = false
        gridContainer.addSubview(gridFooter)

        gridTypeIconContainer.wantsLayer = true
        gridTypeIconContainer.layer?.backgroundColor = AppColors.accentIconBg.cgColor
        gridTypeIconContainer.layer?.cornerRadius = DesignSystem.CornerRadius.sm
        gridTypeIconContainer.translatesAutoresizingMaskIntoConstraints = false
        gridFooter.addSubview(gridTypeIconContainer)

        gridTypeIcon.contentTintColor = AppColors.accent
        gridTypeIcon.imageScaling = .scaleProportionallyUpOrDown
        gridTypeIcon.translatesAutoresizingMaskIntoConstraints = false
        gridTypeIconContainer.addSubview(gridTypeIcon)

        gridNameLabel.font = DesignSystem.Typography.body
        gridNameLabel.textColor = AppColors.textPrimary
        gridNameLabel.lineBreakMode = .byTruncatingTail
        gridNameLabel.maximumNumberOfLines = 1
        gridNameLabel.cell?.lineBreakMode = .byTruncatingTail
        gridNameLabel.cell?.truncatesLastVisibleLine = true
        gridNameLabel.isEditable = false
        gridNameLabel.isBordered = false
        gridNameLabel.drawsBackground = false
        gridNameLabel.translatesAutoresizingMaskIntoConstraints = false
        gridFooter.addSubview(gridNameLabel)

        gridSizeLabel.font = DesignSystem.Typography.small
        gridSizeLabel.textColor = AppColors.textDim
        gridSizeLabel.lineBreakMode = .byTruncatingTail
        gridSizeLabel.maximumNumberOfLines = 1
        gridSizeLabel.isEditable = false
        gridSizeLabel.isBordered = false
        gridSizeLabel.drawsBackground = false
        gridSizeLabel.translatesAutoresizingMaskIntoConstraints = false
        gridFooter.addSubview(gridSizeLabel)

        // Source app icon (bottom-right of footer)
        gridSourceAppIcon.imageScaling = .scaleProportionallyUpOrDown
        gridSourceAppIcon.isHidden = true
        gridSourceAppIcon.translatesAutoresizingMaskIntoConstraints = false
        gridFooter.addSubview(gridSourceAppIcon)
    }

    // MARK: - List Setup

    private func setupListViews() {
        // List container: transparent bg, hover #1A1A24
        listContainer.wantsLayer = true
        listContainer.layer?.backgroundColor = NSColor.clear.cgColor
        listContainer.layer?.cornerRadius = 8
        listContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(listContainer)

        // Pinned left border
        listPinnedBorder.wantsLayer = true
        listPinnedBorder.layer?.backgroundColor = AppColors.accent.cgColor
        listPinnedBorder.isHidden = true
        listPinnedBorder.translatesAutoresizingMaskIntoConstraints = false
        listContainer.addSubview(listPinnedBorder)

        // Type icon: 36x36 rounded-md bg #1E1E28
        listIconContainer.wantsLayer = true
        listIconContainer.layer?.backgroundColor = AppColors.backgroundTertiary.cgColor
        listIconContainer.layer?.cornerRadius = DesignSystem.ListCard.iconCornerRadius
        listIconContainer.layer?.masksToBounds = true
        listIconContainer.translatesAutoresizingMaskIntoConstraints = false
        listContainer.addSubview(listIconContainer)

        listIconView.contentTintColor = AppColors.accent
        listIconView.imageScaling = .scaleProportionallyUpOrDown
        listIconView.translatesAutoresizingMaskIntoConstraints = false
        listIconContainer.addSubview(listIconView)

        listIconImageView.imageScaling = .scaleProportionallyUpOrDown
        listIconImageView.imageAlignment = .alignCenter
        listIconImageView.translatesAutoresizingMaskIntoConstraints = false
        listIconImageView.isHidden = true
        listIconContainer.addSubview(listIconImageView)

        // Name label: 13px medium #EBEBEF
        listNameLabel.font = DesignSystem.Typography.subtitle
        listNameLabel.textColor = AppColors.textPrimary
        listNameLabel.lineBreakMode = .byTruncatingTail
        listNameLabel.maximumNumberOfLines = 1
        listNameLabel.cell?.lineBreakMode = .byTruncatingTail
        listNameLabel.cell?.truncatesLastVisibleLine = true
        listNameLabel.isEditable = false
        listNameLabel.isBordered = false
        listNameLabel.drawsBackground = false
        listNameLabel.translatesAutoresizingMaskIntoConstraints = false
        listContainer.addSubview(listNameLabel)

        // Subtitle: 11px mono #71717A
        listSubtitleLabel.font = DesignSystem.Typography.monoSmall
        listSubtitleLabel.textColor = AppColors.textTertiary
        listSubtitleLabel.lineBreakMode = .byTruncatingTail
        listSubtitleLabel.maximumNumberOfLines = 1
        listSubtitleLabel.isEditable = false
        listSubtitleLabel.isBordered = false
        listSubtitleLabel.drawsBackground = false
        listSubtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        listContainer.addSubview(listSubtitleLabel)

        // Action buttons container (only visible on hover)
        listActionsContainer.orientation = .horizontal
        listActionsContainer.spacing = 4
        listActionsContainer.translatesAutoresizingMaskIntoConstraints = false
        listActionsContainer.alphaValue = 0
        listContainer.addSubview(listActionsContainer)

        for button in [listPreviewButton, listCopyButton, listPinButton, listDeleteButton] {
            button.translatesAutoresizingMaskIntoConstraints = false
            listActionsContainer.addArrangedSubview(button)
        }
        listPreviewButton.target = self
        listPreviewButton.action = #selector(previewClicked)
        listCopyButton.target = self
        listCopyButton.action = #selector(copyClicked)
        listPinButton.target = self
        listPinButton.action = #selector(pinClicked)
        listDeleteButton.target = self
        listDeleteButton.action = #selector(deleteClicked)

        // Pin indicator (only visible when pinned and NOT hovered)
        if let pinIcon = NSImage(systemSymbolName: "pin.fill", accessibilityDescription: "Pinned") {
            let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .regular)
            listPinIndicator.image = pinIcon.withSymbolConfiguration(config)
        }
        listPinIndicator.contentTintColor = AppColors.accent
        listPinIndicator.isHidden = true
        listPinIndicator.translatesAutoresizingMaskIntoConstraints = false
        listContainer.addSubview(listPinIndicator)

        // Source app icon (right side, hidden while hovering like the pin)
        listSourceAppIcon.imageScaling = .scaleProportionallyUpOrDown
        listSourceAppIcon.isHidden = true
        listSourceAppIcon.translatesAutoresizingMaskIntoConstraints = false
        listContainer.addSubview(listSourceAppIcon)
    }

    // MARK: - Constraints

    private func setupConstraints() {
        // Create dynamic height constraints (will be updated per density)
        let density = GridDensityManager.shared.currentDensity
        let previewH = previewArea.heightAnchor.constraint(equalToConstant: density.previewHeight)
        let footerH = gridFooter.heightAnchor.constraint(equalToConstant: density.footerHeight)
        previewHeightConstraint = previewH
        footerHeightConstraint = footerH

        // Grid constraints
        gridConstraints = [
            gridContainer.topAnchor.constraint(equalTo: view.topAnchor),
            gridContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            gridContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            gridContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            // Preview area: top-pinned, dynamic height
            previewArea.topAnchor.constraint(equalTo: gridContainer.topAnchor),
            previewArea.leadingAnchor.constraint(equalTo: gridContainer.leadingAnchor),
            previewArea.trailingAnchor.constraint(equalTo: gridContainer.trailingAnchor),
            previewH,

            // Footer: bottom-pinned, dynamic height
            gridFooter.leadingAnchor.constraint(equalTo: gridContainer.leadingAnchor),
            gridFooter.trailingAnchor.constraint(equalTo: gridContainer.trailingAnchor),
            gridFooter.bottomAnchor.constraint(equalTo: gridContainer.bottomAnchor),
            footerH,

            // Thumbnail fills preview
            thumbnailImageView.topAnchor.constraint(equalTo: previewArea.topAnchor),
            thumbnailImageView.leadingAnchor.constraint(equalTo: previewArea.leadingAnchor),
            thumbnailImageView.trailingAnchor.constraint(equalTo: previewArea.trailingAnchor),
            thumbnailImageView.bottomAnchor.constraint(equalTo: previewArea.bottomAnchor),

            // Text preview — fill the preview area (clipped by previewArea bounds)
            textPreviewLabel.topAnchor.constraint(equalTo: previewArea.topAnchor, constant: 8),
            textPreviewLabel.leadingAnchor.constraint(equalTo: previewArea.leadingAnchor, constant: 10),
            textPreviewLabel.trailingAnchor.constraint(equalTo: previewArea.trailingAnchor, constant: -10),
            textPreviewLabel.bottomAnchor.constraint(equalTo: previewArea.bottomAnchor, constant: -4),

            // File/Text icon in preview (bigger, more visible)
            fileIconContainer.centerXAnchor.constraint(equalTo: previewArea.centerXAnchor),
            fileIconContainer.centerYAnchor.constraint(equalTo: previewArea.centerYAnchor, constant: -6),
            fileIconContainer.widthAnchor.constraint(equalToConstant: 48),
            fileIconContainer.heightAnchor.constraint(equalToConstant: 48),
            fileIconView.centerXAnchor.constraint(equalTo: fileIconContainer.centerXAnchor),
            fileIconView.centerYAnchor.constraint(equalTo: fileIconContainer.centerYAnchor),
            fileIconView.widthAnchor.constraint(equalToConstant: 26),
            fileIconView.heightAnchor.constraint(equalToConstant: 26),
            fileSizeInPreview.centerXAnchor.constraint(equalTo: previewArea.centerXAnchor),
            fileSizeInPreview.topAnchor.constraint(equalTo: fileIconContainer.bottomAnchor, constant: 8),

            // Large standalone preview type icon
            previewTypeIcon.centerXAnchor.constraint(equalTo: previewArea.centerXAnchor),
            previewTypeIcon.centerYAnchor.constraint(equalTo: previewArea.centerYAnchor),
            previewTypeIcon.widthAnchor.constraint(equalToConstant: 40),
            previewTypeIcon.heightAnchor.constraint(equalToConstant: 40),

            // Hover overlay fills preview
            hoverOverlay.topAnchor.constraint(equalTo: previewArea.topAnchor),
            hoverOverlay.leadingAnchor.constraint(equalTo: previewArea.leadingAnchor),
            hoverOverlay.trailingAnchor.constraint(equalTo: previewArea.trailingAnchor),
            hoverOverlay.bottomAnchor.constraint(equalTo: previewArea.bottomAnchor),

            // Grid action buttons centered in overlay, gap-2 (8px)
            gridActionStack.centerXAnchor.constraint(equalTo: hoverOverlay.centerXAnchor),
            gridActionStack.centerYAnchor.constraint(equalTo: hoverOverlay.centerYAnchor),
            gridPreviewButton.widthAnchor.constraint(equalToConstant: DesignSystem.ActionButton.gridSize),
            gridPreviewButton.heightAnchor.constraint(equalToConstant: DesignSystem.ActionButton.gridSize),
            gridPinButton.widthAnchor.constraint(equalToConstant: DesignSystem.ActionButton.gridSize),
            gridPinButton.heightAnchor.constraint(equalToConstant: DesignSystem.ActionButton.gridSize),
            gridCopyButton.widthAnchor.constraint(equalToConstant: DesignSystem.ActionButton.gridSize),
            gridCopyButton.heightAnchor.constraint(equalToConstant: DesignSystem.ActionButton.gridSize),
            gridDeleteButton.widthAnchor.constraint(equalToConstant: DesignSystem.ActionButton.gridSize),
            gridDeleteButton.heightAnchor.constraint(equalToConstant: DesignSystem.ActionButton.gridSize),

            // Pin badge: top-right, 20x20
            pinBadge.topAnchor.constraint(equalTo: previewArea.topAnchor, constant: 8),
            pinBadge.trailingAnchor.constraint(equalTo: previewArea.trailingAnchor, constant: -8),
            pinBadge.widthAnchor.constraint(equalToConstant: 20),
            pinBadge.heightAnchor.constraint(equalToConstant: 20),
            pinBadgeIcon.centerXAnchor.constraint(equalTo: pinBadge.centerXAnchor),
            pinBadgeIcon.centerYAnchor.constraint(equalTo: pinBadge.centerYAnchor),

            // Type icon in footer: 24x24
            gridTypeIconContainer.leadingAnchor.constraint(equalTo: gridFooter.leadingAnchor, constant: 12),
            gridTypeIconContainer.centerYAnchor.constraint(equalTo: gridFooter.centerYAnchor),
            gridTypeIconContainer.widthAnchor.constraint(equalToConstant: 24),
            gridTypeIconContainer.heightAnchor.constraint(equalToConstant: 24),
            gridTypeIcon.centerXAnchor.constraint(equalTo: gridTypeIconContainer.centerXAnchor),
            gridTypeIcon.centerYAnchor.constraint(equalTo: gridTypeIconContainer.centerYAnchor),
            gridTypeIcon.widthAnchor.constraint(equalToConstant: 12),
            gridTypeIcon.heightAnchor.constraint(equalToConstant: 12),

            // Source app icon: 16x16 at footer trailing
            gridSourceAppIcon.trailingAnchor.constraint(equalTo: gridFooter.trailingAnchor, constant: -8),
            gridSourceAppIcon.centerYAnchor.constraint(equalTo: gridFooter.centerYAnchor),
            gridSourceAppIcon.widthAnchor.constraint(equalToConstant: 16),
            gridSourceAppIcon.heightAnchor.constraint(equalToConstant: 16),

            // Name and size in footer
            gridNameLabel.leadingAnchor.constraint(equalTo: gridTypeIconContainer.trailingAnchor, constant: 8),
            gridNameLabel.trailingAnchor.constraint(equalTo: gridSourceAppIcon.leadingAnchor, constant: -6),
            gridNameLabel.topAnchor.constraint(equalTo: gridFooter.topAnchor, constant: 6),

            gridSizeLabel.leadingAnchor.constraint(equalTo: gridTypeIconContainer.trailingAnchor, constant: 8),
            gridSizeLabel.trailingAnchor.constraint(equalTo: gridSourceAppIcon.leadingAnchor, constant: -6),
            gridSizeLabel.topAnchor.constraint(equalTo: gridNameLabel.bottomAnchor, constant: 1),
        ]

        // List constraints
        listConstraints = [
            listContainer.topAnchor.constraint(equalTo: view.topAnchor),
            listContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            listContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            listContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            // Pinned border: 2px left
            listPinnedBorder.leadingAnchor.constraint(equalTo: listContainer.leadingAnchor),
            listPinnedBorder.topAnchor.constraint(equalTo: listContainer.topAnchor),
            listPinnedBorder.bottomAnchor.constraint(equalTo: listContainer.bottomAnchor),
            listPinnedBorder.widthAnchor.constraint(equalToConstant: 2),

            // Icon: 36x36, leading 12, centered
            listIconContainer.leadingAnchor.constraint(equalTo: listContainer.leadingAnchor, constant: 12),
            listIconContainer.centerYAnchor.constraint(equalTo: listContainer.centerYAnchor),
            listIconContainer.widthAnchor.constraint(equalToConstant: 36),
            listIconContainer.heightAnchor.constraint(equalToConstant: 36),
            listIconView.centerXAnchor.constraint(equalTo: listIconContainer.centerXAnchor),
            listIconView.centerYAnchor.constraint(equalTo: listIconContainer.centerYAnchor),
            listIconView.widthAnchor.constraint(equalToConstant: 16),
            listIconView.heightAnchor.constraint(equalToConstant: 16),
            listIconImageView.topAnchor.constraint(equalTo: listIconContainer.topAnchor),
            listIconImageView.leadingAnchor.constraint(equalTo: listIconContainer.leadingAnchor),
            listIconImageView.trailingAnchor.constraint(equalTo: listIconContainer.trailingAnchor),
            listIconImageView.bottomAnchor.constraint(equalTo: listIconContainer.bottomAnchor),

            // Name: gap-3 (12px) from icon
            listNameLabel.leadingAnchor.constraint(equalTo: listIconContainer.trailingAnchor, constant: 12),
            listNameLabel.topAnchor.constraint(equalTo: listContainer.topAnchor, constant: 8),
            listNameLabel.trailingAnchor.constraint(lessThanOrEqualTo: listActionsContainer.leadingAnchor, constant: -8),

            // Subtitle
            listSubtitleLabel.leadingAnchor.constraint(equalTo: listIconContainer.trailingAnchor, constant: 12),
            listSubtitleLabel.topAnchor.constraint(equalTo: listNameLabel.bottomAnchor, constant: 2),
            listSubtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: listActionsContainer.leadingAnchor, constant: -8),

            // Actions container (right side)
            listActionsContainer.trailingAnchor.constraint(equalTo: listContainer.trailingAnchor, constant: -12),
            listActionsContainer.centerYAnchor.constraint(equalTo: listContainer.centerYAnchor),
            listActionsContainer.heightAnchor.constraint(equalToConstant: 28),

            // List action buttons: 28x28
            listPreviewButton.widthAnchor.constraint(equalToConstant: 28),
            listPreviewButton.heightAnchor.constraint(equalToConstant: 28),
            listCopyButton.widthAnchor.constraint(equalToConstant: 28),
            listCopyButton.heightAnchor.constraint(equalToConstant: 28),
            listPinButton.widthAnchor.constraint(equalToConstant: 28),
            listPinButton.heightAnchor.constraint(equalToConstant: 28),
            listDeleteButton.widthAnchor.constraint(equalToConstant: 28),
            listDeleteButton.heightAnchor.constraint(equalToConstant: 28),

            // Pin indicator (right side, visible when pinned + not hovered)
            listPinIndicator.trailingAnchor.constraint(equalTo: listContainer.trailingAnchor, constant: -12),
            listPinIndicator.centerYAnchor.constraint(equalTo: listContainer.centerYAnchor),
            listPinIndicator.widthAnchor.constraint(equalToConstant: 14),
            listPinIndicator.heightAnchor.constraint(equalToConstant: 14),

            // Source app icon: left of pin indicator, hidden while hovering
            listSourceAppIcon.trailingAnchor.constraint(equalTo: listPinIndicator.leadingAnchor, constant: -6),
            listSourceAppIcon.centerYAnchor.constraint(equalTo: listContainer.centerYAnchor),
            listSourceAppIcon.widthAnchor.constraint(equalToConstant: 16),
            listSourceAppIcon.heightAnchor.constraint(equalToConstant: 16),
        ]
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        fileItem = nil
        // Invalidate any in-flight async thumbnail/text loads for the old item
        thumbnailLoadToken = UUID()
        listIconLoadToken = UUID()
        textLoadToken = UUID()
        // Drop leftover animations (open cascade, copy pulse) from the old use
        view.layer?.removeAllAnimations()
        gridContainer.layer?.removeAllAnimations()
        listContainer.layer?.removeAllAnimations()
    }

    func applyViewMode(_ mode: DesignSystem.ViewMode) {
        currentViewMode = mode
        guard appliedViewMode != mode else { return }
        appliedViewMode = mode

        if mode == .grid {
            NSLayoutConstraint.deactivate(listConstraints)
            listContainer.isHidden = true
            gridContainer.isHidden = false
            NSLayoutConstraint.activate(gridConstraints)
        } else {
            NSLayoutConstraint.deactivate(gridConstraints)
            gridContainer.isHidden = true
            listContainer.isHidden = false
            NSLayoutConstraint.activate(listConstraints)
        }
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        // Update gradient layer frame
        let gradientHeight: CGFloat = 24
        gradientLayer.frame = CGRect(
            x: 0,
            y: previewArea.bounds.height - gradientHeight,
            width: previewArea.bounds.width,
            height: gradientHeight
        )

        if previewArea.bounds.width > 0 {
            textPreviewLabel.preferredMaxLayoutWidth = previewArea.bounds.width - 20
        }
    }

    // MARK: - Actions

    @objc func copyClicked() {
        guard let item = fileItem else { return }
        let button: ActionButtonFeedback = (currentViewMode == .grid) ? gridCopyButton : listCopyButton
        button.playCopyFeedback(duration: 0.6)
        playCopyPulse()
        delegate?.fileShelfItemCell(self, didRequestCopyItem: item)
    }

    @objc func previewClicked() {
        guard let item = fileItem else { return }
        delegate?.fileShelfItemCell(self, didRequestPreviewItem: item)
    }

    /// Subtle accent flash on the card confirming a copy
    func playCopyPulse() {
        let targetLayer = (currentViewMode == .grid) ? gridContainer.layer : listContainer.layer
        guard let layer = targetLayer else { return }
        let flash = CABasicAnimation(keyPath: "backgroundColor")
        flash.fromValue = layer.backgroundColor
        flash.toValue = AppColors.accent.withAlphaComponent(0.12).cgColor
        flash.duration = 0.18
        flash.autoreverses = true
        flash.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(flash, forKey: "copyPulse")
    }

    /// Plays the copy confirmation on the visible button + card (used by keyboard copy)
    func playCopyFeedback() {
        let button: ActionButtonFeedback = (currentViewMode == .grid) ? gridCopyButton : listCopyButton
        button.playCopyFeedback(duration: 0.6)
        playCopyPulse()
    }

    @objc func pinClicked() {
        guard let item = fileItem else { return }
        let button: ActionButtonFeedback = (currentViewMode == .grid) ? gridPinButton : listPinButton
        button.playPinFeedback()
        delegate?.fileShelfItemCell(self, didTogglePinItem: item)
        updatePinState()
    }

    @objc func deleteClicked() {
        guard let item = fileItem else { return }
        let button: ActionButtonFeedback = (currentViewMode == .grid) ? gridDeleteButton : listDeleteButton
        button.playDeleteFeedback()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self else { return }
            self.delegate?.fileShelfItemCell(self, didRequestDeleteItem: item)
        }
    }

    private func updatePinState() {
        guard let item = fileItem else { return }
        let pinImageName = item.isPinned ? "pin.fill" : "pin"

        // Grid pin button
        gridPinButton.updateIcon(symbolName: pinImageName)
        gridPinButton.setActionActive(item.isPinned)

        // List pin button
        listPinButton.updateIcon(symbolName: pinImageName)
        listPinButton.setActionActive(item.isPinned)

        // Pin badge (grid)
        pinBadge.isHidden = !item.isPinned || isHovering

        // Pin indicator (list)
        listPinIndicator.isHidden = !item.isPinned || isHovering

        // Pinned border (list)
        listPinnedBorder.isHidden = !item.isPinned

        // Grid pinned border
        if item.isPinned {
            gridContainer.layer?.borderColor = AppColors.accentPinnedBorder.cgColor
        } else {
            gridContainer.layer?.borderColor = AppColors.whiteOverlay4.cgColor
        }
    }

    private func setupDragAndDrop() {
        view.registerForDraggedTypes([.fileURL])
    }

    // Legacy compatibility
    let nameLabel = NSTextField()
    let sizeLabel = NSTextField()
    let actionBar = NSView()
    let copyButton = NSButton()
    let pinButton = NSButton()
    let deleteButton = NSButton()
    let pinnedIndicator = NSView()
    let containerView = NSView()

    func updateActionBarAppearance(hovered: Bool) {}
    func updatePinnedAppearance(isPinned: Bool) {}
}

// MARK: - Dragging Source

extension FileShelfItemCell: NSDraggingSource {
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        return .copy
    }
}

// MARK: - Hover Overlay (passes through mouse events when transparent)

class HoverOverlayView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        // Only intercept clicks when overlay is visible
        if alphaValue < 0.1 { return nil }
        return super.hitTest(point)
    }
}

protocol ActionButtonFeedback: AnyObject {
    func playCopyFeedback(duration: TimeInterval)
    func playPinFeedback()
    func playDeleteFeedback()
}

// MARK: - Grid Action Button (square)

class GridActionButton: NSButton, ActionButtonFeedback {
    private var trackingArea: NSTrackingArea?
    private var isButtonHovered = false
    private var isDanger = false
    private var isActionActive = false
    private var isShowingSuccess = false
    private var currentSymbolName: String
    private var successToken = UUID()

    init(symbolName: String, label: String, isDanger: Bool = false) {
        self.isDanger = isDanger
        self.currentSymbolName = symbolName
        super.init(frame: .zero)
        if let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: label) {
            let config = NSImage.SymbolConfiguration(pointSize: 11, weight: .regular)
            self.image = img.withSymbolConfiguration(config)
        }
        setupButton()
    }

    required init?(coder: NSCoder) {
        self.currentSymbolName = "questionmark"
        super.init(coder: coder)
        setupButton()
    }

    private func setupButton() {
        isBordered = false
        bezelStyle = .shadowlessSquare
        imagePosition = .imageOnly
        wantsLayer = true
        layer?.cornerRadius = DesignSystem.ActionButton.gridCornerRadius
        layer?.backgroundColor = AppColors.whiteOverlay8.cgColor
        layer?.borderWidth = 1
        layer?.borderColor = AppColors.whiteOverlay6.cgColor
        layer?.masksToBounds = true
        contentTintColor = AppColors.textLight
        focusRingType = .none
        setContentHuggingPriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .vertical)
    }

    func updateIcon(symbolName: String) {
        currentSymbolName = symbolName
        if isShowingSuccess { return }
        if let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
            let config = NSImage.SymbolConfiguration(pointSize: 11, weight: .regular)
            self.image = img.withSymbolConfiguration(config)
        }
    }

    override var intrinsicContentSize: NSSize {
        return NSSize(width: DesignSystem.ActionButton.gridSize, height: DesignSystem.ActionButton.gridSize)
    }

    override var alignmentRectInsets: NSEdgeInsets {
        return NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
    }

    func setActionActive(_ active: Bool) {
        isActionActive = active
        applyCurrentStateColors()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area = trackingArea { removeTrackingArea(area) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        isButtonHovered = true
        applyCurrentStateColors()
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        isButtonHovered = false
        applyCurrentStateColors()
    }

    func playCopyFeedback(duration: TimeInterval = 0.6) {
        let token = UUID()
        successToken = token
        isShowingSuccess = true

        if let img = NSImage(systemSymbolName: "checkmark", accessibilityDescription: "Done") {
            let config = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
            AnimationHelper.crossfade(layer: layer ?? CALayer(), duration: 0.12)
            self.image = img.withSymbolConfiguration(config)
        }

        applyCurrentStateColors()

        if let layer = layer {
            let bounce = CAKeyframeAnimation(keyPath: "transform.scale")
            bounce.values = [1.0, 1.12, 0.97, 1.0]
            bounce.duration = 0.35
            bounce.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(bounce, forKey: "successBounce")
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            guard let self = self, self.successToken == token else { return }
            self.isShowingSuccess = false
            self.updateIcon(symbolName: self.currentSymbolName)
            self.applyCurrentStateColors()
        }
    }

    func playPinFeedback() {
        if isShowingSuccess { return }
        if let layer = layer {
            let bounce = CAKeyframeAnimation(keyPath: "transform.scale")
            bounce.values = [1.0, 1.1, 0.98, 1.0]
            bounce.duration = 0.25
            bounce.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(bounce, forKey: "pinBounce")

            let flash = CABasicAnimation(keyPath: "backgroundColor")
            flash.fromValue = layer.backgroundColor
            flash.toValue = AppColors.accent.withAlphaComponent(0.25).cgColor
            flash.duration = 0.12
            flash.autoreverses = true
            flash.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(flash, forKey: "pinFlash")
        }
    }

    func playDeleteFeedback() {
        if isShowingSuccess { return }
        if let layer = layer {
            let flash = CABasicAnimation(keyPath: "backgroundColor")
            flash.fromValue = layer.backgroundColor
            flash.toValue = AppColors.error.withAlphaComponent(0.25).cgColor
            flash.duration = 0.12
            flash.autoreverses = true
            flash.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(flash, forKey: "deleteFlash")

            let shake = CAKeyframeAnimation(keyPath: "transform.translation.x")
            shake.values = [0, -2, 2, -1, 1, 0]
            shake.duration = 0.2
            shake.timingFunction = CAMediaTimingFunction(name: .linear)
            layer.add(shake, forKey: "deleteShake")
        }
    }

    private func applyCurrentStateColors() {
        if isButtonHovered {
            if isDanger {
                layer?.backgroundColor = AppColors.error.withAlphaComponent(0.2).cgColor
            } else {
                layer?.backgroundColor = AppColors.accent.withAlphaComponent(0.2).cgColor
            }
        } else {
            layer?.backgroundColor = AppColors.whiteOverlay8.cgColor
        }

        if isShowingSuccess {
            contentTintColor = AppColors.success
            return
        }

        if isButtonHovered {
            contentTintColor = isDanger ? AppColors.error : AppColors.accentLight
        } else {
            contentTintColor = isActionActive ? AppColors.accent : AppColors.textLight
        }
    }
}

// MARK: - List Action Button (28x28, transparent bg)

class ListActionButton: NSButton, ActionButtonFeedback {
    private var trackingArea: NSTrackingArea?
    private var isButtonHovered = false
    private var isDanger = false
    private var isActionActive = false
    private var isShowingSuccess = false
    private var currentSymbolName: String
    private var successToken = UUID()

    init(symbolName: String, label: String, isDanger: Bool = false) {
        self.isDanger = isDanger
        self.currentSymbolName = symbolName
        super.init(frame: .zero)
        if let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: label) {
            let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
            self.image = img.withSymbolConfiguration(config)
        }
        setupButton()
    }

    required init?(coder: NSCoder) {
        self.currentSymbolName = "questionmark"
        super.init(coder: coder)
        setupButton()
    }

    private func setupButton() {
        isBordered = false
        bezelStyle = .shadowlessSquare
        imagePosition = .imageOnly
        wantsLayer = true
        layer?.cornerRadius = DesignSystem.ActionButton.listCornerRadius
        layer?.backgroundColor = NSColor.clear.cgColor
        contentTintColor = AppColors.textTertiary
    }

    func updateIcon(symbolName: String) {
        currentSymbolName = symbolName
        if isShowingSuccess { return }
        if let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
            let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
            self.image = img.withSymbolConfiguration(config)
        }
    }

    func setActionActive(_ active: Bool) {
        isActionActive = active
        applyCurrentStateColors()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area = trackingArea { removeTrackingArea(area) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        isButtonHovered = true
        applyCurrentStateColors()
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        isButtonHovered = false
        applyCurrentStateColors()
    }

    func playCopyFeedback(duration: TimeInterval = 0.6) {
        let token = UUID()
        successToken = token
        isShowingSuccess = true

        if let img = NSImage(systemSymbolName: "checkmark", accessibilityDescription: "Done") {
            let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
            AnimationHelper.crossfade(layer: layer ?? CALayer(), duration: 0.12)
            self.image = img.withSymbolConfiguration(config)
        }

        applyCurrentStateColors()

        if let layer = layer {
            let bounce = CAKeyframeAnimation(keyPath: "transform.scale")
            bounce.values = [1.0, 1.12, 0.97, 1.0]
            bounce.duration = 0.35
            bounce.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(bounce, forKey: "successBounce")
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            guard let self = self, self.successToken == token else { return }
            self.isShowingSuccess = false
            self.updateIcon(symbolName: self.currentSymbolName)
            self.applyCurrentStateColors()
        }
    }

    func playPinFeedback() {
        if isShowingSuccess { return }
        if let layer = layer {
            let bounce = CAKeyframeAnimation(keyPath: "transform.scale")
            bounce.values = [1.0, 1.1, 0.98, 1.0]
            bounce.duration = 0.25
            bounce.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(bounce, forKey: "pinBounce")

            let flash = CABasicAnimation(keyPath: "backgroundColor")
            flash.fromValue = layer.backgroundColor
            flash.toValue = AppColors.accent.withAlphaComponent(0.15).cgColor
            flash.duration = 0.12
            flash.autoreverses = true
            flash.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(flash, forKey: "pinFlash")
        }
    }

    func playDeleteFeedback() {
        if isShowingSuccess { return }
        if let layer = layer {
            let flash = CABasicAnimation(keyPath: "backgroundColor")
            flash.fromValue = layer.backgroundColor
            flash.toValue = AppColors.error.withAlphaComponent(0.2).cgColor
            flash.duration = 0.12
            flash.autoreverses = true
            flash.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(flash, forKey: "deleteFlash")

            let shake = CAKeyframeAnimation(keyPath: "transform.translation.x")
            shake.values = [0, -2, 2, -1, 1, 0]
            shake.duration = 0.2
            shake.timingFunction = CAMediaTimingFunction(name: .linear)
            layer.add(shake, forKey: "deleteShake")
        }
    }

    private func applyCurrentStateColors() {
        if isButtonHovered {
            if isDanger {
                layer?.backgroundColor = AppColors.error.withAlphaComponent(0.15).cgColor
            } else {
                layer?.backgroundColor = AppColors.accent.withAlphaComponent(0.15).cgColor
            }
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
        }

        if isShowingSuccess {
            contentTintColor = AppColors.success
            return
        }

        if isButtonHovered {
            contentTintColor = isDanger ? AppColors.error : AppColors.accent
        } else {
            contentTintColor = isActionActive ? AppColors.accent : AppColors.textTertiary
        }
    }
}
