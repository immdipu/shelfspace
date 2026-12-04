import Cocoa

extension Notification.Name {
    /// Posted when the pointer has left the popover and it should auto-close
    static let popoverShouldAutoClose = Notification.Name("popoverShouldAutoClose")
}

/// One collection-view section when items are grouped by source app
struct AppGroup {
    /// Stable identity across rebuilds (bundle ID, else app name)
    let key: String
    let bundleID: String?
    let name: String
    var items: [FileShelfItem]

    var icon: NSImage? { items.first?.sourceAppIcon }
    /// What "delete group" removes: pinned items are always kept
    var deletableCount: Int { items.reduce(0) { $0 + ($1.isPinned ? 0 : 1) } }
}

class FileShelfViewController: NSViewController {
    // MARK: - UI Components

    var scrollView: NSScrollView!
    var collectionView: NSCollectionView!
    var headerView: HeaderView!
    var tabBar: TabBar!
    var emptyStateView: EmptyStateView!
    var dropZoneOverlay: DropZoneView!
    var searchBarContainer: NSView!
    var searchField: NSSearchField!
    var searchBarHeightConstraint: NSLayoutConstraint!
    var previewOverlay: PreviewOverlayView?
    /// Pinned copy of the current group's header. It lives outside the
    /// scrolled content, so it can't lag behind fast scrolling.
    private let stickyContainer = NSView()
    private let stickyHeader = AppGroupHeaderView()
    private var stickyGroupSignature: String?


    // Legacy compatibility
    var tabsContainer: NSView { return tabBar }
    var tabButtons: [NSButton] = []
    var tabIndicator: NSView = NSView()
    var statusLabel: NSTextField { return NSTextField() }
    var clearAllButton: NSButton { return NSButton() }
    var aboutButton: NSButton { return NSButton() }
    var quitButton: NSButton { return NSButton() }

    // MARK: - State

    var currentFilter: ContentFilter = .all
    var currentViewMode: DesignSystem.ViewMode = .list
    var searchQuery: String = ""
    var items: [FileShelfItem] = []
    var filteredItems: [FileShelfItem] = []
    /// What the collection view shows: one group per source app when
    /// grouping is on, else a single anonymous group
    var displayGroups: [AppGroup] = []
    var isGroupedByApp: Bool = UserDefaults.standard.bool(forKey: "groupByApp")
    var maxItems: Int { SettingsStore.shared.maxItems }
    let tempDirectory: URL
    private var autoCloseTimer: Timer?

    // MARK: - Initialization

    override init(nibName nibNameOrNil: NSNib.Name?, bundle nibBundleOrNil: Bundle?) {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("ShelfSpace")
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        self.tempDirectory = tempDir
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }

    required init?(coder: NSCoder) {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("ShelfSpace")
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        self.tempDirectory = tempDir
        super.init(coder: coder)
    }

    // MARK: - View Lifecycle

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 420, height: 600))
        setupUI()
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        view.wantsLayer = true
        view.layer?.backgroundColor = AppColors.background.cgColor

        // Load persisted view mode
        currentViewMode = GridDensityManager.shared.currentViewMode
        tabBar.setViewMode(currentViewMode)
        headerView.setGroupByApp(isGroupedByApp)

        setupCollectionView()
        loadPersistedItems()
        applyRetentionPolicy()
        enforceItemLimits()
        // Purge files left behind by removed items (runs in background)
        PersistenceManager.shared.cleanupOrphanedFiles(knownItems: items)
        updateContent()

        NotificationCenter.default.addObserver(self, selector: #selector(gridDensityDidChange), name: .gridDensityChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(viewModeDidChange), name: .viewModeChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(clearUnpinnedItems), name: .settingsDidRequestClearUnpinned, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(clearAllHistory), name: .settingsDidRequestClearAll, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(captureTypesChanged), name: .settingsCaptureTypesChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(itemLimitsChanged), name: .settingsMaxItemsChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(retentionChanged), name: .settingsRetentionChanged, object: nil)

        // Track the pointer over the whole popover for the auto-close setting
        view.addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    // MARK: - Auto-Close on Pointer Exit

    override func mouseEntered(with event: NSEvent) {
        cancelAutoClose()
    }

    override func mouseExited(with event: NSEvent) {
        guard SettingsStore.shared.autoClosePopover, view.window != nil else { return }
        scheduleAutoClose()
    }

    private func scheduleAutoClose() {
        autoCloseTimer?.invalidate()
        // Grace period, re-checked so a drag in progress or a quick return
        // of the pointer never closes the popover under the user
        autoCloseTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: true) { [weak self] timer in
            guard let self = self, let window = self.view.window, window.isVisible else {
                timer.invalidate()
                return
            }
            // Mid-drag (or any button held): keep waiting
            if NSEvent.pressedMouseButtons != 0 { return }
            // Pointer came back without a mouseEntered (e.g. over the arrow)
            if window.frame.contains(NSEvent.mouseLocation) {
                timer.invalidate()
                self.autoCloseTimer = nil
                return
            }
            timer.invalidate()
            self.autoCloseTimer = nil
            NotificationCenter.default.post(name: .popoverShouldAutoClose, object: nil)
        }
    }

    private func cancelAutoClose() {
        autoCloseTimer?.invalidate()
        autoCloseTimer = nil
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        cancelAutoClose()
    }

    /// Staggered entrance for the visible cards when the popover opens —
    /// each card slides up and fades in slightly after the previous one.
    func animateOpenCascade() {
        guard isViewLoaded else { return }

        var cells = collectionView.visibleItems()
            .compactMap { item -> (view: NSView, y: CGFloat)? in
                guard item.view.layer != nil else { return nil }
                return (item.view, item.view.frame.minY)
            }
        // Group headers cascade in with the cards
        for header in collectionView.visibleSupplementaryViews(ofKind: NSCollectionView.elementKindSectionHeader) {
            guard header.layer != nil else { continue }
            cells.append((header, header.frame.minY))
        }
        cells.sort { $0.y < $1.y }

        let baseDelay: CFTimeInterval = 0.06
        let step: CFTimeInterval = 0.025
        let maxStaggered = 14  // beyond this, cards share the last delay

        for (index, cell) in cells.enumerated() {
            guard let layer = cell.view.layer else { continue }
            layer.removeAnimation(forKey: "openCascade")

            let delay = baseDelay + step * CFTimeInterval(min(index, maxStaggered))

            let rise = CABasicAnimation(keyPath: "transform.translation.y")
            rise.fromValue = cell.view.isFlipped ? 14 : -14
            rise.toValue = 0

            let scale = CABasicAnimation(keyPath: "transform.scale")
            scale.fromValue = 0.96
            scale.toValue = 1.0

            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.0
            fade.toValue = 1.0

            let group = CAAnimationGroup()
            group.animations = [rise, scale, fade]
            group.duration = 0.28
            group.timingFunction = CAMediaTimingFunction(name: .easeOut)
            group.beginTime = CACurrentMediaTime() + delay
            // Hidden until its turn, then animates in
            group.fillMode = .backwards

            layer.add(group, forKey: "openCascade")
        }
    }

    @objc private func itemLimitsChanged() {
        let before = items.count
        enforceItemLimits()
        if items.count != before {
            PersistenceManager.shared.saveItemsDebounced(items)
            if isViewLoaded { updateContent() }
        }
    }

    @objc private func retentionChanged() {
        let before = items.count
        applyRetentionPolicy()
        if items.count != before {
            PersistenceManager.shared.saveItemsDebounced(items)
            if isViewLoaded { updateContent() }
        }
    }

    /// Deletes unpinned items older than the auto-clear retention window.
    func applyRetentionPolicy() {
        let days = SettingsStore.shared.autoClearDays
        guard days > 0 else { return }
        let cutoff = Date().addingTimeInterval(-TimeInterval(days) * 86_400)
        let expired = items.filter { !$0.isPinned && $0.dateAdded < cutoff }
        guard !expired.isEmpty else { return }
        let expiredIDs = Set(expired.map { $0.id })
        items.removeAll { expiredIDs.contains($0.id) }
        for item in expired {
            PersistenceManager.shared.deleteFile(for: item)
            item.cleanup()
        }
        Logger.debug("Auto-cleared \(expired.count) items older than \(days) days", category: .persistence)
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    private func loadPersistedItems() {
        let savedItems = PersistenceManager.shared.loadItems()
        if !savedItems.isEmpty {
            items = savedItems
            Logger.debug("Loaded \(savedItems.count) persisted items", category: .persistence)
        }
    }

    override func viewDidLayout() { super.viewDidLayout() }

    override func viewDidAppear() {
        super.viewDidAppear()
        let before = items.count
        applyRetentionPolicy()
        if items.count != before {
            PersistenceManager.shared.saveItemsDebounced(items)
        }
        if !items.isEmpty { updateContent() }
        updateStickyHeader(reconfigure: true)
        // Make keyboard navigation work immediately after the popover opens
        view.window?.makeFirstResponder(collectionView)
    }

    // MARK: - Setup

    private func setupUI() {
        view.wantsLayer = true
        view.layer?.backgroundColor = AppColors.background.cgColor

        setupHeader()
        setupSearchBar()
        setupTabBar()
        setupEmptyState()
        setupDropZoneOverlay()
        setupCollectionView()
        setupConstraints()
    }

    private func setupHeader() {
        headerView = HeaderView()
        headerView.delegate = self
        headerView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(headerView)
    }

    private func setupTabBar() {
        tabBar = TabBar()
        tabBar.delegate = self
        tabBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tabBar)
    }

    private func setupEmptyState() {
        emptyStateView = EmptyStateView()
        emptyStateView.translatesAutoresizingMaskIntoConstraints = false
        emptyStateView.isHidden = true
        view.addSubview(emptyStateView)
    }

    private func setupDropZoneOverlay() {
        dropZoneOverlay = DropZoneView()
        dropZoneOverlay.delegate = self
        dropZoneOverlay.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(dropZoneOverlay)
    }

    private func setupCollectionView() {
        guard scrollView == nil, collectionView == nil else { return }

        collectionView = NSCollectionView()
        collectionView.isSelectable = true
        collectionView.allowsMultipleSelection = true
        collectionView.wantsLayer = true
        collectionView.layer?.actions = [
            "contents": NSNull(), "sublayers": NSNull(),
            "frame": NSNull(), "bounds": NSNull(), "position": NSNull()
        ]
        collectionView.registerForDraggedTypes([.fileURL, .URL, .string])
        collectionView.dataSource = self
        collectionView.delegate = self

        scrollView = NSScrollView()
        scrollView.documentView = collectionView
        scrollView.hasVerticalScroller = true
        scrollView.wantsLayer = true
        // Let the collection view background show through
        scrollView.drawsBackground = false
        scrollView.backgroundColor = AppColors.background
        scrollView.contentView.drawsBackground = false
        scrollView.contentView.backgroundColor = AppColors.background
        scrollView.contentView.wantsLayer = true
        scrollView.contentView.layer?.backgroundColor = AppColors.background.cgColor
        let themedScroller = ThemedScroller()
        themedScroller.controlSize = .mini
        themedScroller.knobStyle = .light
        scrollView.verticalScroller = themedScroller
        scrollView.scrollerStyle = .overlay
        scrollView.scrollerKnobStyle = .light
        scrollView.scrollerInsets = NSEdgeInsets(top: 4, left: 0, bottom: 4, right: 2)
        scrollView.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 6)
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        // Match collection background to app theme
        let collectionBackgroundView = NSView()
        collectionBackgroundView.wantsLayer = true
        collectionBackgroundView.layer?.backgroundColor = AppColors.background.cgColor
        collectionView.backgroundView = collectionBackgroundView
        collectionView.backgroundColors = [AppColors.background]
        collectionView.layer?.backgroundColor = AppColors.background.cgColor
        collectionView.layer?.isOpaque = true
        view.addSubview(scrollView)

        // Sits over the top edge of the visible list, under the scroller;
        // clips so the next group's header can push it out
        stickyContainer.wantsLayer = true
        stickyContainer.layer?.masksToBounds = true
        stickyContainer.isHidden = true
        stickyContainer.addSubview(stickyHeader)
        scrollView.addSubview(stickyContainer, positioned: .below, relativeTo: scrollView.verticalScroller)
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(listDidScroll),
            name: NSView.boundsDidChangeNotification, object: scrollView.contentView
        )

        let layout = AdaptiveGridLayout()
        layout.showsSectionHeaders = isGroupedByApp
        layout.didPrepare = { [weak self] in self?.updateStickyHeader(reconfigure: true) }
        collectionView.collectionViewLayout = layout

        collectionView.register(
            AppGroupHeaderView.self,
            forSupplementaryViewOfKind: NSCollectionView.elementKindSectionHeader,
            withIdentifier: AppGroupHeaderView.identifier
        )
        collectionView.register(FileShelfItemCell.self, forItemWithIdentifier: FileShelfItemCell.reuseIdentifier)
    }

    private func setupConstraints() {
        NSLayoutConstraint.activate([
            headerView.topAnchor.constraint(equalTo: view.topAnchor),
            headerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            headerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            headerView.heightAnchor.constraint(equalToConstant: DesignSystem.Header.height),

            searchBarContainer.topAnchor.constraint(equalTo: headerView.bottomAnchor),
            searchBarContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            searchBarContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            searchBarHeightConstraint,

            tabBar.topAnchor.constraint(equalTo: searchBarContainer.bottomAnchor),
            tabBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tabBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tabBar.heightAnchor.constraint(equalToConstant: DesignSystem.Header.tabBarHeight),

            scrollView.topAnchor.constraint(equalTo: tabBar.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyStateView.topAnchor.constraint(equalTo: tabBar.bottomAnchor),
            emptyStateView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            emptyStateView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            emptyStateView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            dropZoneOverlay.topAnchor.constraint(equalTo: tabBar.bottomAnchor),
            dropZoneOverlay.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: DesignSystem.Spacing.sm),
            dropZoneOverlay.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -DesignSystem.Spacing.sm),
            dropZoneOverlay.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -DesignSystem.Spacing.sm),
        ])

        view.layoutSubtreeIfNeeded()
    }

    // MARK: - View Mode & Density

    @objc private func gridDensityDidChange() {
        collectionView.collectionViewLayout?.invalidateLayout()
        updateContent(crossfade: true)
    }

    @objc private func viewModeDidChange() {
        collectionView.collectionViewLayout?.invalidateLayout()
        updateContent(crossfade: true)
    }

    @objc private func captureTypesChanged() {
        tabBar.updateTabVisibility()
    }

    // MARK: - Tab Actions

    @objc func tabButtonClicked(_ sender: NSButton) {
        let newFilter = ContentFilter.allCases[sender.tag]
        guard newFilter != currentFilter else { return }
        currentFilter = newFilter
        updateContent()
    }

    func updateTabAppearance() {}

    // MARK: - Content Management

    /// Refilters items and reloads the collection view. With `crossfade` the
    /// new arrangement dissolves in over the old one (used when switching
    /// grouping, view mode or density) instead of jumping.
    func updateContent(crossfade: Bool = false) {
        guard isViewLoaded, collectionView != nil else { return }

        filteredItems = items.filter { item in
            switch currentFilter {
            case .all: return true
            case .pinned: return item.isPinned
            case .images: return item.isImage
            case .text: return item.isText
            case .files: return !item.isImage && !item.isText
            }
        }

        let query = searchQuery.trimmingCharacters(in: .whitespaces).lowercased()
        if !query.isEmpty {
            filteredItems = filteredItems.filter { item in
                item.originalName.lowercased().contains(query)
                    || FileShelfItemCell.makeDisplayName(for: item).lowercased().contains(query)
                    || (item.textContent?.lowercased().contains(query) ?? false)
                    || (item.fileURL?.lastPathComponent.lowercased().contains(query) ?? false)
            }
        }

        DispatchQueue.main.async {
            // Groups, header flag and reload change together, so the data
            // source never disagrees with what the collection view shows
            self.rebuildDisplayGroups()
            (self.collectionView.collectionViewLayout as? AdaptiveGridLayout)?.showsSectionHeaders = self.isGroupedByApp
            if crossfade, let clipLayer = self.scrollView.contentView.layer {
                let transition = CATransition()
                transition.type = .fade
                transition.duration = 0.22
                transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                clipLayer.add(transition, forKey: "contentSwitch")
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if crossfade { self.collectionView.scroll(NSPoint.zero) }
            self.collectionView.reloadData()
            CATransaction.commit()

            self.updateStatusLabel()
            self.updateEmptyStateVisibility()
            self.updateTabBadges()
        }
    }

    // MARK: - Grouping by Source App

    /// Rebuilds `displayGroups` from `filteredItems`. Groups are ordered by
    /// their most recent item (filteredItems is newest-first).
    private func rebuildDisplayGroups() {
        guard isGroupedByApp else {
            displayGroups = [AppGroup(key: "", bundleID: nil, name: "", items: filteredItems)]
            return
        }

        var order: [String] = []
        var groupsByKey: [String: AppGroup] = [:]
        for item in filteredItems {
            let key = item.sourceAppBundleID ?? item.sourceAppName ?? "~other"
            if groupsByKey[key] == nil {
                let name = item.sourceAppName
                    ?? item.sourceAppBundleID?.components(separatedBy: ".").last?.capitalized
                    ?? "Other"
                groupsByKey[key] = AppGroup(key: key, bundleID: item.sourceAppBundleID, name: name, items: [])
                order.append(key)
            }
            groupsByKey[key]?.items.append(item)
        }
        displayGroups = order.compactMap { groupsByKey[$0] }
    }

    func item(at indexPath: IndexPath) -> FileShelfItem? {
        guard indexPath.section < displayGroups.count else { return nil }
        let groupItems = displayGroups[indexPath.section].items
        guard indexPath.item < groupItems.count else { return nil }
        return groupItems[indexPath.item]
    }

    func indexPath(of item: FileShelfItem) -> IndexPath? {
        for (section, group) in displayGroups.enumerated() {
            if let index = group.items.firstIndex(where: { $0.id == item.id }) {
                return IndexPath(item: index, section: section)
            }
        }
        return nil
    }

    /// Refreshes the visible section header's count after an in-place deletion
    private func refreshGroupHeader(at section: Int) {
        guard isGroupedByApp, section < displayGroups.count else { return }
        let group = displayGroups[section]
        if let header = collectionView.supplementaryView(
            forElementKind: NSCollectionView.elementKindSectionHeader,
            at: IndexPath(item: 0, section: section)
        ) as? AppGroupHeaderView {
            header.configure(name: group.name, icon: group.icon, count: group.items.count, deletableCount: group.deletableCount)
        }
    }

    // MARK: - Pinned Group Header

    @objc private func listDidScroll() {
        updateStickyHeader()
    }

    /// Shows the header of the group at the top of the visible list, pushed
    /// up by the next group's header as it arrives. Runs on every scroll
    /// tick, so it only moves frames unless the group changed.
    func updateStickyHeader(reconfigure: Bool = false) {
        guard isGroupedByApp, !scrollView.isHidden,
              let layout = collectionView.collectionViewLayout as? AdaptiveGridLayout else {
            hideStickyHeader()
            return
        }
        let origins = layout.headerOrigins
        // Layout hasn't caught up with new data yet; didPrepare resyncs
        guard origins.count == displayGroups.count else { return }

        let top = scrollView.documentVisibleRect.minY
        guard let section = origins.lastIndex(where: { $0 < top }) else {
            hideStickyHeader()
            return
        }

        let height = DesignSystem.GroupHeader.height
        var push: CGFloat = 0
        if section + 1 < origins.count {
            push = min(0, origins[section + 1] - top - height)
        }

        let group = displayGroups[section]
        let signature = "\(group.key)|\(group.items.count)"
        if reconfigure || signature != stickyGroupSignature {
            stickyGroupSignature = signature
            stickyHeader.configure(name: group.name, icon: group.icon, count: group.items.count, deletableCount: group.deletableCount)
            let key = group.key
            stickyHeader.onDelete = { [weak self] in self?.deleteGroup(withKey: key) }
        }

        let pinned = scrollView.convert(
            NSRect(x: 0, y: top, width: collectionView.bounds.width, height: height),
            from: collectionView
        )
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stickyContainer.frame = pinned
        // Container isn't flipped: a positive y slides the header up
        stickyHeader.frame = NSRect(x: 0, y: -push, width: pinned.width, height: height)
        stickyContainer.isHidden = false
        CATransaction.commit()
    }

    private func hideStickyHeader() {
        stickyContainer.isHidden = true
        stickyGroupSignature = nil
    }

    /// Deletes the unpinned items of one app group, as currently filtered
    /// (e.g. on the Text tab: only that app's text items)
    func deleteGroup(withKey key: String) {
        guard let section = displayGroups.firstIndex(where: { $0.key == key }) else { return }
        let group = displayGroups[section]
        let doomed = group.items.filter { !$0.isPinned }
        guard !doomed.isEmpty else { return }
        let doomedIDs = Set(doomed.map { $0.id })

        for item in doomed {
            PersistenceManager.shared.deleteFile(for: item)
            item.cleanup()
        }
        items.removeAll { doomedIDs.contains($0.id) }
        filteredItems.removeAll { doomedIDs.contains($0.id) }

        let remaining = group.items.filter { !doomedIDs.contains($0.id) }
        if remaining.isEmpty {
            displayGroups.remove(at: section)
            collectionView.animator().deleteSections(IndexSet(integer: section))
        } else {
            let doomedPaths = group.items.enumerated()
                .filter { doomedIDs.contains($0.element.id) }
                .map { IndexPath(item: $0.offset, section: section) }
            displayGroups[section].items = remaining
            collectionView.animator().deleteItems(at: Set(doomedPaths))
            refreshGroupHeader(at: section)
        }

        PersistenceManager.shared.saveItems(items)
        updateStatusLabel()
        updateEmptyStateVisibility()
        updateTabBadges()
        Logger.debug("Deleted \(doomed.count) items from \(group.name)", category: .persistence)
    }

    func setGroupedByApp(_ enabled: Bool) {
        guard enabled != isGroupedByApp else { return }
        isGroupedByApp = enabled
        UserDefaults.standard.set(enabled, forKey: "groupByApp")
        headerView.setGroupByApp(enabled)
        updateContent(crossfade: true)
    }

    func updateDropZoneVisibility() {}

    func updateStatusLabel() {
        guard isViewLoaded, headerView != nil else { return }
        headerView.updateItemCount(items.count)
    }

    private func updateEmptyStateVisibility() {
        let isEmpty = filteredItems.isEmpty
        emptyStateView.isHidden = !isEmpty
        scrollView.isHidden = isEmpty
        if isEmpty { hideStickyHeader() }
        if isEmpty {
            emptyStateView.startIdleAnimation()
        } else {
            emptyStateView.stopIdleAnimation()
        }
    }

    private func updateTabBadges() {
        var counts: [ContentFilter: Int] = [:]
        counts[.all] = items.count
        counts[.pinned] = items.filter { $0.isPinned }.count
        counts[.images] = items.filter { $0.isImage }.count
        counts[.text] = items.filter { $0.isText }.count
        counts[.files] = items.filter { !$0.isImage && !$0.isText }.count
        tabBar.updateItemCounts(counts)
    }

    // MARK: - Item Management

    func addItems(_ newItems: [FileShelfItem]) {
        var itemsToAdd = newItems

        // Filter out duplicates if setting is enabled
        if SettingsStore.shared.ignoreDuplicates {
            itemsToAdd = newItems.filter { newItem in
                !items.contains { existing in
                    isDuplicate(existing, newItem)
                }
            }
            if itemsToAdd.isEmpty {
                Logger.debug("All \(newItems.count) items filtered as duplicates", category: .clipboard)
                return
            }
        }

        items.insert(contentsOf: itemsToAdd, at: 0)
        enforceItemLimits()

        if SettingsStore.shared.playCaptureSound {
            NSSound(named: "Pop")?.play()
        }

        PersistenceManager.shared.saveItemsDebounced(items)
        if isViewLoaded { updateContent() }
    }

    /// Evicts oldest unpinned items over the overall and per-type caps.
    /// Pinned items never count toward a limit and are never evicted.
    func enforceItemLimits() {
        let settings = SettingsStore.shared
        var evicted: [FileShelfItem] = []

        func evictOverflow(matching predicate: (FileShelfItem) -> Bool, limit: Int) {
            guard limit > 0 else { return }
            let unpinnedMatches = items.filter { predicate($0) && !$0.isPinned }
            let overflow = unpinnedMatches.count - limit
            guard overflow > 0 else { return }
            // items is newest-first, so the suffix holds the oldest
            evicted.append(contentsOf: unpinnedMatches.suffix(overflow))
        }

        evictOverflow(matching: { $0.isText }, limit: settings.maxTextItems)
        evictOverflow(matching: { $0.isImage }, limit: settings.maxImageItems)
        evictOverflow(matching: { !$0.isText && !$0.isImage }, limit: settings.maxFileItems)

        if !evicted.isEmpty {
            let evictedIDs = Set(evicted.map { $0.id })
            items.removeAll { evictedIDs.contains($0.id) }
        }

        evictOverflow(matching: { _ in true }, limit: maxItems)
        if !evicted.isEmpty {
            let evictedIDs = Set(evicted.map { $0.id })
            items.removeAll { evictedIDs.contains($0.id) }
            for item in evicted {
                PersistenceManager.shared.deleteFile(for: item)
                item.cleanup()
            }
            Logger.debug("Evicted \(evicted.count) items over limits", category: .clipboard)
        }
    }

    private func isDuplicate(_ a: FileShelfItem, _ b: FileShelfItem) -> Bool {
        // Text items: compare text content
        if a.isText && b.isText {
            return a.textContent == b.textContent
        }
        // File/image items: compare name and size
        if !a.isText && !b.isText {
            return a.originalName == b.originalName && a.fileSize == b.fileSize
        }
        return false
    }

    func removeItem(_ item: FileShelfItem) {
        PersistenceManager.shared.deleteFile(for: item)
        item.cleanup()

        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items.remove(at: index)
            if let indexPath = indexPath(of: item) {
                filteredItems.removeAll { $0.id == item.id }
                displayGroups[indexPath.section].items.remove(at: indexPath.item)
                if isGroupedByApp && displayGroups[indexPath.section].items.isEmpty {
                    displayGroups.remove(at: indexPath.section)
                    collectionView.deleteSections(IndexSet(integer: indexPath.section))
                } else {
                    collectionView.deleteItems(at: [indexPath])
                    refreshGroupHeader(at: indexPath.section)
                }
            }
        }

        PersistenceManager.shared.saveItemsDebounced(items)
        updateStatusLabel()
        updateEmptyStateVisibility()
        updateTabBadges()
    }

    @objc func clearAllItems() {
        clearUnpinnedItems()
    }

    @objc func clearUnpinnedItems() {
        let unpinnedItems = items.filter { !$0.isPinned }
        for item in unpinnedItems {
            PersistenceManager.shared.deleteFile(for: item)
            item.cleanup()
        }
        items.removeAll { !$0.isPinned }
        PersistenceManager.shared.saveItems(items)
        PersistenceManager.shared.cleanupOrphanedFiles(knownItems: items)
        updateContent()
    }

    @objc func clearAllHistory() {
        for item in items {
            PersistenceManager.shared.deleteFile(for: item)
            item.cleanup()
        }
        items.removeAll()
        PersistenceManager.shared.saveItems(items)
        PersistenceManager.shared.cleanupOrphanedFiles(knownItems: items)
        updateContent()
    }

    // MARK: - Actions

    @objc func showAbout() {
        let alert = NSAlert()
        alert.messageText = AppDelegate.appName
        alert.informativeText = """
        Version \(AppDelegate.appVersion) (Build \(AppDelegate.buildNumber))

        A lightweight temporary file and clipboard manager for macOS.

        \(AppDelegate.copyright)
        """
        alert.addButton(withTitle: "Visit GitHub")
        alert.addButton(withTitle: "OK")
        alert.alertStyle = .informational
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            if let url = URL(string: "https://github.com/immdipu") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    @objc func quitApp() {
        NSApplication.shared.terminate(nil)
    }

    func closePopover() {
        (NSApplication.shared.delegate as? AppDelegate)?.closePopover(nil)
    }

    // MARK: - Keyboard

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command),
           event.charactersIgnoringModifiers?.lowercased() == "f" {
            toggleSearchBar()
            return
        }

        switch event.keyCode {
        case 36, 76: // Return / keypad Enter → copy selection
            if let item = selectedItem() {
                copyItem(item)
                visibleCell(for: item)?.playCopyFeedback()
                return
            }
        case 49: // Space → preview selection
            if let item = selectedItem(), item.isPreviewable {
                showPreview(for: item)
                return
            }
        default:
            break
        }
        super.keyDown(with: event)
    }

    /// Esc priority chain: preview → search → popover
    override func cancelOperation(_ sender: Any?) {
        if previewOverlay != nil {
            closePreview()
        } else if isSearchBarVisible {
            closeSearchBar()
        } else {
            closePopover()
        }
    }

    func selectedItem() -> FileShelfItem? {
        guard let indexPath = collectionView.selectionIndexPaths.first else { return nil }
        return item(at: indexPath)
    }

    func visibleCell(for item: FileShelfItem) -> FileShelfItemCell? {
        guard let indexPath = indexPath(of: item) else { return nil }
        return collectionView.item(at: indexPath) as? FileShelfItemCell
    }

    // MARK: - Settings

    private func showSettings() {
        SettingsWindowController.shared.show()
    }


}

// MARK: - HeaderViewDelegate

extension FileShelfViewController: HeaderViewDelegate {
    func headerViewDidTapSettings(_ headerView: HeaderView) {
        showSettings()
    }

    func headerViewDidTapSearch(_ headerView: HeaderView) {
        toggleSearchBar()
    }

    func headerViewDidTapClose(_ headerView: HeaderView) {
        closePopover()
    }

    func headerViewDidToggleGroup(_ headerView: HeaderView) {
        setGroupedByApp(!isGroupedByApp)
    }
}

// MARK: - TabBarDelegate

extension FileShelfViewController: TabBarDelegate {
    func tabBar(_ tabBar: TabBar, didSelectFilter filter: ContentFilter) {
        currentFilter = filter
        updateContent()
    }

    func tabBar(_ tabBar: TabBar, didChangeViewMode viewMode: DesignSystem.ViewMode) {
        currentViewMode = viewMode
        GridDensityManager.shared.currentViewMode = viewMode
    }
}



// MARK: - DropZoneViewDelegate

extension FileShelfViewController: DropZoneViewDelegate {
    func dropZoneView(_ dropZoneView: DropZoneView, didReceiveFiles urls: [URL]) {
        handleDroppedFiles(urls)
    }
}
