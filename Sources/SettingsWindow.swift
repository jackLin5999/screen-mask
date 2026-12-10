import AppKit
import Carbon

final class SettingsWindow: NSWindow, NSWindowDelegate {
    private let opacitySlider = NSSlider(value: 100, minValue: 0, maxValue: 100, target: nil, action: nil)
    private let opacityText = NSTextField(labelWithString: "100%")
    private let colorWell = NSColorWell()
    private let colorLabel = NSTextField(labelWithString: "颜色")
    private let stylePicker = NSPopUpButton()
    private let shapePicker = NSPopUpButton()
    private let mosaicStatus = NSTextField(wrappingLabelWithString: "")
    private var form: NSStackView?
    private let status = NSTextField(wrappingLabelWithString: "")
    private var buttons: [ShortcutAction: NSButton] = [:]
    private var labels: [ShortcutAction: String] = [:]
    private(set) var recording: ShortcutAction?

    var onOpacity: ((CGFloat) -> Void)?
    var onStyle: ((Bool) -> Void)?
    var onShape: ((MaskShape) -> Void)?
    var onColor: ((NSColor) -> Void)?
    var onShortcut: ((ShortcutAction, Shortcut) -> String?)?

    init() {
        super.init(contentRect: CGRect(x: 0, y: 0, width: 460, height: 426),
                   styleMask: [.titled, .closable], backing: .buffered, defer: false)
        title = "Screen Mask 设置"
        isReleasedWhenClosed = false
        isExcludedFromWindowsMenu = true
        level = .modalPanel
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        delegate = self

        opacitySlider.isContinuous = true
        opacitySlider.target = self
        opacitySlider.action = #selector(opacityChanged)
        opacitySlider.setAccessibilityLabel("遮挡不透明度")
        opacityText.alignment = .right
        opacityText.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        opacityText.widthAnchor.constraint(equalToConstant: 43).isActive = true
        if #available(macOS 14, *) { colorWell.supportsAlpha = false }
        colorWell.target = self
        colorWell.action = #selector(colorChanged)
        colorWell.setAccessibilityLabel("遮挡颜色")

        stylePicker.addItems(withTitles: ["纯色", "马赛克"])
        stylePicker.target = self
        stylePicker.action = #selector(styleChanged)
        stylePicker.setAccessibilityLabel("遮挡样式")
        shapePicker.addItems(withTitles: MaskShape.allCases.map(\.title))
        shapePicker.target = self
        shapePicker.action = #selector(shapeChanged)
        shapePicker.setAccessibilityLabel("遮挡形状")

        let sliderGroup = NSStackView(views: [opacitySlider, opacityText])
        sliderGroup.spacing = 8
        let appearance = NSGridView(views: [
            [NSTextField(labelWithString: "样式"), stylePicker],
            [NSTextField(labelWithString: "形状"), shapePicker],
            [NSTextField(labelWithString: "不透明度"), sliderGroup],
            [colorLabel, colorWell]
        ])
        appearance.columnSpacing = 18
        appearance.rowSpacing = 12
        appearance.column(at: 0).xPlacement = .trailing
        appearance.column(at: 1).xPlacement = .leading
        opacitySlider.widthAnchor.constraint(equalToConstant: 208).isActive = true

        let shortcutRows = ShortcutAction.allCases.map { action in
            let label = NSTextField(labelWithString: action.title)
            let button = NSButton(title: "", target: self, action: #selector(recordShortcut(_:)))
            button.bezelStyle = .rounded
            button.tag = Int(action.rawValue)
            button.setAccessibilityLabel(action.title)
            button.widthAnchor.constraint(equalToConstant: 156).isActive = true
            buttons[action] = button
            return [label, button] as [NSView]
        }
        let shortcuts = NSGridView(views: shortcutRows)
        shortcuts.columnSpacing = 18
        shortcuts.rowSpacing = 8
        shortcuts.column(at: 0).xPlacement = .trailing
        shortcuts.column(at: 1).xPlacement = .leading

        let hint = NSTextField(wrappingLabelWithString: "点击组合键进行录制。组合键需包含 Control、Option 或 Command。")
        hint.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        hint.textColor = .secondaryLabelColor
        status.textColor = .secondaryLabelColor
        status.font = hint.font
        status.isSelectable = true
        mosaicStatus.font = hint.font
        mosaicStatus.textColor = .secondaryLabelColor
        mosaicStatus.isHidden = true
        let stack = NSStackView(views: [Self.heading("遮挡外观"), appearance, mosaicStatus,
                                        NSBox.separator(), Self.heading("全局快捷键"),
                                        shortcuts, hint, status])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        form = stack

        guard let contentView else { return }
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -22),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 18),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -14),
            hint.widthAnchor.constraint(equalTo: stack.widthAnchor),
            mosaicStatus.widthAnchor.constraint(equalTo: stack.widthAnchor),
            status.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        center()
    }

    func updateAppearance(_ preferences: Preferences) {
        opacitySlider.doubleValue = preferences.opacity * 100
        opacityText.stringValue = "\(Int(opacitySlider.doubleValue.rounded()))%"
        colorWell.color = preferences.color.native
        stylePicker.selectItem(at: preferences.usesMosaic ? 1 : 0)
        if let index = MaskShape.allCases.firstIndex(of: preferences.shape) {
            shapePicker.selectItem(at: index)
        }
        colorLabel.stringValue = preferences.usesMosaic ? "备用颜色" : "颜色"
    }

    func updateMosaicStatus(_ message: String?) {
        mosaicStatus.stringValue = message ?? ""
        mosaicStatus.isHidden = message == nil
        resizeToFit()
    }

    func updateShortcuts(configured: (ShortcutAction) -> Shortcut,
                         active: (ShortcutAction) -> Shortcut?) {
        for action in ShortcutAction.allCases {
            let label = active(action)?.label ?? "\(configured(action).label)（未生效）"
            labels[action] = label
            buttons[action]?.title = recording == action ? "请按下组合键…" : label
        }
    }

    func report(_ message: String, error: Bool = false) {
        status.stringValue = message
        status.textColor = error ? .systemRed : .secondaryLabelColor
        resizeToFit()
    }

    private func resizeToFit() {
        guard let form else { return }
        // Fit wrapped messages at the actual content width.
        let textBounds = CGRect(x: 0, y: 0, width: 416, height: CGFloat.greatestFiniteMagnitude)
        let noticeHeight = mosaicStatus.isHidden ? 0 : (mosaicStatus.cell?.cellSize(forBounds: textBounds).height ?? 0) + 10
        let statusHeight = status.cell?.cellSize(forBounds: textBounds).height ?? 0
        let height = ceil(max(426, form.fittingSize.height + 32, 398 + noticeHeight + statusHeight))
        if contentLayoutRect.height != height {
            let adjustment = height - contentLayoutRect.height
            var updated = frame
            updated.origin.y -= adjustment
            updated.size.height += adjustment
            setFrame(updated, display: true)
        }
    }

    func capture(_ shortcut: Shortcut) {
        guard let action = recording else { return }
        if let error = onShortcut?(action, shortcut) {
            report(error, error: true)
            return
        }
        endRecording()
        report("已保存组合键。")
    }

    override func sendEvent(_ event: NSEvent) {
        if recording != nil && event.type == .keyDown {
            guard !event.isARepeat else { return }
            if event.keyCode == UInt16(kVK_Escape) {
                endRecording()
                report("")
            } else if let shortcut = Shortcut(event: event) {
                capture(shortcut)
            } else {
                report("请同时按下 Control、Option 或 Command 和一个按键。", error: true)
            }
            return
        }
        if event.type == .keyDown && event.keyCode == UInt16(kVK_ANSI_W)
            && event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            close()
            return
        }
        super.sendEvent(event)
    }

    func windowDidResignKey(_ notification: Notification) {
        if recording != nil {
            endRecording()
            report("")
        }
    }

    @objc private func opacityChanged() {
        opacityText.stringValue = "\(Int(opacitySlider.doubleValue.rounded()))%"
        onOpacity?(CGFloat(opacitySlider.doubleValue / 100))
    }

    @objc private func shapeChanged() {
        let shapes = MaskShape.allCases
        let index = shapePicker.indexOfSelectedItem
        guard shapes.indices.contains(index) else { return }
        onShape?(shapes[index])
    }

    @objc private func styleChanged() {
        onStyle?(stylePicker.indexOfSelectedItem == 1)
    }

    @objc private func colorChanged() {
        onColor?(colorWell.color)
    }

    @objc private func recordShortcut(_ sender: NSButton) {
        endRecording()
        guard let action = ShortcutAction(rawValue: UInt32(sender.tag)) else { return }
        recording = action
        sender.title = "请按下组合键…"
        report("按 Esc 取消。")
    }

    private func endRecording() {
        if let action = recording { buttons[action]?.title = labels[action] ?? "" }
        recording = nil
    }

    private static func heading(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        return label
    }
}

private extension NSBox {
    static func separator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        // NSStackView does not stretch arranged subviews when aligned to the leading edge.
        box.widthAnchor.constraint(equalToConstant: 416).isActive = true
        return box
    }
}
