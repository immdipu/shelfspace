import Cocoa

// MARK: - Collection View Data Source
extension FileShelfViewController: NSCollectionViewDataSource {
    func numberOfSections(in collectionView: NSCollectionView) -> Int {
        return displayGroups.count
    }

    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
        return section < displayGroups.count ? displayGroups[section].items.count : 0
    }

    func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        // Reused from the collection view's recycling pool: building this cell
        // (40+ subviews, two constraint sets) per scroll tick caused jitter
        let cell = collectionView.makeItem(withIdentifier: FileShelfItemCell.reuseIdentifier, for: indexPath)
        guard let itemCell = cell as? FileShelfItemCell,
              let item = item(at: indexPath) else { return cell }

        itemCell.applyViewMode(GridDensityManager.shared.currentViewMode)
        itemCell.configure(with: item, delegate: self, showsSourceIcon: !isGroupedByApp)

        return itemCell
    }

    func collectionView(_ collectionView: NSCollectionView, viewForSupplementaryElementOfKind kind: NSCollectionView.SupplementaryElementKind, at indexPath: IndexPath) -> NSView {
        guard kind == NSCollectionView.elementKindSectionHeader,
              indexPath.section < displayGroups.count,
              let header = collectionView.makeSupplementaryView(
                ofKind: kind,
                withIdentifier: AppGroupHeaderView.identifier,
                for: indexPath
              ) as? AppGroupHeaderView else {
            return NSView()
        }
        let group = displayGroups[indexPath.section]
        header.configure(name: group.name, icon: group.icon, count: group.items.count, deletableCount: group.deletableCount)
        let key = group.key
        header.onDelete = { [weak self] in self?.deleteGroup(withKey: key) }
        return header
    }
}
