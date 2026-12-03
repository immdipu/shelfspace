import Cocoa

/// Section header shown when items are grouped by source app:
/// [app icon] App Name (count) ─────────── [trash]
/// The trash (shown on hover) deletes the group's unpinned items after a
/// second confirming click.
class AppGroupHeaderView: NSView, NSCollectionViewElement {
    static let identifier = NSUserInterfaceItemIdentifier("AppGroupHeaderView")

    /// Called once the user confirms deleting the group
    var onDelete: (() -> Void)?

    private let iconView = NSImageView()
    private let nameLabel = NSTextField(labelWithString: "")
    private let countPill = NSView()
    private let countLabel = NSTextField(labelWithString: "")
    private let separator = NSView()
    private let deleteButton = HoverButton()
    private var deleteWidth: NSLayoutConstraint!

    private var deletableCount = 0
    private var isHovered = false
    private var isConfirming = false
    private var confirmTimer: Timer?

    private static let idleDeleteWidth: CGFloat = 22
    private static let trashImage = NSImage(systemSymbolName: "trash", accessibilityDescription: "Delete group")?
        .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 11, weight: .medium))

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        wantsLayer = true
        // Opaque: the pinned copy of this header covers the rows under it
        layer?.backgroundColor = AppColors.background.cgColor

        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        nameLabel.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        nameLabel.textColor = AppColors.textSecondary
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.maximumNumberOfLines = 1
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(nameLabel)

        countPill.wantsLayer = true
        countPill.layer?.backgroundColor = AppColors.whiteOverlay6.cgColor
        countPill.layer?.cornerRadius = 7
        countPill.translatesAutoresizingMaskIntoConstraints = false
        addSubview(countPill)

        countLabel.font = DesignSystem.Typography.badge
        countLabel.textColor = AppColors.textTertiary
        countLabel.alignment = .center
        countLabel.translatesAutoresizingMaskIntoConstraints = false
        countPill.addSubview(countLabel)

        separator.wantsLayer = true
        separator.layer?.backgroundColor = AppColors.whiteOverlay6.cgColor
        separator.translatesAutoresizingMaskIntoConstraints = false
        addSubview(separator)

        deleteButton.isBordered = false
        deleteButton.bezelStyle = .shadowlessSquare
        deleteButton.image = Self.trashImage
        deleteButton.imagePosition = .imageOnly
        deleteButton.imageHugsTitle = true
        deleteButton.wantsLayer = true
        deleteButton.layer?.cornerRadius = 6
        deleteButton.alphaValue = 0
        deleteButton.target = self
        deleteButton.action = #selector(deleteClicked)
        deleteButton.onHoverChange = { [weak self] _ in self?.applyDeleteStyle() }
        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(deleteButton)

        deleteWidth = deleteButton.widthAnchor.constraint(equalToConstant: Self.idleDeleteWidth)

        let iconSize = DesignSystem.GroupHeader.iconSize
        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor, constant: 2),
            iconView.widthAnchor.constraint(equalToConstant: iconSize),
            iconView.heightAnchor.constraint(equalToConstant: iconSize),

            nameLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 7),
            nameLabel.centerYAnchor.constraint(equalTo: iconView.centerYAnchor),
            nameLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 200),

            countPill.leadingAnchor.constraint(equalTo: nameLabel.trailingAnchor, constant: 6),
            countPill.centerYAnchor.constraint(equalTo: iconView.centerYAnchor),
            countPill.heightAnchor.constraint(equalToConstant: 14),

            countLabel.leadingAnchor.constraint(equalTo: countPill.leadingAnchor, constant: 5),
            countLabel.trailingAnchor.constraint(equalTo: countPill.trailingAnchor, constant: -5),
            countLabel.centerYAnchor.constraint(equalTo: countPill.centerYAnchor),

            separator.leadingAnchor.constraint(equalTo: countPill.trailingAnchor, constant: 10),
            separator.trailingAnchor.constraint(equalTo: deleteButton.leadingAnchor, constant: -8),
            separator.centerYAnchor.constraint(equalTo: iconView.centerYAnchor),
            separator.heightAnchor.constraint(equalToConstant: 1),

            deleteButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            deleteButton.centerYAnchor.constraint(equalTo: iconView.centerYAnchor),
            deleteButton.heightAnchor.constraint(equalToConstant: 20),
            deleteWidth,
        ])

        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    func configure(name: String, icon: NSImage?, count: Int, deletableCount: Int) {
        nameLabel.stringValue = name
        countLabel.stringValue = "\(count)"
        if let icon = icon {
            iconView.image = icon
            iconView.contentTintColor = nil
        } else {
            let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
            iconView.image = NSImage(systemSymbolName: "app.dashed", accessibilityDescription: "Unknown app")?
                .withSymbolConfiguration(config)
            iconView.contentTintColor = AppColors.textTertiary
        }

        self.deletableCount = deletableCount
        deleteButton.isHidden = deletableCount == 0
        let noun = deletableCount == 1 ? "item" : "items"
        deleteButton.toolTip = "Delete \(deletableCount) unpinned \(noun) from \(name)"
        // A pending confirmation belonged to whatever this view showed before
        setConfirming(false, animated: false)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onDelete = nil
        isHovered = false
        setConfirming(false, animated: false)
    }

    // MARK: - Delete (two-step)

    @objc private func deleteClicked() {
        if isConfirming {
            setConfirming(false, animated: false)
            onDelete?()
        } else {
            setConfirming(true, animated: true)
        }
    }

    private func setConfirming(_ confirming: Bool, animated: Bool) {
        confirmTimer?.invalidate()
        confirmTimer = nil
        isConfirming = confirming

        if confirming {
            let title = NSAttributedString(string: "Delete \(deletableCount)", attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
                .foregroundColor: AppColors.error,
            ])
            deleteButton.attributedTitle = title
            deleteButton.imagePosition = .imageLeading
            deleteWidth.constant = ceil(title.size().width) + 12 + 4 + 16
            confirmTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
                self?.setConfirming(false, animated: true)
            }
        } else {
            deleteButton.title = ""
            deleteButton.imagePosition = .imageOnly
            deleteWidth.constant = Self.idleDeleteWidth
        }

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                ctx.allowsImplicitAnimation = true
                self.layoutSubtreeIfNeeded()
                self.applyDeleteStyle()
            }
        } else {
            applyDeleteStyle()
        }
    }

    private func applyDeleteStyle() {
        let visible = isHovered || isConfirming
        let danger = isConfirming || deleteButton.isHovered
        deleteButton.alphaValue = visible ? 1 : 0
        deleteButton.contentTintColor = danger ? AppColors.error : AppColors.textTertiary
        deleteButton.layer?.backgroundColor = danger
            ? AppColors.error.withAlphaComponent(0.15).cgColor
            : NSColor.clear.cgColor
    }

    // MARK: - Hover

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            ctx.allowsImplicitAnimation = true
            applyDeleteStyle()
        }
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        if isConfirming {
            setConfirming(false, animated: true)
        } else {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.15
                ctx.allowsImplicitAnimation = true
                applyDeleteStyle()
            }
        }
    }
}

/// Borderless button that reports pointer enter/exit
private final class HoverButton: NSButton {
    var onHoverChange: ((Bool) -> Void)?
    private(set) var isHovered = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        onHoverChange?(true)
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        onHoverChange?(false)
    }
}
