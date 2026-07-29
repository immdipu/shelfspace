import Foundation
import ServiceManagement

extension Notification.Name {
    static let settingsDidChange = Notification.Name("settingsDidChange")
    static let settingsDidReset = Notification.Name("settingsDidReset")

    static let settingsClipboardMonitoringChanged = Notification.Name("settingsClipboardMonitoringChanged")
    static let settingsPollingIntervalChanged = Notification.Name("settingsPollingIntervalChanged")
    static let settingsShowInDockChanged = Notification.Name("settingsShowInDockChanged")
    static let settingsMaxItemsChanged = Notification.Name("settingsMaxItemsChanged")
    static let settingsRetentionChanged = Notification.Name("settingsRetentionChanged")

    static let settingsCaptureTypesChanged = Notification.Name("settingsCaptureTypesChanged")
    static let settingsDidRequestClearUnpinned = Notification.Name("settingsDidRequestClearUnpinned")
    static let settingsDidRequestClearAll = Notification.Name("settingsDidRequestClearAll")
    
    static let settingsThumbnailStyleChanged = Notification.Name("settingsThumbnailStyleChanged")
    static let settingsShowFileSizeChanged = Notification.Name("settingsShowFileSizeChanged")
    static let settingsCardCornerRadiusChanged = Notification.Name("settingsCardCornerRadiusChanged")

    static let settingsHotKeyChanged = Notification.Name("settingsHotKeyChanged")
    static let settingsExcludedAppsChanged = Notification.Name("settingsExcludedAppsChanged")
}

final class SettingsStore {
    static let shared = SettingsStore()

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let showInDock = "settings.showInDock"
        static let clipboardMonitoringEnabled = "settings.clipboardMonitoringEnabled"
        static let captureFiles = "settings.captureFiles"
        static let captureImages = "settings.captureImages"
        static let captureText = "settings.captureText"
        static let pollingInterval = "settings.pollingInterval"
        static let maxFileSizeMB = "settings.maxFileSizeMB"
        static let maxTextLength = "settings.maxTextLength"
        static let maxItems = "settings.maxItems"
        static let autoClearDays = "settings.autoClearDays"
        static let ignoreDuplicates = "settings.ignoreDuplicates"
        static let thumbnailStyle = "settings.thumbnailStyle"
        static let showFileSizeInGrid = "settings.showFileSizeInGrid"
        static let cardCornerRadius = "settings.cardCornerRadius"
        static let maxTextItems = "settings.maxTextItems"
        static let maxImageItems = "settings.maxImageItems"
        static let maxFileItems = "settings.maxFileItems"
        static let skipConcealedContent = "settings.skipConcealedContent"
        static let excludedAppBundleIDs = "settings.excludedAppBundleIDs"
        static let excludedAppNames = "settings.excludedAppNames"
        static let globalHotKeyEnabled = "settings.globalHotKeyEnabled"
        static let globalHotKeyKeyCode = "settings.globalHotKeyKeyCode"
        static let globalHotKeyModifiers = "settings.globalHotKeyModifiers"
        static let playCaptureSound = "settings.playCaptureSound"
        static let autoClosePopover = "settings.autoClosePopover"
    }

    private enum Defaults {
        static let showInDock = false
        static let clipboardMonitoringEnabled = true
        static let captureFiles = true
        static let captureImages = true
        static let captureText = true
        static let pollingInterval: TimeInterval = 0.5
        static let maxFileSizeMB = 200
        static let maxTextLength = 10_000
        static let maxItems = 200
        static let autoClearDays = 0
        static let ignoreDuplicates = false
        static let thumbnailStyle = "contain"
        static let showFileSizeInGrid = true
        static let cardCornerRadius = 12
        static let maxTextItems = 0      // 0 = no per-type cap (overall limit still applies)
        static let maxImageItems = 0
        static let maxFileItems = 0
        static let skipConcealedContent = true
        static let globalHotKeyEnabled = true
        static let globalHotKeyKeyCode = 9        // kVK_ANSI_V
        static let globalHotKeyModifiers = 768    // cmdKey | shiftKey (Carbon)
        static let playCaptureSound = false
        static let autoClosePopover = false
    }

    private init() {
        defaults.register(defaults: [
            Keys.showInDock: Defaults.showInDock,
            Keys.clipboardMonitoringEnabled: Defaults.clipboardMonitoringEnabled,
            Keys.captureFiles: Defaults.captureFiles,
            Keys.captureImages: Defaults.captureImages,
            Keys.captureText: Defaults.captureText,
            Keys.pollingInterval: Defaults.pollingInterval,
            Keys.maxFileSizeMB: Defaults.maxFileSizeMB,
            Keys.maxTextLength: Defaults.maxTextLength,
            Keys.maxItems: Defaults.maxItems,
            Keys.autoClearDays: Defaults.autoClearDays,
            Keys.ignoreDuplicates: Defaults.ignoreDuplicates,
            Keys.thumbnailStyle: Defaults.thumbnailStyle,
            Keys.showFileSizeInGrid: Defaults.showFileSizeInGrid,
            Keys.cardCornerRadius: Defaults.cardCornerRadius,
            Keys.maxTextItems: Defaults.maxTextItems,
            Keys.maxImageItems: Defaults.maxImageItems,
            Keys.maxFileItems: Defaults.maxFileItems,
            Keys.skipConcealedContent: Defaults.skipConcealedContent,
            Keys.globalHotKeyEnabled: Defaults.globalHotKeyEnabled,
            Keys.globalHotKeyKeyCode: Defaults.globalHotKeyKeyCode,
            Keys.globalHotKeyModifiers: Defaults.globalHotKeyModifiers,
            Keys.playCaptureSound: Defaults.playCaptureSound,
            Keys.autoClosePopover: Defaults.autoClosePopover,
        ])
    }

    private func bool(forKey key: String, default defaultValue: Bool) -> Bool {
        guard defaults.object(forKey: key) != nil else { return defaultValue }
        return defaults.bool(forKey: key)
    }

    private func int(forKey key: String, default defaultValue: Int) -> Int {
        guard defaults.object(forKey: key) != nil else { return defaultValue }
        return defaults.integer(forKey: key)
    }

    private func double(forKey key: String, default defaultValue: Double) -> Double {
        guard defaults.object(forKey: key) != nil else { return defaultValue }
        return defaults.double(forKey: key)
    }
    
    private func string(forKey key: String, default defaultValue: String) -> String {
        return defaults.string(forKey: key) ?? defaultValue
    }

    var showInDock: Bool {
        get { bool(forKey: Keys.showInDock, default: Defaults.showInDock) }
        set {
            defaults.set(newValue, forKey: Keys.showInDock)
            NotificationCenter.default.post(name: .settingsShowInDockChanged, object: nil)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    var clipboardMonitoringEnabled: Bool {
        get { bool(forKey: Keys.clipboardMonitoringEnabled, default: Defaults.clipboardMonitoringEnabled) }
        set {
            defaults.set(newValue, forKey: Keys.clipboardMonitoringEnabled)
            NotificationCenter.default.post(name: .settingsClipboardMonitoringChanged, object: nil)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    var captureFiles: Bool {
        get { bool(forKey: Keys.captureFiles, default: Defaults.captureFiles) }
        set {
            defaults.set(newValue, forKey: Keys.captureFiles)
            NotificationCenter.default.post(name: .settingsCaptureTypesChanged, object: nil)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    var captureImages: Bool {
        get { bool(forKey: Keys.captureImages, default: Defaults.captureImages) }
        set {
            defaults.set(newValue, forKey: Keys.captureImages)
            NotificationCenter.default.post(name: .settingsCaptureTypesChanged, object: nil)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    var captureText: Bool {
        get { bool(forKey: Keys.captureText, default: Defaults.captureText) }
        set {
            defaults.set(newValue, forKey: Keys.captureText)
            NotificationCenter.default.post(name: .settingsCaptureTypesChanged, object: nil)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    var pollingInterval: TimeInterval {
        get { double(forKey: Keys.pollingInterval, default: Defaults.pollingInterval) }
        set {
            defaults.set(newValue, forKey: Keys.pollingInterval)
            NotificationCenter.default.post(name: .settingsPollingIntervalChanged, object: nil)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    var maxFileSizeMB: Int {
        get { int(forKey: Keys.maxFileSizeMB, default: Defaults.maxFileSizeMB) }
        set {
            defaults.set(newValue, forKey: Keys.maxFileSizeMB)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    var maxTextLength: Int {
        get { int(forKey: Keys.maxTextLength, default: Defaults.maxTextLength) }
        set {
            defaults.set(newValue, forKey: Keys.maxTextLength)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    var maxItems: Int {
        get { int(forKey: Keys.maxItems, default: Defaults.maxItems) }
        set {
            defaults.set(newValue, forKey: Keys.maxItems)
            NotificationCenter.default.post(name: .settingsMaxItemsChanged, object: nil)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    var autoClearDays: Int {
        get { int(forKey: Keys.autoClearDays, default: Defaults.autoClearDays) }
        set {
            defaults.set(newValue, forKey: Keys.autoClearDays)
            NotificationCenter.default.post(name: .settingsRetentionChanged, object: nil)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    var ignoreDuplicates: Bool {
        get { bool(forKey: Keys.ignoreDuplicates, default: Defaults.ignoreDuplicates) }
        set {
            defaults.set(newValue, forKey: Keys.ignoreDuplicates)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    // MARK: - Per-Type Limits (0 = no per-type cap)

    var maxTextItems: Int {
        get { int(forKey: Keys.maxTextItems, default: Defaults.maxTextItems) }
        set {
            defaults.set(newValue, forKey: Keys.maxTextItems)
            NotificationCenter.default.post(name: .settingsMaxItemsChanged, object: nil)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    var maxImageItems: Int {
        get { int(forKey: Keys.maxImageItems, default: Defaults.maxImageItems) }
        set {
            defaults.set(newValue, forKey: Keys.maxImageItems)
            NotificationCenter.default.post(name: .settingsMaxItemsChanged, object: nil)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    var maxFileItems: Int {
        get { int(forKey: Keys.maxFileItems, default: Defaults.maxFileItems) }
        set {
            defaults.set(newValue, forKey: Keys.maxFileItems)
            NotificationCenter.default.post(name: .settingsMaxItemsChanged, object: nil)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    // MARK: - Privacy

    var skipConcealedContent: Bool {
        get { bool(forKey: Keys.skipConcealedContent, default: Defaults.skipConcealedContent) }
        set {
            defaults.set(newValue, forKey: Keys.skipConcealedContent)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    /// Bundle IDs whose copies are never captured
    var excludedAppBundleIDs: [String] {
        get { defaults.stringArray(forKey: Keys.excludedAppBundleIDs) ?? [] }
        set {
            defaults.set(newValue, forKey: Keys.excludedAppBundleIDs)
            NotificationCenter.default.post(name: .settingsExcludedAppsChanged, object: nil)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    /// Display names parallel to excludedAppBundleIDs (for the settings list)
    var excludedAppNames: [String] {
        get { defaults.stringArray(forKey: Keys.excludedAppNames) ?? [] }
        set { defaults.set(newValue, forKey: Keys.excludedAppNames) }
    }

    // MARK: - Global Hotkey

    var globalHotKeyEnabled: Bool {
        get { bool(forKey: Keys.globalHotKeyEnabled, default: Defaults.globalHotKeyEnabled) }
        set {
            defaults.set(newValue, forKey: Keys.globalHotKeyEnabled)
            NotificationCenter.default.post(name: .settingsHotKeyChanged, object: nil)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    var globalHotKeyKeyCode: Int {
        get { int(forKey: Keys.globalHotKeyKeyCode, default: Defaults.globalHotKeyKeyCode) }
        set { defaults.set(newValue, forKey: Keys.globalHotKeyKeyCode) }
    }

    var globalHotKeyModifiers: Int {
        get { int(forKey: Keys.globalHotKeyModifiers, default: Defaults.globalHotKeyModifiers) }
        set { defaults.set(newValue, forKey: Keys.globalHotKeyModifiers) }
    }

    func setGlobalHotKey(keyCode: Int, modifiers: Int) {
        defaults.set(keyCode, forKey: Keys.globalHotKeyKeyCode)
        defaults.set(modifiers, forKey: Keys.globalHotKeyModifiers)
        NotificationCenter.default.post(name: .settingsHotKeyChanged, object: nil)
        NotificationCenter.default.post(name: .settingsDidChange, object: nil)
    }

    // MARK: - Feedback

    var playCaptureSound: Bool {
        get { bool(forKey: Keys.playCaptureSound, default: Defaults.playCaptureSound) }
        set {
            defaults.set(newValue, forKey: Keys.playCaptureSound)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    // MARK: - Popover Behavior

    /// When on, the popover closes shortly after the pointer leaves it
    var autoClosePopover: Bool {
        get { bool(forKey: Keys.autoClosePopover, default: Defaults.autoClosePopover) }
        set {
            defaults.set(newValue, forKey: Keys.autoClosePopover)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }
    
    // MARK: - Appearance Settings
    
    var thumbnailStyle: DesignSystem.ThumbnailStyle {
        get {
            let raw = string(forKey: Keys.thumbnailStyle, default: Defaults.thumbnailStyle)
            return DesignSystem.ThumbnailStyle(rawValue: raw) ?? .contain
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.thumbnailStyle)
            NotificationCenter.default.post(name: .settingsThumbnailStyleChanged, object: nil)
            NotificationCenter.default.post(name: .gridDensityChanged, object: nil) // Trigger relayout
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }
    
    var showFileSizeInGrid: Bool {
        get { bool(forKey: Keys.showFileSizeInGrid, default: Defaults.showFileSizeInGrid) }
        set {
            defaults.set(newValue, forKey: Keys.showFileSizeInGrid)
            NotificationCenter.default.post(name: .settingsShowFileSizeChanged, object: nil)
            NotificationCenter.default.post(name: .gridDensityChanged, object: nil)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }
    
    var cardCornerRadius: Int {
        get { int(forKey: Keys.cardCornerRadius, default: Defaults.cardCornerRadius) }
        set {
            defaults.set(newValue, forKey: Keys.cardCornerRadius)
            NotificationCenter.default.post(name: .settingsCardCornerRadiusChanged, object: nil)
            NotificationCenter.default.post(name: .gridDensityChanged, object: nil)
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
        }
    }

    var launchAtLoginEnabled: Bool {
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return false
    }

    @discardableResult
    func setLaunchAtLoginEnabled(_ enabled: Bool) -> Bool {
        guard #available(macOS 13.0, *) else { return false }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            NotificationCenter.default.post(name: .settingsDidChange, object: nil)
            return true
        } catch {
            return false
        }
    }

    func resetToDefaults() {
        // Every settings key uses the "settings." prefix; removing by prefix
        // keeps this from drifting out of sync as keys are added
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("settings.") {
            defaults.removeObject(forKey: key)
        }
        // View mode / density live under GridDensityManager's bare keys
        defaults.removeObject(forKey: "gridDensity")
        defaults.removeObject(forKey: "viewMode")

        _ = setLaunchAtLoginEnabled(false)

        NotificationCenter.default.post(name: .settingsHotKeyChanged, object: nil)
        NotificationCenter.default.post(name: .settingsExcludedAppsChanged, object: nil)
        NotificationCenter.default.post(name: .settingsShowInDockChanged, object: nil)
        NotificationCenter.default.post(name: .gridDensityChanged, object: nil)
        NotificationCenter.default.post(name: .viewModeChanged, object: nil)
        NotificationCenter.default.post(name: .settingsPollingIntervalChanged, object: nil)
        NotificationCenter.default.post(name: .settingsDidReset, object: nil)
        NotificationCenter.default.post(name: .settingsDidChange, object: nil)
    }
}
