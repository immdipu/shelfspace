import Cocoa

final class AboutSettingsViewController: SettingsPaneViewController {
    init() {
        super.init(title: "About", symbolName: "info.circle")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        addSection(makeAppInfoCard())
        addSection(makeSection(
            title: "Links",
            rows: [
                makeActionRow(title: "GitHub", description: "View source code", buttonTitle: "Open", action: #selector(openGitHub)),
                makeActionRow(title: "Report Issue", description: "Found a bug?", buttonTitle: "Report", action: #selector(reportIssue))
            ]
        ))
    }

    private func makeAppInfoCard() -> NSView {
        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let cardView = makeCard()
        container.addSubview(cardView)

        // The real app icon, not a hand-drawn approximation
        let iconView = NSImageView()
        iconView.image = NSApp.applicationIconImage
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(iconView)

        let titleLabel = NSTextField(labelWithString: AppDelegate.appName)
        titleLabel.font = NSFont.systemFont(ofSize: 18, weight: .semibold)
        titleLabel.textColor = AppColors.textPrimary
        titleLabel.alignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(titleLabel)

        let versionLabel = NSTextField(labelWithString: "Version \(AppDelegate.appVersion) (\(AppDelegate.buildNumber))")
        versionLabel.font = NSFont.systemFont(ofSize: 11)
        versionLabel.textColor = AppColors.textSecondary
        versionLabel.alignment = .center
        versionLabel.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(versionLabel)

        let copyrightLabel = NSTextField(labelWithString: AppDelegate.copyright)
        copyrightLabel.font = NSFont.systemFont(ofSize: 10)
        copyrightLabel.textColor = AppColors.textTertiary
        copyrightLabel.alignment = .center
        copyrightLabel.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(copyrightLabel)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: container.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            cardView.bottomAnchor.constraint(equalTo: container.bottomAnchor),

            iconView.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 20),
            iconView.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 72),
            iconView.heightAnchor.constraint(equalToConstant: 72),

            titleLabel.topAnchor.constraint(equalTo: iconView.bottomAnchor, constant: 8),
            titleLabel.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),

            versionLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            versionLabel.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),

            copyrightLabel.topAnchor.constraint(equalTo: versionLabel.bottomAnchor, constant: 6),
            copyrightLabel.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),
            copyrightLabel.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -20),
        ])

        return container
    }

    @objc private func openGitHub() {
        if let url = URL(string: "https://github.com/immdipu/shelfspace") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func reportIssue() {
        if let url = URL(string: "https://github.com/immdipu/shelfspace/issues") {
            NSWorkspace.shared.open(url)
        }
    }
}
