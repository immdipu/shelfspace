import Cocoa

extension Notification.Name {
    static let gridDensityChanged = Notification.Name("gridDensityChanged")
    static let viewModeChanged = Notification.Name("viewModeChanged")
}

class GridDensityManager {
    static let shared = GridDensityManager()

    private let densityKey = "gridDensity"
    private let viewModeKey = "viewMode"

    var currentDensity: DesignSystem.CardSize {
        get {
            if let rawValue = UserDefaults.standard.string(forKey: densityKey),
               let density = DesignSystem.CardSize(rawValue: rawValue) {
                return density
            }
            return .comfortable
        }
        set {
            UserDefaults.standard.set(newValue.rawValueString, forKey: densityKey)
            NotificationCenter.default.post(name: .gridDensityChanged, object: nil)
        }
    }

    var currentViewMode: DesignSystem.ViewMode {
        get {
            if let rawValue = UserDefaults.standard.string(forKey: viewModeKey),
               let mode = DesignSystem.ViewMode(rawValue: rawValue) {
                return mode
            }
            return .list
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: viewModeKey)
            NotificationCenter.default.post(name: .viewModeChanged, object: nil)
        }
    }

    var currentThumbnailStyle: DesignSystem.ThumbnailStyle {
        return SettingsStore.shared.thumbnailStyle
    }

    private init() {}
}

extension DesignSystem.CardSize {
    init?(rawValue: String) {
        switch rawValue {
        case "compact": self = .compact
        case "comfortable": self = .comfortable
        case "large": self = .large
        default: return nil
        }
    }

    var rawValueString: String {
        switch self {
        case .compact: return "compact"
        case .comfortable: return "comfortable"
        case .large: return "large"
        }
    }
}

class AdaptiveGridLayout: NSCollectionViewLayout {
    /// Item attributes per section
    private var sectionItemAttributes: [[NSCollectionViewLayoutAttributes]] = []
    /// One header per section when `showsSectionHeaders` is on
    private var headerAttributes: [NSCollectionViewLayoutAttributes] = []
    /// Each section header's y in collection-view coordinates. The pinned
    /// header is a separate overlay (see FileShelfViewController), so the
    /// layout stays static while scrolling and never invalidates per tick.
    private(set) var headerOrigins: [CGFloat] = []
    /// Called after every rebuild so the pinned header can resync
    var didPrepare: (() -> Void)?
    private var contentSize = NSSize.zero

    /// On when items are grouped by source app
    var showsSectionHeaders = false {
        didSet { if showsSectionHeaders != oldValue { invalidateLayout() } }
    }

    var viewMode: DesignSystem.ViewMode {
        return GridDensityManager.shared.currentViewMode
    }

    var density: DesignSystem.CardSize {
        return GridDensityManager.shared.currentDensity
    }

    override init() {
        super.init()
        setupNotifications()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupNotifications()
    }

    private func setupNotifications() {
        NotificationCenter.default.addObserver(self, selector: #selector(layoutDidChange), name: .gridDensityChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(layoutDidChange), name: .viewModeChanged, object: nil)
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    @objc private func layoutDidChange() { invalidateLayout() }

    override func prepare() {
        super.prepare()
        defer { didPrepare?() }

        sectionItemAttributes.removeAll()
        headerAttributes.removeAll()
        headerOrigins.removeAll()

        guard let collectionView = collectionView else { return }
        let sections = collectionView.numberOfSections
        let availableWidth = collectionView.bounds.width
        guard sections > 0 else {
            contentSize = .zero
            return
        }

        let isGrid = viewMode == .grid
        let currentDensity = density
        let cols = isGrid ? currentDensity.columnsCount : 1
        let hInset: CGFloat = isGrid ? currentDensity.sectionInset : 0
        let vInset: CGFloat = isGrid ? currentDensity.sectionInset : 4
        let gap: CGFloat = isGrid ? currentDensity.gap : 0
        let itemHeight = isGrid ? currentDensity.itemHeight : DesignSystem.ListCard.height
        let itemWidth = isGrid
            ? floor((availableWidth - hInset * 2 - gap * CGFloat(cols - 1)) / CGFloat(cols))
            : availableWidth

        var y = vInset
        var totalItems = 0

        for section in 0..<sections {
            let numberOfItems = collectionView.numberOfItems(inSection: section)
            totalItems += numberOfItems

            if showsSectionHeaders {
                let header = NSCollectionViewLayoutAttributes(
                    forSupplementaryViewOfKind: NSCollectionView.elementKindSectionHeader,
                    with: IndexPath(item: 0, section: section)
                )
                header.frame = NSRect(x: 0, y: y, width: availableWidth, height: DesignSystem.GroupHeader.height)
                headerAttributes.append(header)
                headerOrigins.append(y)
                y += DesignSystem.GroupHeader.height + DesignSystem.GroupHeader.itemsTopGap
            }

            var attributes: [NSCollectionViewLayoutAttributes] = []
            attributes.reserveCapacity(numberOfItems)
            for item in 0..<numberOfItems {
                let attr = NSCollectionViewLayoutAttributes(forItemWith: IndexPath(item: item, section: section))
                let row = item / cols
                let col = item % cols
                attr.frame = NSRect(
                    x: hInset + CGFloat(col) * (itemWidth + gap),
                    y: y + CGFloat(row) * (itemHeight + gap),
                    width: itemWidth,
                    height: itemHeight
                )
                attributes.append(attr)
            }
            sectionItemAttributes.append(attributes)

            let rows = (numberOfItems + cols - 1) / cols
            if rows > 0 {
                y += CGFloat(rows) * itemHeight + CGFloat(rows - 1) * gap
            }
            if showsSectionHeaders && section < sections - 1 {
                y += DesignSystem.GroupHeader.sectionSpacing
            }
        }

        if totalItems == 0 && !showsSectionHeaders {
            contentSize = .zero
        } else {
            contentSize = NSSize(width: availableWidth, height: y + vInset)
        }
    }

    override var collectionViewContentSize: NSSize { contentSize }

    override func layoutAttributesForElements(in rect: NSRect) -> [NSCollectionViewLayoutAttributes] {
        var result = headerAttributes.filter { $0.frame.intersects(rect) }
        for section in sectionItemAttributes {
            // Rows are y-sorted: skip sections entirely outside the rect
            guard let first = section.first, let last = section.last,
                  first.frame.minY <= rect.maxY, last.frame.maxY >= rect.minY else { continue }
            result.append(contentsOf: section.filter { $0.frame.intersects(rect) })
        }
        return result
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> NSCollectionViewLayoutAttributes? {
        guard indexPath.section < sectionItemAttributes.count,
              indexPath.item < sectionItemAttributes[indexPath.section].count else { return nil }
        return sectionItemAttributes[indexPath.section][indexPath.item]
    }

    override func layoutAttributesForSupplementaryView(ofKind elementKind: NSCollectionView.SupplementaryElementKind, at indexPath: IndexPath) -> NSCollectionViewLayoutAttributes? {
        guard elementKind == NSCollectionView.elementKindSectionHeader,
              indexPath.section < headerAttributes.count else { return nil }
        return headerAttributes[indexPath.section]
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: NSRect) -> Bool {
        return newBounds.width != collectionView?.bounds.width
    }
}
