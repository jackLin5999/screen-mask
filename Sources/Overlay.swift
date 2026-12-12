import AppKit
import QuartzCore

class OverlayPanel: NSPanel {
    init() {
        super.init(contentRect: CGRect(x: 0, y: 0, width: 640, height: 54),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        title = "Screen Mask"
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications,
                              .fullScreenAuxiliary, .ignoresCycle]
        isMovable = false
        animationBehavior = .none
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

// AppKit applies ignoresMouseEvents to an entire window. Keep the locked mask
// click-through and give just the center handle its own nonactivating hit area.
final class LockedPreviewPanel: OverlayPanel {
    private let target = LockedPreviewTarget()

    init(overlay: OverlayView) {
        super.init()
        target.overlay = overlay
        contentView = target
        // Fully transparent window pixels don't reliably receive mouse events.
        backgroundColor = NSColor.black.withAlphaComponent(0.01)
    }

    func update(visible: Bool) {
        guard visible, let overlay = target.overlay, !overlay.editing, let window = overlay.window else {
            parent?.removeChildWindow(self)
            if isVisible { orderOut(nil) }
            return
        }
        let rect = window.convertToScreen(overlay.convert(overlay.previewHitArea, to: nil))
        if frame != rect { setFrame(rect, display: true) }
        if parent !== window { window.addChildWindow(self, ordered: .above) }
    }
}

private final class LockedPreviewTarget: NSView {
    weak var overlay: OverlayView?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func mouseDown(with event: NSEvent) { overlay?.beginMousePreview() }
    override func mouseUp(with event: NSEvent) { overlay?.endMousePreview() }
}

final class OverlayView: NSView {
    private struct Drag {
        let start: CGPoint
        let frame: CGRect
        let maskFrame: CGRect
        let display: Display
        let edges: ResizeEdges
    }

    var onCommit: ((Bool) -> Void)?
    var onDragChanged: (() -> Void)?
    var onMousePreviewChanged: (() -> Void)?
    var onStandardProportionsChange: ((Bool) -> Void)?
    var mosaicImage: CGImage? { didSet { needsDisplay = true } }
    var awaitingMosaicFrame = false { didSet { needsDisplay = true } }
    var isDragging: Bool { drag != nil }
    private(set) var isHoldingPreview = false
    var color = NSColor.black { didSet { needsDisplay = true } }
    var opacity: CGFloat = 1 { didSet { needsDisplay = true } }
    var shape = MaskShape.subtitleBar {
        didSet {
            guard oldValue != shape else { return }
            updateBackingAppearance()
            needsDisplay = true
        }
    }

    var standardProportions = false {
        didSet {
            guard oldValue != standardProportions else { return }
            updateBackingAppearance()
            needsDisplay = true
        }
    }

    var editing = true {
        didSet {
            guard oldValue != editing else { return }
            if !editing { finishDrag() }
            endMousePreview(restoreHandle: false)
            if editing {
                hideLockedPreviewHandle()
            } else {
                showLockedPreviewHandle()
            }
            updateBackingAppearance()
            needsDisplay = true
            window?.invalidateCursorRects(for: self)
        }
    }
    private var drag: Drag?
    private var previewTimer: Timer?
    private var lockedHandleTimer: Timer?

    private var maskBounds: CGRect { standardProportions ? shape.standardBounds(in: bounds) : bounds }
    private var maskIsInset: Bool {
        let size = maskBounds.size
        return abs(size.width - bounds.width) > 0.001 || abs(size.height - bounds.height) > 0.001
    }
    private var cornerRadius: CGFloat {
        shape.hasRoundedCorners && !maskIsInset ? min(14, min(bounds.width, bounds.height) / 3) : 0
    }
    private var drawsEditorBounds: Bool { !shape.hasRectangularBorder || maskIsInset }
    private var borderWidth: CGFloat { editing && !isHoldingPreview && !drawsEditorBounds ? 1 : 0 }
    private var resizeMargin: CGFloat { min(9, min(bounds.width, bounds.height) / 3) }
    private var centerHandle: CGRect {
        let width = min(18, bounds.width / 3)
        let height = min(6, resizeMargin)
        return CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2,
                      width: width, height: height)
    }
    fileprivate var previewHitArea: CGRect {
        centerHandle.insetBy(dx: -3, dy: -2)
            .intersection(bounds.insetBy(dx: resizeMargin, dy: resizeMargin))
    }

    override init(frame: NSRect = .zero) {
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
    }

    override func makeBackingLayer() -> CALayer {
        let backing = super.makeBackingLayer()
        backing.cornerCurve = .continuous
        backing.cornerRadius = cornerRadius
        backing.masksToBounds = true
        backing.borderColor = NSColor.white.cgColor
        backing.borderWidth = borderWidth
        return backing
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateBackingAppearance()
        needsDisplay = true
    }

    private func updateBackingAppearance() {
        guard let layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.cornerRadius = cornerRadius
        layer.borderWidth = borderWidth
        CATransaction.commit()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(dirtyRect)
        guard !isHoldingPreview else { return }
        context.saveGState()
        if let path = shape.clippingPath(in: maskBounds, inset: maskIsInset) {
            context.addPath(path)
            context.clip()
        } else if maskIsInset {
            context.clip(to: maskBounds)
        }
        if let mosaicImage {
            context.setBlendMode(.copy)
            context.setAlpha(opacity)
            context.interpolationQuality = .none
            context.draw(mosaicImage, in: bounds)
        } else if !awaitingMosaicFrame {
            color.withAlphaComponent(opacity).setFill()
            bounds.fill(using: .copy)
        }
        context.restoreGState()
        if editing || lockedHandleTimer != nil { drawHandle(centerHandle) }
        guard editing else { return }

        if drawsEditorBounds {
            let outline = NSBezierPath(rect: bounds.insetBy(dx: 0.75, dy: 0.75))
            outline.lineWidth = 1.5
            NSColor.black.withAlphaComponent(0.7).setStroke()
            outline.stroke()
            NSColor.white.setStroke()
            outline.lineWidth = 1
            outline.setLineDash([4, 3], count: 2, phase: 0)
            outline.stroke()
        }

        let halfHandle = min(3, resizeMargin / 2)
        let cornerInset = min(8, resizeMargin)
        let edgeInset = min(4, resizeMargin - halfHandle)
        func handle(at x: CGFloat, _ y: CGFloat) {
            drawHandle(CGRect(x: x - halfHandle, y: y - halfHandle,
                              width: 2 * halfHandle, height: 2 * halfHandle))
        }
        for x in [bounds.minX + cornerInset, bounds.maxX - cornerInset] {
            for y in [bounds.minY + cornerInset, bounds.maxY - cornerInset] {
                handle(at: x, y)
            }
        }
        for x in [bounds.minX + edgeInset, bounds.maxX - edgeInset] {
            handle(at: x, bounds.midY)
        }
        for y in [bounds.minY + edgeInset, bounds.maxY - edgeInset] {
            handle(at: bounds.midX, y)
        }
    }

    private func drawHandle(_ rect: CGRect) {
        let radius = min(2, rect.height / 2)
        let handle = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        handle.lineWidth = min(1, rect.height / 4)
        NSColor.white.setFill()
        handle.fill()
        NSColor.black.withAlphaComponent(0.9).setStroke()
        handle.stroke()
    }

    private func hitEdges(at point: CGPoint) -> ResizeEdges {
        let margin = resizeMargin
        var edges: ResizeEdges = []
        if point.x <= margin { edges.insert(.left) }
        if point.x >= bounds.maxX - margin { edges.insert(.right) }
        if point.y <= margin { edges.insert(.bottom) }
        if point.y >= bounds.maxY - margin { edges.insert(.top) }
        return edges
    }

    override func resetCursorRects() {
        guard editing else { return }
        let margin = resizeMargin
        addCursorRect(bounds, cursor: .openHand)
        for x in [bounds.minX, bounds.maxX - margin] {
            addCursorRect(CGRect(x: x, y: margin, width: margin, height: bounds.height - 2 * margin),
                          cursor: .resizeLeftRight)
        }
        for y in [bounds.minY, bounds.maxY - margin] {
            addCursorRect(CGRect(x: margin, y: y, width: bounds.width - 2 * margin, height: margin),
                          cursor: .resizeUpDown)
        }
        for x in [bounds.minX, bounds.maxX - margin] {
            for y in [bounds.minY, bounds.maxY - margin] {
                let diagonal = (x == bounds.minX) == (y == bounds.minY)
                let cursor: NSCursor
                if #available(macOS 15, *) {
                    cursor = .frameResize(position: diagonal ? .bottomLeft : .topLeft, directions: .all)
                } else {
                    cursor = .crosshair
                }
                addCursorRect(CGRect(x: x, y: y, width: margin, height: margin), cursor: cursor)
            }
        }
        if !previewHitArea.isEmpty { addCursorRect(previewHitArea, cursor: .pointingHand) }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { editing }

    override func mouseDown(with event: NSEvent) {
        guard editing, !isHoldingPreview else { return }
        let point = convert(event.locationInWindow, from: nil)
        if previewHitArea.contains(point) {
            beginMousePreview()
            return
        }
        if event.clickCount == 2 {
            restoreStandardShape()
            return
        }
        guard let window, let display = Display.best(for: window.frame, in: Display.connected) else { return }
        let frame = window.frame
        let visibleFrame = maskIsInset ? window.convertToScreen(convert(maskBounds, to: nil)) : frame
        drag = Drag(start: window.convertPoint(toScreen: event.locationInWindow),
                    frame: frame, maskFrame: visibleFrame, display: display, edges: hitEdges(at: point))
        onDragChanged?()
        if drag?.edges.isEmpty == true {
            NSCursor.closedHand.set()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard editing, let drag, let window else { return }
        let pointer = window.convertPoint(toScreen: event.locationInWindow)
        let delta = CGPoint(x: pointer.x - drag.start.x, y: pointer.y - drag.start.y)
        let frame: CGRect
        if drag.edges.isEmpty {
            let display = Display.containing(pointer, in: Display.connected) ?? drag.display
            frame = Placement.moved(drag.frame, by: delta, in: display.frame)
        } else {
            let base = drag.maskFrame
            // Corners keep an undistorted circle or square proportional. Side handles resize just one axis.
            if drag.edges.isCorner && shape.keepsSquareBounds && base.width == base.height {
                frame = drag.edges.resizingSquare(base, by: delta, in: drag.display.frame)
            } else {
                frame = drag.edges.resizing(base, by: delta, in: drag.display.frame)
            }
            // A perpendicular motion alone must not collapse an inset mask's outer frame.
            if frame == base && window.frame == drag.frame { return }
        }
        guard frame != window.frame else { return }
        if drag.edges.isEmpty && frame.size == window.frame.size {
            window.setFrameOrigin(frame.origin)
        } else {
            if !drag.edges.isEmpty { setStandardProportions(false) }
            window.setFrame(frame, display: true)
        }
        onDragChanged?()
    }

    private func restoreStandardShape() {
        guard let window else { return }
        finishDrag()
        let oldFrame = window.frame
        let fitted = shape.standardBounds(in: oldFrame)
        guard fitted.width > 0, fitted.height > 0 else { return }
        let ratio = shape.standardAspectRatio
        let widthError = abs(oldFrame.width - oldFrame.height * ratio)
        let heightError = abs(oldFrame.height - oldFrame.width / ratio)
        // AppKit rounds window coordinates. Allow that rounding so repeated clicks won't shrink the frame.
        if min(widthError, heightError) > 0.5001 {
            let width = min(oldFrame.width, max(1, fitted.width.rounded()))
            let height = min(oldFrame.height, max(1, fitted.height.rounded()))
            window.setFrame(CGRect(x: oldFrame.midX - width / 2, y: oldFrame.midY - height / 2,
                                   width: width, height: height), display: true)
        }
        setStandardProportions(true)
        if window.frame != oldFrame { onCommit?(true) }
    }

    private func setStandardProportions(_ enabled: Bool) {
        guard standardProportions != enabled else { return }
        standardProportions = enabled
        onStandardProportionsChange?(enabled)
    }

    fileprivate func beginMousePreview() {
        guard !isHoldingPreview else { return }
        finishDrag()
        // A release normally arrives as mouseUp. The timer covers interrupted event tracking.
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            if NSEvent.pressedMouseButtons & 1 == 0 {
                MainActor.assumeIsolated { self?.endMousePreview() }
            }
        }
        previewTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        setMousePreview(true)
    }

    func endMousePreview(restoreHandle: Bool = true) {
        guard isHoldingPreview else { return }
        previewTimer?.invalidate()
        previewTimer = nil
        if restoreHandle && !editing { showLockedPreviewHandle() }
        setMousePreview(false)
    }

    func hideLockedPreviewHandle() {
        guard let timer = lockedHandleTimer else { return }
        timer.invalidate()
        lockedHandleTimer = nil
        needsDisplay = true
    }

    private func showLockedPreviewHandle() {
        lockedHandleTimer?.invalidate()
        let timer = Timer(timeInterval: 3, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.hideLockedPreviewHandle() }
        }
        lockedHandleTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        needsDisplay = true
    }

    private func setMousePreview(_ active: Bool) {
        isHoldingPreview = active
        updateBackingAppearance()
        needsDisplay = true
        onMousePreviewChanged?()
    }

    override func mouseUp(with event: NSEvent) {
        endMousePreview()
        finishDrag()
    }

    func finishDrag() {
        guard let drag else { return }
        self.drag = nil
        window?.invalidateCursorRects(for: self)
        onCommit?(window?.frame != drag.frame)
    }

    func cancelDrag() {
        drag = nil
    }
}
