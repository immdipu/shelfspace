import Cocoa

final class ClipboardSettingsViewController: SettingsPaneViewController {
    private lazy var monitoringToggle = makeSwitch(action: #selector(monitoringToggled))
    private lazy var captureFilesToggle = makeSwitch(action: #selector(captureFilesToggled))
    private lazy var captureImagesToggle = makeSwitch(action: #selector(captureImagesToggled))
    private lazy var captureTextToggle = makeSwitch(action: #selector(captureTextToggled))
    private lazy var ignoreDuplicatesToggle = makeSwitch(action: #selector(ignoreDuplicatesToggled))
    private lazy var captureSoundToggle = makeSwitch(action: #selector(captureSoundToggled))

    private lazy var pollingPopup = makeSmallPopup(titles: pollingLabels, action: #selector(pollingIntervalChanged))
    private lazy var maxFileSizePopup = makeSmallPopup(titles: maxFileSizesMB.map { "\($0) MB" }, action: #selector(maxFileSizeChanged))
    private lazy var maxTextLengthPopup = makeSmallPopup(titles: maxTextLengths.map { $0.formattedWithSeparator }, action: #selector(maxTextLengthChanged))

    private let pollingIntervals: [TimeInterval] = [0.25, 0.5, 1.0, 2.0]
    private let pollingLabels = ["0.25s", "0.5s", "1s", "2s"]
    private let maxFileSizesMB = [50, 100, 200, 500]
    private let maxTextLengths = [2_000, 10_000, 50_000, 100_000]

    init() {
        super.init(title: "Clipboard", symbolName: "doc.on.clipboard")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildSections()
        applyState()
    }

    private func buildSections() {
        addSection(makeSection(
            title: "Monitoring",
            rows: [
                makeRow(label: "Enable clipboard monitoring", control: monitoringToggle),
                makeRow(label: "Polling interval", control: pollingPopup),
                makeRow(
                    label: "Ignore duplicates",
                    description: "Skip items identical to one already captured",
                    control: ignoreDuplicatesToggle
                ),
                makeRow(
                    label: "Capture sound",
                    description: "Play a subtle sound when something is captured",
                    control: captureSoundToggle
                )
            ]
        ))

        addSection(makeSection(
            title: "Capture Types",
            rows: [
                makeRow(label: "Files", control: captureFilesToggle),
                makeRow(label: "Images", control: captureImagesToggle),
                makeRow(label: "Text", control: captureTextToggle)
            ]
        ))

        addSection(makeSection(
            title: "Size Limits",
            rows: [
                makeRow(label: "Max file size", control: maxFileSizePopup),
                makeRow(label: "Max text length", control: maxTextLengthPopup)
            ]
        ))
    }

    @objc private func monitoringToggled() {
        SettingsStore.shared.clipboardMonitoringEnabled = monitoringToggle.state == .on
    }

    @objc private func captureFilesToggled() {
        SettingsStore.shared.captureFiles = captureFilesToggle.state == .on
        warnIfNothingCaptured()
    }

    @objc private func captureImagesToggled() {
        SettingsStore.shared.captureImages = captureImagesToggle.state == .on
        warnIfNothingCaptured()
    }

    @objc private func captureTextToggled() {
        SettingsStore.shared.captureText = captureTextToggle.state == .on
        warnIfNothingCaptured()
    }

    private func warnIfNothingCaptured() {
        let settings = SettingsStore.shared
        guard !settings.captureFiles, !settings.captureImages, !settings.captureText,
              let window = view.window else { return }
        let alert = NSAlert()
        alert.messageText = "Nothing will be captured"
        alert.informativeText = "All capture types are off, so ShelfSpace won't collect anything from the clipboard until one is re-enabled."
        alert.alertStyle = .informational
        alert.beginSheetModal(for: window)
    }

    @objc private func ignoreDuplicatesToggled() {
        SettingsStore.shared.ignoreDuplicates = ignoreDuplicatesToggle.state == .on
    }

    @objc private func captureSoundToggled() {
        SettingsStore.shared.playCaptureSound = captureSoundToggle.state == .on
        if SettingsStore.shared.playCaptureSound {
            NSSound(named: "Pop")?.play()
        }
    }

    @objc private func pollingIntervalChanged() {
        let index = pollingPopup.indexOfSelectedItem
        guard pollingIntervals.indices.contains(index) else { return }
        SettingsStore.shared.pollingInterval = pollingIntervals[index]
    }

    @objc private func maxFileSizeChanged() {
        let index = maxFileSizePopup.indexOfSelectedItem
        guard maxFileSizesMB.indices.contains(index) else { return }
        SettingsStore.shared.maxFileSizeMB = maxFileSizesMB[index]
    }

    @objc private func maxTextLengthChanged() {
        let index = maxTextLengthPopup.indexOfSelectedItem
        guard maxTextLengths.indices.contains(index) else { return }
        SettingsStore.shared.maxTextLength = maxTextLengths[index]
    }

    override func applyState() {
        let settings = SettingsStore.shared
        monitoringToggle.state = settings.clipboardMonitoringEnabled ? .on : .off
        captureFilesToggle.state = settings.captureFiles ? .on : .off
        captureImagesToggle.state = settings.captureImages ? .on : .off
        captureTextToggle.state = settings.captureText ? .on : .off
        ignoreDuplicatesToggle.state = settings.ignoreDuplicates ? .on : .off
        captureSoundToggle.state = settings.playCaptureSound ? .on : .off

        select(settings.pollingInterval, in: pollingPopup, options: pollingIntervals) { "\($0)s" }
        select(settings.maxFileSizeMB, in: maxFileSizePopup, options: maxFileSizesMB) { "\($0) MB" }
        select(settings.maxTextLength, in: maxTextLengthPopup, options: maxTextLengths) { $0.formattedWithSeparator }
    }
}

extension Int {
    var formattedWithSeparator: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: self)) ?? "\(self)"
    }
}
