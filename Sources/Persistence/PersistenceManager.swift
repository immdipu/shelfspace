import Foundation

extension Notification.Name {
    /// Posted after files are added to or removed from persistent storage
    static let storageDidChange = Notification.Name("storageDidChange")
}

/// Manages persistence of shelf items to disk
final class PersistenceManager {
    static let shared = PersistenceManager()

    /// Application Support directory for ShelfSpace
    private let appSupportDirectory: URL

    /// Directory for persisted files
    private let filesDirectory: URL

    /// Path to items.json
    private let itemsFilePath: URL

    /// Debounce timer for auto-save
    private var saveTimer: Timer?

    /// Debounce delay in seconds
    private let saveDebounceDelay: TimeInterval = 1.0

    /// Serial queue for disk work (file copies, JSON writes) so saves never
    /// block the main thread
    private let persistenceQueue = DispatchQueue(label: "com.shelfspace.persistence", qos: .utility)

    private init() {
        // Create Application Support directory
        let fileManager = FileManager.default
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        appSupportDirectory = appSupport.appendingPathComponent("ShelfSpace")
        filesDirectory = appSupportDirectory.appendingPathComponent("Files")
        itemsFilePath = appSupportDirectory.appendingPathComponent("items.json")

        // Create directories if needed
        createDirectoriesIfNeeded()
    }

    private func createDirectoriesIfNeeded() {
        let fileManager = FileManager.default

        for directory in [appSupportDirectory, filesDirectory] {
            if !fileManager.fileExists(atPath: directory.path) {
                do {
                    try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
                    Logger.debug("Created directory: \(directory.path)", category: .persistence)
                } catch {
                    Logger.error("Failed to create directory: \(error)", category: .persistence)
                }
            }
        }
    }

    // MARK: - Save Items

    /// Save items with debouncing (call this frequently, actual save happens after delay)
    func saveItemsDebounced(_ items: [FileShelfItem]) {
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval: saveDebounceDelay, repeats: false) { [weak self] _ in
            self?.saveItems(items)
        }
    }

    /// Save items. Call from the main thread; disk work happens on the
    /// persistence queue.
    func saveItems(_ items: [FileShelfItem]) {
        persistenceQueue.async { [weak self] in
            guard let self = self else { return }

            // Copy any not-yet-persisted files into storage (disk I/O off
            // main; the item's fileURL mutation hops back to main)
            for item in items {
                self.persistFileIfNeeded(item)
            }

            // Snapshot-encode on main so we never serialize items while the
            // UI mutates them; the encode itself is milliseconds
            var encoded: Data?
            DispatchQueue.main.sync {
                let encoder = JSONEncoder()
                encoder.dateEncodingStrategy = .iso8601
                encoded = try? encoder.encode(items)
            }
            guard let data = encoded else {
                Logger.error("Failed to encode items", category: .persistence)
                return
            }

            do {
                try data.write(to: self.itemsFilePath)
                Logger.debug("Saved \(items.count) items to disk", category: .persistence)
            } catch {
                Logger.error("Failed to save items: \(error)", category: .persistence)
            }

            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .storageDidChange, object: nil)
            }
        }
    }

    // MARK: - Load Items

    /// Load items from disk
    func loadItems() -> [FileShelfItem] {
        guard FileManager.default.fileExists(atPath: itemsFilePath.path) else {
            Logger.debug("No saved items found", category: .persistence)
            return []
        }

        do {
            let data = try Data(contentsOf: itemsFilePath)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            var items = try decoder.decode([FileShelfItem].self, from: data)

            // Validate that files still exist
            items = items.filter { item in
                if let fileURL = item.fileURL {
                    let exists = FileManager.default.fileExists(atPath: fileURL.path)
                    if !exists {
                        Logger.warning("File no longer exists: \(fileURL.path)", category: .persistence)
                    }
                    return exists || item.isText // Keep text items even without files
                }
                return true // Keep items without file URLs (text items)
            }

            Logger.debug("Loaded \(items.count) items from disk", category: .persistence)
            return items
        } catch {
            Logger.error("Failed to load items: \(error)", category: .persistence)
            return []
        }
    }

    // MARK: - File Management

    /// Copy the item's file into persistent storage if it isn't there yet.
    /// Runs on the persistence queue; the fileURL mutation happens on main.
    private func persistFileIfNeeded(_ item: FileShelfItem) {
        var sourceURL: URL?
        DispatchQueue.main.sync { sourceURL = item.fileURL }

        guard let source = sourceURL, !source.path.hasPrefix(filesDirectory.path) else {
            return
        }

        // Generate destination URL
        let filename = source.lastPathComponent
        var destURL = filesDirectory.appendingPathComponent(filename)

        // Generate unique filename if needed
        var counter = 1
        while FileManager.default.fileExists(atPath: destURL.path) {
            let name = source.deletingPathExtension().lastPathComponent
            let ext = source.pathExtension
            let newName = ext.isEmpty ? "\(name)_\(counter)" : "\(name)_\(counter).\(ext)"
            destURL = filesDirectory.appendingPathComponent(newName)
            counter += 1
        }

        do {
            try FileManager.default.copyItem(at: source, to: destURL)

            // Point the live item at the persisted copy. Mutating in place is
            // load-bearing: it stops the next save from copying the same file
            // again (the _1/_2… duplicate explosion) and lets deleteFile(for:)
            // recognize the file as ours when the item is removed.
            DispatchQueue.main.sync { item.fileURL = destURL }

            Logger.debug("Copied file to persistent storage: \(destURL.lastPathComponent)", category: .persistence)
        } catch {
            Logger.error("Failed to copy file to persistent storage: \(error)", category: .persistence)
        }
    }

    /// Delete a file from persistent storage
    func deleteFile(for item: FileShelfItem) {
        guard let fileURL = item.fileURL,
              fileURL.path.hasPrefix(filesDirectory.path) else {
            return
        }

        do {
            try FileManager.default.removeItem(at: fileURL)
            Logger.debug("Deleted file from persistent storage: \(fileURL.lastPathComponent)", category: .persistence)
        } catch {
            Logger.error("Failed to delete file: \(error)", category: .persistence)
        }
    }

    /// Clean up orphaned files (files in storage that aren't referenced by any
    /// item). Runs in the background — the folder can hold tens of thousands
    /// of files after the historic duplicate-copy bug.
    func cleanupOrphanedFiles(knownItems: [FileShelfItem]) {
        let knownPaths = Set(knownItems.compactMap { $0.fileURL?.path })
        let directory = filesDirectory

        DispatchQueue.global(qos: .utility).async {
            let fileManager = FileManager.default
            guard let contents = try? fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.contentModificationDateKey]
            ) else { return }

            let recentCutoff = Date().addingTimeInterval(-30)
            var removed = 0
            for fileURL in contents where !knownPaths.contains(fileURL.path) {
                // Skip files created moments ago — they may belong to an item
                // captured while this sweep was running
                if let modified = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                   modified > recentCutoff {
                    continue
                }
                do {
                    try fileManager.removeItem(at: fileURL)
                    removed += 1
                } catch {
                    Logger.error("Failed to clean up orphaned file: \(error)", category: .persistence)
                }
            }

            if removed > 0 {
                Logger.debug("Cleaned up \(removed) orphaned files", category: .persistence)
            }
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .storageDidChange, object: nil)
            }
        }
    }
    // MARK: - Public Accessors

    var appSupportURL: URL {
        return appSupportDirectory
    }

    func storageUsageBytes() -> Int64 {
        guard let files = try? FileManager.default.contentsOfDirectory(at: filesDirectory, includingPropertiesForKeys: [.fileSizeKey]) else {
            return 0
        }

        var size: Int64 = 0
        for file in files {
            if let resources = try? file.resourceValues(forKeys: [.fileSizeKey]),
               let fileSize = resources.fileSize {
                size += Int64(fileSize)
            }
        }
        return size
    }
}
