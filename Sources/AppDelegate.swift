import Cocoa

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusBarItem: NSStatusItem!
    var popover: NSPopover!
    var fileShelfViewController: FileShelfViewController!
    var clipboardMonitor: ClipboardMonitor!
    var window: NSWindow!
    
    // App version information
    static var appVersion: String {
        return Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }
    
    static var buildNumber: String {
        return Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }
    
    static var appName: String {
        return Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "ShelfSpace"
    }
    
    static var copyright: String {
        return Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String ?? "Copyright © 2026 Dipu"
    }
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenuBar()
        setupPopover()
        setupClipboardMonitor()
        setupGlobalHotKey()

        applyActivationPolicy()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applyActivationPolicy),
            name: .settingsShowInDockChanged,
            object: nil
        )

        // Dev convenience: `open ShelfSpace.app --args --settings`
        if CommandLine.arguments.contains("--settings") {
            showSettingsWindow()
        }

        // Dev convenience: `open ShelfSpace.app --args --popover` opens the popover at launch
        if CommandLine.arguments.contains("--popover") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                NSApp.activate(ignoringOtherApps: true)
                self?.showPopover(nil)
            }
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(popoverShouldAutoClose),
            name: .popoverShouldAutoClose,
            object: nil
        )
    }

    @objc private func popoverShouldAutoClose() {
        closePopover(nil)
    }

    @objc private func applyActivationPolicy() {
        NSApp.setActivationPolicy(SettingsStore.shared.showInDock ? .regular : .accessory)
    }

    private func setupGlobalHotKey() {
        HotKeyManager.shared.start { [weak self] in
            guard let self = self else { return }
            if self.popover.isShown {
                self.closePopover(nil)
            } else {
                NSApp.activate(ignoringOtherApps: true)
                self.showPopover(nil)
            }
        }
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        clipboardMonitor.stop()
    }
    
    private func setupMenuBar() {
        statusBarItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        
        if let button = statusBarItem.button {
            // Use SF Symbol for the menu bar icon
            button.image = NSImage(systemSymbolName: "cube.box", accessibilityDescription: "ShelfSpace")
            button.action = #selector(statusBarButtonClicked(_:))
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    @objc private func statusBarButtonClicked(_ sender: AnyObject?) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showStatusBarMenu()
        } else {
            togglePopover(sender)
        }
    }

    private func showStatusBarMenu() {
        let menu = NSMenu()

        let openItem = NSMenuItem(title: "Open ShelfSpace", action: #selector(showPopover(_:)), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(showSettingsWindow), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit ShelfSpace", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        // Assign temporarily so left-click keeps toggling the popover
        statusBarItem.menu = menu
        statusBarItem.button?.performClick(nil)
        statusBarItem.menu = nil
    }

    @objc private func showSettingsWindow() {
        SettingsWindowController.shared.show()
    }
    
    private func setupPopover() {
        popover = NSPopover()
        popover.contentSize = NSSize(width: 420, height: 600)
        popover.behavior = .semitransient // Changed from .transient to allow drag and drop
        popover.animates = true
        
        fileShelfViewController = FileShelfViewController()
        popover.contentViewController = fileShelfViewController
        // Load the view now so persisted items, retention, and orphan cleanup
        // run at launch instead of on first popover open
        _ = fileShelfViewController.view
    }
    
    private func setupClipboardMonitor() {
        clipboardMonitor = ClipboardMonitor { [weak self] items in
            DispatchQueue.main.async {
                self?.fileShelfViewController.addItems(items)
            }
        }
        if SettingsStore.shared.clipboardMonitoringEnabled {
            clipboardMonitor.start()
        }
    }
    
    @objc func togglePopover(_ sender: AnyObject?) {
        if popover.isShown {
            closePopover(sender)
        } else {
            showPopover(sender)
        }
    }
    
    @objc func showPopover(_ sender: AnyObject?) {
        if let button = statusBarItem.button {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            animatePopoverContent(opening: true)
        }
    }

    @objc func closePopover(_ sender: AnyObject?) {
        guard popover.isShown else { return }
        animatePopoverContent(opening: false) { [weak self] in
            self?.popover.performClose(sender)
        }
    }

    /// Grow/contract the popover content from its top edge (where it hangs
    /// off the menu bar) with a quick fade.
    private func animatePopoverContent(opening: Bool, completion: (() -> Void)? = nil) {
        guard fileShelfViewController.isViewLoaded else {
            completion?()
            return
        }
        let view = fileShelfViewController.view
        guard let layer = view.layer else {
            completion?()
            return
        }
        layer.removeAllAnimations()

        // Scale around the top-center; compensate position for the new anchor
        let bounds = layer.bounds
        let anchor = CGPoint(x: 0.5, y: view.isFlipped ? 0 : 1)
        if layer.anchorPoint != anchor {
            let old = layer.anchorPoint
            layer.position = CGPoint(
                x: layer.position.x + (anchor.x - old.x) * bounds.width,
                y: layer.position.y + (anchor.y - old.y) * bounds.height
            )
            layer.anchorPoint = anchor
        }

        let group = CAAnimationGroup()
        if opening {
            // Springy grow out of the menu bar with a slight drop and overshoot
            let scale = CASpringAnimation(keyPath: "transform.scale")
            scale.fromValue = 0.86
            scale.toValue = 1.0
            scale.damping = 15
            scale.stiffness = 280
            scale.mass = 0.9
            scale.initialVelocity = 4
            scale.duration = scale.settlingDuration

            let drop = CASpringAnimation(keyPath: "transform.translation.y")
            drop.fromValue = view.isFlipped ? -10 : 10   // start tucked toward the bar
            drop.toValue = 0
            drop.damping = 15
            drop.stiffness = 280
            drop.mass = 0.9
            drop.duration = drop.settlingDuration

            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.0
            fade.toValue = 1.0
            fade.duration = 0.16

            group.animations = [scale, drop, fade]
            group.duration = scale.settlingDuration
        } else {
            // Suck back up into the menu bar
            let scale = CABasicAnimation(keyPath: "transform.scale")
            scale.fromValue = 1.0
            scale.toValue = 0.9

            let lift = CABasicAnimation(keyPath: "transform.translation.y")
            lift.fromValue = 0
            lift.toValue = view.isFlipped ? -12 : 12

            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1.0
            fade.toValue = 0.0

            group.animations = [scale, lift, fade]
            group.duration = 0.16
            group.timingFunction = CAMediaTimingFunction(name: .easeIn)
            // Keep the collapsed end state visible until performClose runs
            group.fillMode = .forwards
        }
        group.isRemovedOnCompletion = opening

        CATransaction.begin()
        CATransaction.setCompletionBlock {
            completion?()
            if !opening {
                // Clear the collapsed state so the next open starts fresh
                layer.removeAllAnimations()
            }
        }
        layer.add(group, forKey: "popoverToggle")
        CATransaction.commit()

        if opening {
            fileShelfViewController.animateOpenCascade()
        }
    }
    
    @objc func quitApp() {
        NSApplication.shared.terminate(nil)
    }
} 