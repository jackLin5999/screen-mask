import AppKit
import Carbon
import CoreVideo

@main
enum Checks {
    @MainActor
    static func main() async {
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApplication.shared.finishLaunching()
        checkPlacement()
        checkPreferences()
        checkWindows()
        checkShapeRendering()
        checkStandardShape()
        checkSideHandles()
        await checkMousePreview()
        checkMosaic()
        checkMosaicDrag()
        checkMosaicResume()
        do {
            try checkShortcuts()
        } catch {
            fputs("Carbon hotkey check failed: \(error)\n", stderr)
            exit(1)
        }
        await checkMosaicPauseDelay()
        print("Passed: placement, per-shape preferences and relaunch, AppKit windows, shape rendering, one-axis resizing and double-click reset, mouse preview, mosaic geometry, pixels, drag and resume transitions, three-second capture grace, Carbon hotkey registration and conflicts")
    }

    private static func checkPlacement() {
        let primary = Display(id: "a", frame: CGRect(x: 0, y: 0, width: 1920, height: 1080))
        let external = Display(id: "b", frame: CGRect(x: -2560, y: -100, width: 2560, height: 1440))
        let rect = CGRect(x: -1010, y: 72, width: 680, height: 54)
        let original = Display.best(for: rect, in: [primary, external])
        precondition(original?.id == external.id)
        let placement = Placement(frame: rect, display: external)
        precondition(placement.frame(on: external) == rect)
        precondition(primary.frame.contains(placement.frame(on: primary)))

        let smaller = Display(id: external.id, frame: CGRect(x: 1920, y: 120, width: 640, height: 480))
        let result = placement.frame(on: smaller)
        precondition(smaller.frame.contains(result) && result.width == 640)
        precondition(placement.frame(on: external) == rect)

        let frame = CGRect(x: 100, y: 100, width: 100, height: 50)
        let edges: ResizeEdges = [.top, .left]
        let resized = edges.resizing(frame, by: CGPoint(x: 500, y: 2000), in: primary.frame)
        precondition(resized.maxX == frame.maxX && resized.minY == frame.minY)
        precondition(resized.width == Placement.minimum.width && resized.maxY == primary.frame.maxY)
        let opposite: ResizeEdges = [.bottom, .right]
        let contracted = opposite.resizing(frame, by: CGPoint(x: -500, y: 2000), in: primary.frame)
        precondition(contracted.origin.x == frame.origin.x && contracted.maxY == frame.maxY)
        precondition(contracted.size == Placement.minimum)

        let square = Placement.fitted(CGRect(x: 100, y: 100, width: 200, height: 50),
                                      in: primary.frame, square: true)
        precondition(square == CGRect(x: 150, y: 75, width: 100, height: 100))
        let grown = ResizeEdges.right.resizingSquare(square, by: CGPoint(x: 50, y: 0), in: primary.frame)
        precondition(grown == CGRect(x: 150, y: 50, width: 150, height: 150))
        let shrunk = ResizeEdges([.left, .top]).resizingSquare(square,
                             by: CGPoint(x: 300, y: -300), in: primary.frame)
        precondition(shrunk.size == CGSize(width: 48, height: 48))
        precondition(shrunk.maxX == square.maxX && shrunk.minY == square.minY)
        let stretched = ResizeEdges([.top, .right]).resizingSquare(square,
                             by: CGPoint(x: 5000, y: 5000), in: primary.frame)
        precondition(stretched.width == stretched.height && primary.frame.contains(stretched))
        let narrow = Display(id: "narrow", frame: CGRect(x: -70, y: 0, width: 70, height: 500))
        let restored = Placement(frame: square, display: primary).frame(on: narrow)
        precondition(narrow.frame.contains(restored) && restored.size == CGSize(width: 70, height: 70))

        let adjusted = ResizeEdges.right.resizing(frame, by: CGPoint(x: 137, y: 0), in: primary.frame)
        let moved = Placement.moved(adjusted, by: CGPoint(x: 400, y: 200), in: primary.frame)
        precondition(moved == adjusted.offsetBy(dx: 400, dy: 200))
        let movedToExternal = Placement.moved(adjusted, by: CGPoint(x: -500, y: 75), in: external.frame)
        precondition(movedToExternal.size == adjusted.size && external.frame.contains(movedToExternal))
        let saved = Placement(frame: movedToExternal, display: external)
        precondition(saved.frame(on: external).size == adjusted.size)
        let smallMove = Placement.moved(adjusted, by: .zero, in: narrow.frame)
        precondition(narrow.frame.contains(smallMove))
        precondition(abs(smallMove.width / smallMove.height - adjusted.width / adjusted.height) < 0.0001)
        precondition(!MaskShape.star.keepsSquareBounds && !MaskShape.ellipse.keepsSquareBounds)
        precondition(MaskShape.circle.keepsSquareBounds && MaskShape.square.keepsSquareBounds)
    }

    private static func checkPreferences() {
        let suite = "local.subtitlemask.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let initial = Preferences(restoring: defaults)
        precondition(!initial.usesMosaic)
        precondition(initial.opacity == 1 && initial.color.native == .black.usingColorSpace(.sRGB))
        var preferences = initial
        let display = Display(id: "b", frame: CGRect(x: -1200, y: 0, width: 1200, height: 900))
        let rect = CGRect(x: -900, y: 20, width: 500, height: 40)
        preferences.placement = Placement(frame: rect, display: display)
        preferences.opacity = 0
        preferences.color = MaskColor(NSColor(srgbRed: 0.25, green: 0.5, blue: 0.75, alpha: 1))!
        preferences.visible = false
        preferences.editing = false
        preferences.shortcuts[ShortcutAction.toggle.rawValue] = ShortcutAction.reveal.defaultShortcut
        preferences.save(to: defaults)

        let restored = Preferences(restoring: defaults)
        precondition(restored.placement?.frame(on: display) == rect)
        precondition(restored.opacity == 0 && restored.color.blue == 0.75)
        precondition(!restored.visible && !restored.editing)
        precondition(restored.shortcut(for: .toggle).matches(ShortcutAction.reveal.defaultShortcut))
        precondition(!restored.usesMosaic && restored.shape == .subtitleBar)
        // Simulate loading the single-shape format written by the previous release.
        let encoded = defaults.data(forKey: Preferences.key)!
        var oldSettings = try! JSONSerialization.jsonObject(with: encoded) as! [String: Any]
        oldSettings.removeValue(forKey: "shapeMemories")
        defaults.set(try! JSONSerialization.data(withJSONObject: oldSettings), forKey: Preferences.key)
        var migrated = Preferences(restoring: defaults)
        precondition(migrated.shape == .subtitleBar && migrated.placement?.frame(on: display) == rect)
        precondition(!migrated.selectShape(.star) && migrated.placement == nil)

        let starFrame = CGRect(x: -450, y: 230, width: 220, height: 140)
        migrated.placement = Placement(frame: starFrame, display: display)
        migrated.opacity = 0.6
        migrated.color = MaskColor(NSColor(srgbRed: 0.9, green: 0.2, blue: 0.1, alpha: 1))!
        migrated.mosaic = true
        migrated.standardShape = false

        precondition(!migrated.selectShape(.circle) && migrated.placement == nil)
        let circleFrame = CGRect(x: 250, y: 100, width: 90, height: 120)
        let otherDisplay = Display(id: "main", frame: CGRect(x: 0, y: 0, width: 1600, height: 1000))
        migrated.placement = Placement(frame: circleFrame, display: otherDisplay)
        migrated.opacity = 0.8
        migrated.color = MaskColor()
        migrated.mosaic = false
        migrated.save(to: defaults)

        func matchesFrame(_ actual: CGRect?, _ expected: CGRect) -> Bool {
            guard let actual else { return false }
            return abs(actual.minX - expected.minX) < 0.001 && abs(actual.minY - expected.minY) < 0.001
                && actual.size == expected.size
        }
        var reopened = Preferences(restoring: defaults)
        precondition(reopened.shape == .circle && matchesFrame(reopened.placement?.frame(on: otherDisplay), circleFrame))
        precondition(reopened.opacity == 0.8 && !reopened.usesMosaic)
        precondition(!reopened.visible && !reopened.editing)
        precondition(reopened.shortcut(for: .toggle).matches(ShortcutAction.reveal.defaultShortcut))

        precondition(reopened.selectShape(.star) && matchesFrame(reopened.placement?.frame(on: display), starFrame))
        precondition(reopened.usesMosaic && !reopened.usesStandardShape && reopened.opacity == 0.6)
        precondition(abs(reopened.color.red - 0.9) < 0.001)
        precondition(reopened.selectShape(.subtitleBar) && reopened.placement?.frame(on: display) == rect)
        precondition(reopened.opacity == 0 && reopened.color.blue == 0.75 && !reopened.usesMosaic)
        precondition(reopened.selectShape(.circle) && matchesFrame(reopened.placement?.frame(on: otherDisplay), circleFrame))
        precondition(MaskShape(rawValue: "rectangle") == .subtitleBar)
        defaults.set(Data("invalid".utf8), forKey: Preferences.key)
        precondition(Preferences(restoring: defaults).opacity == 1)
    }

    private static func checkWindows() {
        let panel = OverlayPanel()
        precondition(panel.styleMask.contains(.nonactivatingPanel))
        precondition(!panel.isOpaque && !panel.hasShadow && !panel.canBecomeKey)
        precondition(panel.collectionBehavior.contains([.canJoinAllApplications, .canJoinAllSpaces]))
        let overlay = OverlayView(frame: CGRect(x: 0, y: 0, width: 640, height: 54))
        panel.contentView = overlay
        guard let layer = overlay.layer else { preconditionFailure("Overlay should use a backing layer") }
        precondition(layer.cornerCurve == .continuous && layer.masksToBounds)
        precondition(layer.cornerRadius == 14 && layer.borderWidth == 1)
        overlay.editing = false
        precondition(layer.borderWidth == 0 && layer.cornerRadius == 14)
        overlay.setFrameSize(Placement.minimum)
        precondition(layer.cornerRadius > 0 && layer.cornerRadius <= Placement.minimum.height / 2)

        let settings = SettingsWindow()
        settings.updateAppearance(Preferences())
        settings.updateShortcuts(configured: { $0.defaultShortcut }, active: { $0.defaultShortcut })
        settings.report("macOS 无法注册此组合键。可能已被系统或其他应用占用。", error: true)
        settings.contentView?.layoutSubtreeIfNeeded()
        precondition(settings.frame.width >= 460 && settings.contentLayoutRect.height >= 350)
    }

    private static func checkShapeRendering() {
        let bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
        let view = OverlayView(frame: bounds)
        view.editing = false
        let pixelFormat = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let sample = CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8,
                               bytesPerRow: 8, space: colorSpace, bitmapInfo: pixelFormat)!
        sample.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        sample.fill(CGRect(x: 0, y: 0, width: 2, height: 2))

        for mosaic in [false, true] {
            view.mosaicImage = mosaic ? sample.makeImage() : nil
            for shape in MaskShape.allCases {
                view.shape = shape
                let output = CGContext(data: nil, width: 100, height: 100, bitsPerComponent: 8,
                                       bytesPerRow: 400, space: colorSpace, bitmapInfo: pixelFormat)!
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(cgContext: output, flipped: false)
                view.draw(bounds)
                NSGraphicsContext.restoreGraphicsState()
                let pixels = output.data!.assumingMemoryBound(to: UInt8.self)
                let center = 50 * output.bytesPerRow + 50 * 4
                let cornerAlpha = [2, 97].flatMap { y in
                    [2, 97].map { x in pixels[y * output.bytesPerRow + x * 4 + 3] }
                }
                precondition((0...3).allSatisfy { pixels[center + $0] == 255 }, "Missing locked handle for \(shape)")
                let fill = center + 12 * 4
                precondition(pixels[fill + 3] == 255 && pixels[fill] == (mosaic ? 255 : 0))
                precondition(pixels[fill + 1] == 0, "Handle must not cover the surrounding mask")
                // The rounded rectangle is clipped by its CALayer, rather than in draw(_:).
                if shape.hasRectangularBorder {
                    precondition(cornerAlpha.allSatisfy { $0 == 255 })
                } else {
                    precondition(cornerAlpha.contains(0), "No transparent corners for \(shape)")
                }
            }
        }
    }

    private static func checkStandardShape() {
        let panel = OverlayPanel()
        let view = OverlayView()
        panel.contentView = view
        panel.setFrame(CGRect(x: 140, y: 100, width: 320, height: 150), display: false)
        view.shape = .heart
        let originalFrame = panel.frame
        var restored: Bool?
        var commits = 0
        view.onStandardProportionsChange = { restored = $0 }
        view.onCommit = { if $0 { commits += 1 } }
        func doubleClick() -> NSEvent {
            NSEvent.mouseEvent(with: .leftMouseDown,
                location: CGPoint(x: view.bounds.width / 4, y: view.bounds.midY), modifierFlags: [],
                timestamp: 0, windowNumber: panel.windowNumber, context: nil,
                eventNumber: 1, clickCount: 2, pressure: 1)!
        }
        view.mouseDown(with: doubleClick())
        precondition(restored == true && view.standardProportions)
        let standardFrame = panel.frame
        precondition(!view.isDragging && commits == 1)
        precondition(standardFrame.size == CGSize(width: 165, height: 150))
        precondition(abs(standardFrame.midX - originalFrame.midX) <= 0.5)
        precondition(abs(standardFrame.midY - originalFrame.midY) <= 0.5)
        view.mouseDown(with: doubleClick())
        precondition(panel.frame == standardFrame && commits == 1)

        view.editing = false
        view.standardProportions = false
        panel.setFrame(originalFrame, display: false)
        view.mouseDown(with: doubleClick())
        precondition(!view.standardProportions && panel.frame == originalFrame && commits == 1)

        view.editing = true
        view.shape = .subtitleBar
        let small = CGRect(x: 200, y: 180, width: 60, height: 40)
        panel.setFrame(small, display: false)
        view.mouseDown(with: doubleClick())
        let thinBar = panel.frame
        precondition(small.contains(thinBar) && thinBar.width == small.width)
        precondition(thinBar.height < Placement.minimum.height && commits == 2)
        view.mouseDown(with: doubleClick())
        precondition(panel.frame == thinBar && commits == 2)
        let area = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let adjusted = ResizeEdges.top.resizing(thinBar, by: CGPoint(x: 0, y: 2), in: area)
        precondition(abs(adjusted.height - thinBar.height - 2) < 0.001)
        let saved = Placement(frame: thinBar, display: Display(id: "t", frame: area))
        precondition(saved.height == thinBar.height)

        let canvas = CGRect(x: 0, y: 0, width: 320, height: 150)
        for shape in [MaskShape.subtitleBar, .roundedRectangle, .star, .heart, .ellipse] {
            let standard = shape.standardBounds(in: canvas)
            precondition(canvas.contains(standard))
            precondition(standard.midX == canvas.midX && standard.midY == canvas.midY)
            precondition(abs(standard.width / standard.height - shape.standardAspectRatio) < 0.0001)
        }
        for shape in [MaskShape.star, .heart] {
            let standard = shape.standardBounds(in: canvas)
            let path = shape.clippingPath(in: standard)!
            let extent = path.boundingBoxOfPath
            precondition(abs(extent.width - standard.width) < 0.001)
            precondition(abs(extent.height - standard.height) < 0.001)
            precondition(path.contains(CGPoint(x: standard.midX, y: standard.midY)))
            let gap = CGPoint(x: standard.minX + standard.width * 0.15,
                              y: standard.minY + standard.height * 0.12)
            precondition(!path.contains(gap))
        }
        let display = Display(id: "test", frame: CGRect(x: 0, y: 0, width: 1920, height: 1080))
        let bar = Placement.subtitleFrame(on: display, centeredAt: CGPoint(x: 400, y: 400))
        precondition(bar.size == MaskShape.subtitleSize && bar.midX == 400 && bar.midY == 400)
    }

    private static func checkSideHandles() {
        guard let display = Display.connected.first else {
            preconditionFailure("Expected a display for AppKit drag checks")
        }
        let panel = OverlayPanel()
        let view = OverlayView()
        panel.contentView = view
        let startFrame = CGRect(x: display.frame.midX - 70, y: display.frame.midY - 70,
                                width: 140, height: 140)
        func event(_ type: NSEvent.EventType, at point: CGPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: 0, windowNumber: panel.windowNumber, context: nil, eventNumber: 1,
                clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!
        }

        let sides: [(ResizeEdges, CGPoint, CGPoint, CGPoint)] = [
            (.left, CGPoint(x: 4, y: 70), CGPoint(x: 4, y: 88), CGPoint(x: -20, y: 88)),
            (.right, CGPoint(x: 136, y: 70), CGPoint(x: 136, y: 52), CGPoint(x: 160, y: 52)),
            (.bottom, CGPoint(x: 70, y: 4), CGPoint(x: 88, y: 4), CGPoint(x: 88, y: -20)),
            (.top, CGPoint(x: 70, y: 136), CGPoint(x: 52, y: 136), CGPoint(x: 52, y: 160))
        ]
        for shape in [MaskShape.circle, .square, .heart, .star] {
            view.shape = shape
            for (edge, handle, perpendicular, target) in sides {
                view.standardProportions = shape.keepsSquareBounds
                panel.setFrame(startFrame, display: false)
                view.mouseDown(with: event(.leftMouseDown, at: handle))
                view.mouseDragged(with: event(.leftMouseDragged, at: perpendicular))
                precondition(panel.frame == startFrame)
                view.mouseDragged(with: event(.leftMouseDragged, at: target))
                let delta = CGPoint(x: target.x - handle.x, y: target.y - handle.y)
                let expected = edge.resizing(startFrame, by: delta, in: display.frame)
                precondition(panel.frame == expected, "Unexpected \(shape) resize for edge \(edge)")
                let mouseUp = panel.convertPoint(fromScreen: CGPoint(x: startFrame.minX + target.x,
                                                                      y: startFrame.minY + target.y))
                view.mouseUp(with: event(.leftMouseUp, at: mouseUp))
                precondition(!view.standardProportions)
                let saved = Placement(frame: panel.frame, display: display)
                precondition(saved.frame(on: display).size == expected.size)
            }
        }

        view.shape = .circle
        view.standardProportions = true
        let outer = CGRect(x: startFrame.minX, y: startFrame.minY, width: 240, height: 100)
        panel.setFrame(outer, display: false)
        view.mouseDown(with: event(.leftMouseDown, at: CGPoint(x: 236, y: 50)))
        view.mouseDragged(with: event(.leftMouseDragged, at: CGPoint(x: 236, y: 70)))
        precondition(panel.frame == outer && view.standardProportions)
        view.mouseDragged(with: event(.leftMouseDragged, at: CGPoint(x: 266, y: 70)))
        precondition(panel.frame == CGRect(x: outer.midX - 50, y: outer.minY, width: 130, height: 100))
        view.finishDrag()

        panel.setFrame(startFrame, display: false)
        view.mouseDown(with: event(.leftMouseDown, at: CGPoint(x: 136, y: 136)))
        view.mouseDragged(with: event(.leftMouseDragged, at: CGPoint(x: 160, y: 160)))
        precondition(panel.frame == CGRect(origin: startFrame.origin, size: CGSize(width: 164, height: 164)))
        view.finishDrag()
    }

    @MainActor
    private static func checkMousePreview() async {
        let panel = OverlayPanel()
        let view = OverlayView(frame: CGRect(x: 0, y: 0, width: 320, height: 90))
        panel.contentView = view
        panel.setFrame(CGRect(x: 140, y: 100, width: 320, height: 90), display: false)
        let originalFrame = panel.frame
        var states: [Bool] = []
        view.onMousePreviewChanged = { [unowned view] in states.append(view.isHoldingPreview) }

        func event(_ type: NSEvent.EventType, at point: CGPoint, in window: NSWindow? = nil) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: 0, windowNumber: (window ?? panel).windowNumber, context: nil, eventNumber: 1,
                clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!
        }
        let pixelFormat = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let surface = CGContext(data: nil, width: 320, height: 90, bitsPerComponent: 8, bytesPerRow: 1280,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: pixelFormat)!
        let sample = CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 8,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: pixelFormat)!
        sample.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        sample.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        func samplePixel(x: Int, component: Int = 3) -> UInt8 {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: surface, flipped: false)
            view.draw(view.bounds)
            NSGraphicsContext.restoreGraphicsState()
            return surface.data!.assumingMemoryBound(to: UInt8.self)[45 * surface.bytesPerRow + x * 4 + component]
        }

        view.awaitingMosaicFrame = true
        precondition(samplePixel(x: 80) == 0, "Waiting for a mosaic frame must not paint the solid fallback")
        view.mosaicImage = sample.makeImage()
        precondition(samplePixel(x: 80) == 255, "A retained mosaic should cover the area while capture resumes")
        view.awaitingMosaicFrame = false

        let center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        let outside = CGPoint(x: -30, y: -30)
        for mosaic in [false, true] {
            view.mosaicImage = mosaic ? sample.makeImage() : nil
            precondition(samplePixel(x: 80) == 255 && view.layer?.borderWidth == 1)
            view.mouseDown(with: event(.leftMouseDown, at: center))
            precondition(view.isHoldingPreview && !view.isDragging)
            precondition(samplePixel(x: 80) == 0 && samplePixel(x: 160) == 0 && view.layer?.borderWidth == 0)
            view.mouseDragged(with: event(.leftMouseDragged, at: outside))
            precondition(view.isHoldingPreview && panel.frame == originalFrame)
            view.mouseUp(with: event(.leftMouseUp, at: outside))
            precondition(!view.isHoldingPreview && samplePixel(x: 80) == 255 && view.layer?.borderWidth == 1)
        }
        view.mouseDown(with: event(.leftMouseDown, at: center))
        view.editing = false
        precondition(!view.isHoldingPreview && panel.frame == originalFrame)
        view.mouseDown(with: event(.leftMouseDown, at: center))
        precondition(!view.isHoldingPreview && states == [true, false, true, false, true, false])

        let handle = LockedPreviewPanel(overlay: view)
        panel.ignoresMouseEvents = true
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        handle.update(visible: true)
        guard let target = handle.contentView else { preconditionFailure("Missing preview target") }
        precondition(handle.isVisible && handle.parent === panel && !handle.ignoresMouseEvents && !handle.canBecomeKey)
        precondition(handle.frame.midX == panel.frame.midX && handle.frame.midY == panel.frame.midY)
        precondition(handle.frame.size == CGSize(width: 24, height: 10))
        let down = event(.leftMouseDown, at: CGPoint(x: target.bounds.midX, y: target.bounds.midY), in: handle)
        precondition(target.acceptsFirstMouse(for: down))
        view.mosaicImage = nil
        precondition(samplePixel(x: 160, component: 0) == 255)
        try! await Task.sleep(nanoseconds: 3_250_000_000)
        precondition(samplePixel(x: 160, component: 0) == 0 && handle.isVisible)
        states.removeAll()
        for mosaic in [false, true] {
            view.mosaicImage = mosaic ? sample.makeImage() : nil
            handle.sendEvent(down)
            precondition(view.isHoldingPreview && !view.isDragging)
            precondition(samplePixel(x: 160) == 0 && samplePixel(x: 80) == 0)
            handle.sendEvent(event(.leftMouseDragged, at: outside, in: handle))
            precondition(view.isHoldingPreview && panel.frame == originalFrame)
            handle.sendEvent(event(.leftMouseUp, at: outside, in: handle))
            precondition(!view.isHoldingPreview && samplePixel(x: 80) == 255 && samplePixel(x: 160) == 255)
            precondition(samplePixel(x: 160, component: 1) == 255)
            precondition(panel.frame == originalFrame && view.layer?.borderWidth == 0)
        }
        precondition(states == [true, false, true, false])
        try! await Task.sleep(nanoseconds: 3_250_000_000)
        precondition(samplePixel(x: 160, component: 1) == 0 && handle.isVisible)
        handle.sendEvent(down)
        handle.sendEvent(event(.leftMouseUp, at: outside, in: handle))
        precondition(samplePixel(x: 160, component: 1) == 255)
        view.hideLockedPreviewHandle()
        precondition(samplePixel(x: 160, component: 1) == 0 && handle.isVisible)
        panel.setFrame(CGRect(x: 55, y: 60, width: 400, height: 80), display: false)
        handle.update(visible: true)
        precondition(handle.frame.midX == panel.frame.midX && handle.frame.midY == panel.frame.midY)
        handle.update(visible: false)
        precondition(handle.parent == nil && !handle.isVisible)
        handle.update(visible: true)
        target.mouseDown(with: down)
        view.editing = true
        handle.update(visible: true)
        precondition(!view.isHoldingPreview && handle.parent == nil && !handle.isVisible)
    }

    private static func checkMosaic() {
        let display = CGRect(x: -1280, y: -240, width: 1280, height: 900)
        let overlay = CGRect(x: -1100, y: -160, width: 360, height: 54)
        let region = MosaicRegion(displayID: 1, displayFrame: display, overlayWindowID: 2, overlayFrame: overlay)!
        precondition(region.source == CGRect(x: 180, y: 766, width: 360, height: 54))
        precondition(region.columns == 20 && region.rows == 3)
        precondition(region.configuration().sourceRect == region.source)
        precondition(!region.configuration().capturesAudio)
        precondition(MosaicRegion(displayID: 1, displayFrame: display, overlayWindowID: 2,
                                  overlayFrame: CGRect(x: 5, y: 5, width: 80, height: 40)) == nil)

        var buffer: CVPixelBuffer?
        precondition(CVPixelBufferCreate(nil, 40, 20, kCVPixelFormatType_32BGRA, nil, &buffer) == kCVReturnSuccess)
        guard let buffer else { preconditionFailure("Expected pixel buffer") }
        precondition(CVPixelBufferLockBaseAddress(buffer, []) == kCVReturnSuccess)
        let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        for y in 0..<20 {
            for x in 0..<40 {
                let index = y * stride + x * 4
                base[index] = x < 20 ? 0 : 255
                base[index + 1] = 0
                base[index + 2] = x < 20 ? 255 : 0
                base[index + 3] = 255
            }
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        guard let image = MosaicRaster.image(from: buffer, columns: 2, rows: 1),
              let bytes = image.dataProvider?.data as Data? else {
            preconditionFailure("Expected rasterized mosaic")
        }
        precondition(image.width == 2 && image.height == 1 && !image.shouldInterpolate)
        precondition(bytes[2] > bytes[0] && bytes[4] > bytes[6])
    }

    @MainActor
    private static func checkMosaicDrag() {
        let screen = CGRect(x: 0, y: 0, width: 1200, height: 800)
        let frame = CGRect(x: 100, y: 100, width: 400, height: 60)
        let initial = MosaicRegion(displayID: 1, displayFrame: screen, overlayWindowID: 3, overlayFrame: frame)!
        let moved = MosaicRegion(displayID: 1, displayFrame: screen, overlayWindowID: 3,
                                 overlayFrame: frame.offsetBy(dx: 30, dy: 80))!
        let resized = MosaicRegion(displayID: 1, displayFrame: screen, overlayWindowID: 3,
                                   overlayFrame: frame.insetBy(dx: -15, dy: -12))!
        let otherDisplay = MosaicRegion(displayID: 2, displayFrame: screen, overlayWindowID: 3, overlayFrame: frame)!
        precondition(initial.usesSameCaptureSource(as: moved))
        precondition(initial.usesSameCaptureSource(as: resized))
        precondition(!initial.usesSameCaptureSource(as: otherDisplay))

        let capture = MosaicCapture()
        var clears = 0
        capture.onImage = { image in if image == nil { clears += 1 } }
        capture.show(initial)
        capture.show(initial, dragging: true)
        capture.show(moved, dragging: true)
        capture.show(resized, dragging: true)
        capture.show(otherDisplay, dragging: true)
        capture.show(otherDisplay)
        precondition(clears == 0, "Moving or resizing should preserve the last mosaic until a new frame arrives")
        capture.show(nil)
        precondition(clears == 1, "Hiding must clear the retained image immediately")
    }

    @MainActor
    private static func checkMosaicResume() {
        let display = CGRect(x: 0, y: 0, width: 1200, height: 800)
        let rect = CGRect(x: 100, y: 100, width: 440, height: 60)
        let region = MosaicRegion(displayID: 1, displayFrame: display, overlayWindowID: 2, overlayFrame: rect)!
        let moved = MosaicRegion(displayID: 1, displayFrame: display, overlayWindowID: 2,
                                 overlayFrame: rect.offsetBy(dx: 20, dy: 10))!
        let capture = MosaicCapture()
        var cleared = 0
        var waits: [Bool] = []
        capture.onImage = { image in if image == nil { cleared += 1 } }
        capture.onAwaitingFirstFrame = { waits.append($0) }
        capture.show(region)
        capture.pause()
        capture.pause()
        capture.show(region)
        precondition(cleared == 0 && waits == [true, false, true])
        capture.pause()
        capture.show(moved)
        precondition(cleared == 1 && waits.suffix(2) == [false, true])
        capture.pause()
        capture.show(nil)
        precondition(cleared == 2 && waits.last == false)
    }

    @MainActor
    private static func checkMosaicPauseDelay() async {
        let display = CGRect(x: 0, y: 0, width: 1200, height: 800)
        let region = MosaicRegion(displayID: 1, displayFrame: display, overlayWindowID: 2,
                                  overlayFrame: CGRect(x: 100, y: 100, width: 400, height: 60))!
        let capture = MosaicCapture()
        precondition(MosaicCapture.pauseDuration == 3_000_000_000)
        capture.show(region)
        capture.pause()
        try? await Task.sleep(nanoseconds: 150_000_000)
        precondition(capture.requested == region, "A brief hide should retain the capture request")

        capture.show(region)
        precondition(capture.requested == region, "An immediate resume should reuse the capture request")
        capture.pause()
        capture.show(nil)
        precondition(capture.requested == nil, "An explicit stop must bypass the grace period")

        capture.show(region)
        capture.pause()
        try? await Task.sleep(nanoseconds: 2_500_000_000)
        precondition(capture.requested == region, "The grace period should exceed 2.5 seconds")
        try? await Task.sleep(nanoseconds: 650_000_000)
        precondition(capture.requested == nil, "The capture request must expire after three seconds")
    }

    private static func checkShortcuts() throws {
        let shortcuts = GlobalShortcuts()
        let original = Shortcut(key: UInt32(kVK_F17), modifiers: UInt32(controlKey | optionKey | cmdKey),
                                keyLabel: "F17")
        let candidate = Shortcut(key: UInt32(kVK_F18), modifiers: original.modifiers, keyLabel: "F18")
        try shortcuts.assign(original, to: .toggle)
        do {
            try shortcuts.assign(original, to: .reveal)
            preconditionFailure("Expected in-app conflict")
        } catch .duplicate(let action) {
            precondition(action == .toggle)
        }
        var otherRef: EventHotKeyRef?
        precondition(RegisterEventHotKey(candidate.key, candidate.modifiers,
                                         EventHotKeyID(signature: 0x54455354, id: 1),
                                         GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive),
                                         &otherRef) == noErr)
        do {
            try shortcuts.assign(candidate, to: .toggle)
            preconditionFailure("Expected exclusive Carbon conflict")
        } catch .registration {
            precondition(shortcuts.activeShortcut(for: .toggle)?.matches(original) == true)
        }
        if let otherRef { UnregisterEventHotKey(otherRef) }
        try shortcuts.assign(candidate, to: .toggle)
        precondition(shortcuts.activeShortcut(for: .toggle)?.matches(candidate) == true)
        try shortcuts.assign(original, to: .reveal)
    }
}
