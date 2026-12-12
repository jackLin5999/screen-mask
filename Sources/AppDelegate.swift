import AppKit
import Carbon

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let defaults = UserDefaults.standard
    private lazy var preferences = Preferences(restoring: defaults)
    private lazy var overlay = OverlayPanel()
    private let overlayView = OverlayView()
    private lazy var lockedPreview = LockedPreviewPanel(overlay: overlayView)
    private lazy var shortcuts = GlobalShortcuts()
    private var shortcutErrors: [ShortcutAction: ShortcutError] = [:]
    private let visibilityItem = NSMenuItem()
    private let editingItem = NSMenuItem()
    private var statusItem: NSStatusItem?
    private var settings: SettingsWindow?
    private var revealing = false
    private var revealTimer: Timer?
    private let mosaic = MosaicCapture()
    private var captureFailure: String?
    private var sleeping = false
    private var sessionInactive = false
    private var displays: [Display] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        overlay.contentView = overlayView
        overlayView.onCommit = { [weak self] moved in
            if moved { self?.savePlacement() }
            self?.refreshMosaic()
        }
        overlayView.onDragChanged = { [weak self] in self?.refreshMosaic() }
        overlayView.onMousePreviewChanged = { [weak self] in self?.refreshOverlay() }
        overlayView.onStandardProportionsChange = { [weak self] enabled in
            guard let self else { return }
            self.preferences.standardShape = enabled
            self.save()
        }
        mosaic.onImage = { [weak self] in self?.overlayView.mosaicImage = $0 }
        mosaic.onAwaitingFirstFrame = { [weak self] in self?.overlayView.awaitingMosaicFrame = $0 }
        mosaic.onFailure = { [weak self] message in
            guard let self, self.captureFailure != message else { return }
            self.captureFailure = message
            self.updateMosaicStatus()
        }
        displays = Display.connected
        restorePlacement()
        updateAppearance()
        setupMenu()
        shortcuts.onEvent = { [weak self] action, down in self?.handleShortcut(action, down: down) }
        for action in ShortcutAction.allCases {
            do {
                try shortcuts.assign(preferences.shortcut(for: action), to: action)
            } catch {
                shortcutErrors[action] = error
            }
        }

        NotificationCenter.default.addObserver(self, selector: #selector(displaysChanged(_:)),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(self, selector: #selector(captureAvailabilityChanged(_:)), name: name, object: nil)
        }
        refreshOverlay()
    }

    func applicationWillTerminate(_ notification: Notification) {
        overlayView.finishDrag()
        if preferences.placement == nil { rememberPlacement() }
        save()
        mosaic.show(nil)
    }

    private func setupMenu() {
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = status.button {
            let icon = NSImage(systemSymbolName: "captions.bubble", accessibilityDescription: "Screen Mask")
            icon?.isTemplate = true
            button.image = icon
            button.toolTip = "Screen Mask"
        }
        let menu = NSMenu()
        menu.delegate = self
        visibilityItem.action = #selector(toggleVisibility)
        editingItem.action = #selector(toggleEditing)
        for item in [visibilityItem, editingItem] {
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let preferencesItem = NSMenuItem(title: "设置…", action: #selector(showSettings), keyEquivalent: "")
        preferencesItem.target = self
        menu.addItem(preferencesItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "退出 Screen Mask", action: #selector(NSApplication.terminate(_:)),
                                keyEquivalent: ""))
        status.menu = menu
        statusItem = status
    }

    func menuWillOpen(_ menu: NSMenu) {
        visibilityItem.title = preferences.visible ? "隐藏遮挡" : "显示遮挡"
        editingItem.title = preferences.editing ? "锁定遮挡" : "编辑遮挡"
        visibilityItem.toolTip = shortcuts.activeShortcut(for: .toggle)?.label
        editingItem.toolTip = shortcuts.activeShortcut(for: .edit)?.label
    }

    @objc private func toggleVisibility() {
        overlayView.finishDrag()
        preferences.visible.toggle()
        save()
        refreshOverlay()
    }

    @objc private func toggleEditing() {
        preferences.editing.toggle()
        if preferences.editing { preferences.visible = true }
        save()
        refreshOverlay()
    }

    private func handleShortcut(_ action: ShortcutAction, down: Bool) {
        if !down {
            if action == .reveal { stopRevealing() }
            return
        }
        if let settings, settings.isKeyWindow, settings.recording != nil {
            if let shortcut = shortcuts.activeShortcut(for: action) { settings.capture(shortcut) }
            return
        }
        switch action {
        case .toggle: toggleVisibility()
        case .edit: toggleEditing()
        case .reveal: startRevealing()
        }
    }

    private func startRevealing() {
        guard preferences.visible, !revealing,
              let shortcut = shortcuts.activeShortcut(for: .reveal) else { return }
        overlayView.finishDrag()
        overlayView.hideLockedPreviewHandle()
        revealing = true
        refreshOverlay()
        // Carbon delivers the key-up event. Also end the hold when a modifier is released first.
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            if GetCurrentKeyModifiers() & shortcut.modifiers != shortcut.modifiers {
                MainActor.assumeIsolated { self?.stopRevealing() }
            }
        }
        revealTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func captureAvailabilityChanged(_ notification: Notification) {
        switch notification.name {
        case NSWorkspace.willSleepNotification: sleeping = true
        case NSWorkspace.didWakeNotification: sleeping = false
        case NSWorkspace.sessionDidResignActiveNotification: sessionInactive = true
        case NSWorkspace.sessionDidBecomeActiveNotification: sessionInactive = false
        default: return
        }
        if sleeping || sessionInactive {
            overlayView.endMousePreview(restoreHandle: false)
            stopRevealing()
        }
        refreshMosaic()
    }

    private func stopRevealing() {
        revealTimer?.invalidate()
        revealTimer = nil
        guard revealing else { return }
        revealing = false
        refreshOverlay()
    }

    private func refreshOverlay() {
        overlayView.editing = preferences.editing
        overlay.ignoresMouseEvents = !preferences.editing
        // Keep the transparent window ordered during a mouse hold so it can receive mouseUp.
        let showWindow = preferences.visible && (!revealing || overlayView.isHoldingPreview)
            && (preferences.editing || preferences.opacity > 0)
            && !NSScreen.screens.isEmpty
        if showWindow {
            refreshMosaic(visible: true)
            if !overlay.isVisible {
                overlay.orderFrontRegardless()
                refreshMosaic()
            }
        } else {
            overlay.orderOut(nil)
            overlayView.endMousePreview(restoreHandle: false)
            refreshMosaic(visible: false)
        }
        lockedPreview.update(visible: showWindow)
    }

    private func refreshMosaic(visible: Bool? = nil) {
        guard preferences.usesMosaic, preferences.opacity > 0, !sleeping, !sessionInactive,
              CGPreflightScreenCaptureAccess() else {
            mosaic.show(nil)
            return
        }
        guard visible ?? overlay.isVisible, !revealing, !overlayView.isHoldingPreview else {
            mosaic.pause()
            return
        }
        guard let screen = NSScreen.screens.first(where: {
                  $0.frame.contains(CGPoint(x: overlay.frame.midX, y: overlay.frame.midY))
              }) ?? overlay.screen,
              let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              overlay.windowNumber > 0 else {
            mosaic.show(nil)
            return
        }
        mosaic.show(MosaicRegion(displayID: displayID.uint32Value, displayFrame: screen.frame,
                                 overlayWindowID: CGWindowID(overlay.windowNumber), overlayFrame: overlay.frame),
                    dragging: overlayView.isDragging)
    }

    private func updateMosaicStatus() {
        guard let settings else { return }
        let message: String?
        if !preferences.usesMosaic {
            message = nil
        } else if !CGPreflightScreenCaptureAccess() {
            message = "请在系统设置的「隐私与安全性」中允许屏幕录制，然后重新打开 Screen Mask。授权前会使用纯色遮挡。"
        } else {
            message = captureFailure
        }
        settings.updateMosaicStatus(message)
    }

    private func restorePlacement() {
        guard let primary = displays.first else { return }
        let square = preferences.shape.keepsSquareBounds
        let frame: CGRect
        if let placement = preferences.placement {
            let display = displays.first { $0.id == placement.displayID } ?? primary
            frame = placement.frame(on: display)
        } else {
            frame = Placement.fitted(Placement.initialFrame(on: primary), in: primary.frame, square: square)
        }
        overlay.setFrame(frame, display: true)
    }

    @objc private func displaysChanged(_ notification: Notification) {
        let connected = Display.connected
        if connected != displays {
            displays = connected
            overlayView.cancelDrag()
            restorePlacement()
        }
        refreshOverlay()
    }

    private func savePlacement() {
        rememberPlacement()
        save()
    }

    private func rememberPlacement() {
        guard let display = Display.best(for: overlay.frame, in: Display.connected) else { return }
        preferences.placement = Placement(frame: overlay.frame, display: display)
    }

    private func updateAppearance() {
        overlayView.shape = preferences.shape
        overlayView.standardProportions = preferences.usesStandardShape
        overlayView.color = preferences.color.native
        overlayView.opacity = preferences.opacity
    }

    private func save() {
        preferences.save(to: defaults)
    }

    private func setShape(_ shape: MaskShape) {
        guard preferences.shape != shape else { return }
        overlayView.finishDrag()
        if preferences.placement == nil { rememberPlacement() }
        let restored = preferences.selectShape(shape)
        if restored {
            restorePlacement()
        } else if let display = Display.best(for: overlay.frame, in: Display.connected) {
            let frame: CGRect
            if shape == .subtitleBar {
                frame = Placement.subtitleFrame(on: display,
                    centeredAt: CGPoint(x: overlay.frame.midX, y: overlay.frame.midY))
            } else if shape.defaultsToStandardProportions {
                frame = Placement.matchingAspect(of: overlay.frame, ratio: shape.standardAspectRatio, in: display.frame)
            } else {
                frame = Placement.fitted(overlay.frame, in: display.frame, square: shape.keepsSquareBounds)
            }
            if overlay.frame != frame { overlay.setFrame(frame, display: true) }
            preferences.placement = Placement(frame: frame, display: display)
        }
        updateAppearance()
        settings?.updateAppearance(preferences)
        updateMosaicStatus()
        save()
        refreshOverlay()
    }

    @objc private func showSettings() {
        stopRevealing()
        if settings == nil {
            let window = SettingsWindow()
            window.onShape = { [weak self] shape in self?.setShape(shape) }
            window.onStyle = { [weak self] enabled in
                guard let self else { return }
                self.preferences.mosaic = enabled
                self.save()
                if enabled && !CGPreflightScreenCaptureAccess() {
                    _ = CGRequestScreenCaptureAccess()
                }
                self.settings?.updateAppearance(self.preferences)
                self.refreshMosaic()
                self.updateMosaicStatus()
            }
            window.onColor = { [weak self] color in
                guard let self, let color = MaskColor(color) else { return }
                self.preferences.color = color
                self.updateAppearance()
                self.save()
            }
            window.onOpacity = { [weak self] opacity in
                guard let self else { return }
                self.preferences.opacity = opacity
                self.updateAppearance()
                self.refreshOverlay()
                self.save()
            }
            window.onShortcut = { [weak self] action, shortcut in
                self?.setShortcut(shortcut, for: action)
            }
            settings = window
        }
        guard let settings else { return }
        settings.updateAppearance(preferences)
        refreshMosaic()
        mosaic.retry()
        updateMosaicStatus()
        refreshShortcutLabels()
        let warnings = ShortcutAction.allCases.compactMap { action in
            shortcutErrors[action].map { "\(action.title) · \($0.message)" }
        }
        settings.report(warnings.joined(separator: "\n"), error: !warnings.isEmpty)
        NSColorPanel.shared.showsAlpha = false
        if #available(macOS 14, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        settings.makeKeyAndOrderFront(nil)
    }

    private func setShortcut(_ shortcut: Shortcut, for action: ShortcutAction) -> String? {
        do {
            try shortcuts.assign(shortcut, to: action)
        } catch {
            return error.message
        }
        if action == .reveal { stopRevealing() }
        preferences.shortcuts[action.rawValue] = shortcut
        shortcutErrors.removeValue(forKey: action)
        save()
        refreshShortcutLabels()
        return nil
    }

    private func refreshShortcutLabels() {
        settings?.updateShortcuts(configured: preferences.shortcut(for:), active: shortcuts.activeShortcut(for:))
    }
}
