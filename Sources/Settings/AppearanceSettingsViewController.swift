import Cocoa

final class AppearanceSettingsViewController: SettingsPaneViewController {
    private let densityControl = NSSegmentedControl(labels: ["Compact", "Comfortable", "Large"], trackingMode: .selectOne, target: nil, action: nil)
    private let thumbnailStyleControl = NSSegmentedControl(labels: ["Contain", "Cover"], trackingMode: .selectOne, target: nil, action: nil)
    private lazy var showFileSizeToggle = makeSwitch(action: #selector(showFileSizeChanged))
    private let cornerRadiusControl = NSSegmentedControl(labels: ["Subtle", "Rounded", "Round"], trackingMode: .selectOne, target: nil, action: nil)

    private let cornerRadii = [4, 12, 20]

    init() {
        super.init(title: "Appearance", symbolName: "paintbrush")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        configureControls()
        buildSections()
        applyState()

        // Density is owned by GridDensityManager and can change from the
        // popover toolbar; keep the segmented control in sync
        NotificationCenter.default.addObserver(self, selector: #selector(densityDidChangeExternally), name: .gridDensityChanged, object: nil)
    }

    private func configureControls() {
        for control in [densityControl, thumbnailStyleControl, cornerRadiusControl] {
            control.controlSize = .small
            control.segmentStyle = .rounded
            control.target = self
        }
        densityControl.action = #selector(densityChanged)
        thumbnailStyleControl.action = #selector(thumbnailStyleChanged)
        cornerRadiusControl.action = #selector(cornerRadiusChanged)
    }

    private func buildSections() {
        addSection(makeSection(
            title: "Grid Layout",
            rows: [
                makeRow(label: "Grid density", control: densityControl),
                makeRow(label: "Thumbnail style", control: thumbnailStyleControl),
            ]
        ))

        addSection(makeSection(
            title: "Cards",
            rows: [
                makeRow(label: "Card corners", control: cornerRadiusControl),
                makeRow(label: "Show file size", control: showFileSizeToggle),
            ]
        ))
    }

    @objc private func densityChanged() {
        let densities: [DesignSystem.CardSize] = [.compact, .comfortable, .large]
        let index = densityControl.selectedSegment
        guard densities.indices.contains(index) else { return }
        GridDensityManager.shared.currentDensity = densities[index]
    }

    @objc private func densityDidChangeExternally() {
        applyState()
    }

    @objc private func thumbnailStyleChanged() {
        let styles: [DesignSystem.ThumbnailStyle] = [.contain, .cover]
        let index = thumbnailStyleControl.selectedSegment
        guard styles.indices.contains(index) else { return }
        SettingsStore.shared.thumbnailStyle = styles[index]
    }

    @objc private func showFileSizeChanged() {
        SettingsStore.shared.showFileSizeInGrid = showFileSizeToggle.state == .on
    }

    @objc private func cornerRadiusChanged() {
        let index = cornerRadiusControl.selectedSegment
        guard cornerRadii.indices.contains(index) else { return }
        SettingsStore.shared.cardCornerRadius = cornerRadii[index]
    }

    override func applyState() {
        switch GridDensityManager.shared.currentDensity {
        case .compact: densityControl.selectedSegment = 0
        case .comfortable: densityControl.selectedSegment = 1
        case .large: densityControl.selectedSegment = 2
        }

        thumbnailStyleControl.selectedSegment = (SettingsStore.shared.thumbnailStyle == .contain) ? 0 : 1
        showFileSizeToggle.state = SettingsStore.shared.showFileSizeInGrid ? .on : .off

        let radius = SettingsStore.shared.cardCornerRadius
        cornerRadiusControl.selectedSegment = cornerRadii.firstIndex(of: radius)
            ?? (radius < 8 ? 0 : radius < 16 ? 1 : 2)
    }
}
