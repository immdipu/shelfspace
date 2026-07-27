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

    /// Save items immediately
    func saveItems(_ items: [FileShelfItem]) {
        // First, copy files to persistent storage
        var persistedItems: [FileShelfItem] = []

        for item in items {
            if let persistedItem = copyToPersistentStorage(item) {
                persistedItems.append(persistedItem)
            } else {
                // Keep item even if file copy fails (for text items without files)
                persistedItems.append(item)
            }
        }

        // Save items metadata to JSON
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(persistedItems)
            try data.write(to: itemsFilePath)
            Logger.debug("Saved \(persistedItems.count) items to disk", category: .persistence)
            NotificationCenter.default.post(name: .storageDidChange, object: nil)
        } catch {
            Logger.error("Failed to save items: \(error)", category: .persistence)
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

    /// Copy item's file to persistent storage
    private func copyToPersistentStorage(_ item: FileShelfItem) -> FileShelfItem? {
        guard let sourceURL = item.fileURL else {
            // Text items don't have files, return as-is
            return item
        }

        // Check if file is already in persistent storage
        if sourceURL.path.hasPrefix(filesDirectory.path) {
            return item
        }

        // Generate destination URL
        let filename = sourceURL.lastPathComponent
        var destURL = filesDirectory.appendingPathComponent(filename)

        // Generate unique filename if needed
        var counter = 1
        while FileManager.default.fileExists(atPath: destURL.path) {
            let name = sourceURL.deletingPathExtension().lastPathComponent
            let ext = sourceURL.pathExtension
            let newName = ext.isEmpty ? "\(name)_\(counter)" : "\(name)_\(counter).\(ext)"
            destURL = filesDirectory.appendingPathComponent(newName)
            counter += 1
        }

        do {
            try FileManager.default.copyItem(at: sourceURL, to: destURL)

            // Point the live item at the persisted copy. Mutating in place is
            // load-bearing: it stops the next save from copying the same file
            // again (the _1/_2… duplicate explosion) and lets deleteFile(for:)
            // recognize the file as ours when the item is removed.
            item.fileURL = destURL

            Logger.debug("Copied file to persistent storage: \(destURL.lastPathComponent)", category: .persistence)
            return item
        } catch {
            Logger.error("Failed to copy file to persistent storage: \(error)", category: .persistence)
            return nil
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
