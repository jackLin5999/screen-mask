import AppKit
import CoreGraphics

struct Display: Equatable {
    let id: String
    let frame: CGRect

    static var connected: [Display] {
        NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
                  let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue()
            else { return nil }
            return Display(id: CFUUIDCreateString(nil, uuid) as String, frame: screen.frame)
        }
    }

    static func containing(_ point: CGPoint, in displays: [Display]) -> Display? {
        displays.first { $0.frame.contains(point) }
    }

    static func best(for rect: CGRect, in displays: [Display]) -> Display? {
        containing(CGPoint(x: rect.midX, y: rect.midY), in: displays)
            ?? displays.max { intersectionArea(rect, $0.frame) < intersectionArea(rect, $1.frame) }
    }

    private static func intersectionArea(_ lhs: CGRect, _ rhs: CGRect) -> CGFloat {
        let area = lhs.intersection(rhs)
        return area.isNull ? 0 : area.width * area.height
    }
}

struct Placement: Codable {
    static let minimum = CGSize(width: 48, height: 20)

    var displayID: String
    var width: CGFloat
    var height: CGFloat
    var horizontal: CGFloat
    var vertical: CGFloat

    init(frame: CGRect, display: Display) {
        let frame = Self.moved(frame, by: .zero, in: display.frame)
        displayID = display.id
        width = frame.width
        height = frame.height
        let horizontalRoom = display.frame.width - frame.width
        let verticalRoom = display.frame.height - frame.height
        horizontal = horizontalRoom > 0 ? (frame.minX - display.frame.minX) / horizontalRoom : 0
        vertical = verticalRoom > 0 ? (frame.minY - display.frame.minY) / verticalRoom : 0
    }

    func frame(on display: Display) -> CGRect {
        let saved = CGRect(x: 0, y: 0, width: width, height: height)
        let size = Self.moved(saved, by: .zero, in: display.frame).size
        return CGRect(
            x: display.frame.minX + Self.clamp(horizontal, 0, 1) * (display.frame.width - size.width),
            y: display.frame.minY + Self.clamp(vertical, 0, 1) * (display.frame.height - size.height),
            width: size.width,
            height: size.height
        )
    }

    static func initialFrame(on display: Display) -> CGRect {
        subtitleFrame(on: display, centeredAt: CGPoint(x: display.frame.midX,
            y: display.frame.minY + display.frame.height * 0.16 + MaskShape.subtitleSize.height / 2))
    }

    static func subtitleFrame(on display: Display, centeredAt center: CGPoint) -> CGRect {
        let width = min(MaskShape.subtitleSize.width, display.frame.width * 0.65)
        let height = MaskShape.subtitleSize.height * (width / MaskShape.subtitleSize.width)
        return fitted(CGRect(x: center.x - width / 2, y: center.y - height / 2,
                             width: width, height: height), in: display.frame)
    }

    static func fitted(_ rect: CGRect, in area: CGRect, square: Bool = false) -> CGRect {
        if square {
            let limit = min(area.width, area.height)
            let side = clamp(sqrt(rect.width * rect.height), min(minimum.width, limit), limit)
            return CGRect(x: clamp(rect.midX - side / 2, area.minX, area.maxX - side),
                          y: clamp(rect.midY - side / 2, area.minY, area.maxY - side),
                          width: side, height: side)
        }
        let width = clamp(rect.width, min(minimum.width, area.width), area.width)
        let height = clamp(rect.height, min(minimum.height, area.height), area.height)
        return CGRect(x: clamp(rect.minX, area.minX, area.maxX - width),
                      y: clamp(rect.minY, area.minY, area.maxY - height),
                      width: width, height: height)
    }

    static func matchingAspect(of rect: CGRect, ratio: CGFloat, in area: CGRect) -> CGRect {
        let width = sqrt(rect.width * rect.height * ratio)
        let height = width / ratio
        let proposed = CGRect(x: rect.midX - width / 2, y: rect.midY - height / 2,
                              width: width, height: height)
        return moved(proposed, by: .zero, in: area)
    }

    static func moved(_ rect: CGRect, by delta: CGPoint, in area: CGRect) -> CGRect {
        guard rect.width > 0, rect.height > 0 else { return rect }
        // Only scale when the current size cannot fit on the destination display.
        let scale = min(1, area.width / rect.width, area.height / rect.height)
        let width = rect.width * scale
        let height = rect.height * scale
        return CGRect(x: clamp(rect.midX + delta.x - width / 2, area.minX, area.maxX - width),
                      y: clamp(rect.midY + delta.y - height / 2, area.minY, area.maxY - height),
                      width: width, height: height)
    }

    static func clamp(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
        min(max(value, lower), upper)
    }
}

struct ResizeEdges: OptionSet {
    let rawValue: Int

    static let left = Self(rawValue: 1)
    static let right = Self(rawValue: 2)
    static let bottom = Self(rawValue: 4)
    static let top = Self(rawValue: 8)

    var isCorner: Bool {
        !intersection([.left, .right]).isEmpty && !intersection([.top, .bottom]).isEmpty
    }

    func resizing(_ frame: CGRect, by delta: CGPoint, in area: CGRect) -> CGRect {
        var left = frame.minX
        var right = frame.maxX
        var bottom = frame.minY
        var top = frame.maxY
        let minWidth = min(Placement.minimum.width, area.width, frame.width)
        let minHeight = min(Placement.minimum.height, area.height, frame.height)
        if contains(.left) {
            left = Placement.clamp(left + delta.x, area.minX, right - minWidth)
        }
        if contains(.right) {
            right = Placement.clamp(right + delta.x, left + minWidth, area.maxX)
        }
        if contains(.bottom) {
            bottom = Placement.clamp(bottom + delta.y, area.minY, top - minHeight)
        }
        if contains(.top) {
            top = Placement.clamp(top + delta.y, bottom + minHeight, area.maxY)
        }
        return CGRect(x: left, y: bottom, width: right - left, height: top - bottom)
    }

    func resizingSquare(_ frame: CGRect, by delta: CGPoint, in area: CGRect) -> CGRect {
        let horizontal: CGFloat = contains(.left) ? -1 : contains(.right) ? 1 : 0
        let vertical: CGFloat = contains(.bottom) ? -1 : contains(.top) ? 1 : 0
        guard horizontal != 0 || vertical != 0 else { return frame }

        let anchorX = frame.midX - horizontal * frame.width / 2
        let anchorY = frame.midY - vertical * frame.height / 2
        let availableX: CGFloat
        switch horizontal {
        case -1: availableX = anchorX - area.minX
        case 1: availableX = area.maxX - anchorX
        default: availableX = 2 * min(anchorX - area.minX, area.maxX - anchorX)
        }
        let availableY: CGFloat
        switch vertical {
        case -1: availableY = anchorY - area.minY
        case 1: availableY = area.maxY - anchorY
        default: availableY = 2 * min(anchorY - area.minY, area.maxY - anchorY)
        }

        let change = (delta.x * horizontal + delta.y * vertical) / (abs(horizontal) + abs(vertical))
        let limit = max(0, min(availableX, availableY))
        let side = Placement.clamp(frame.width + change, min(Placement.minimum.width, limit), limit)
        return CGRect(x: anchorX - (1 - horizontal) * side / 2,
                      y: anchorY - (1 - vertical) * side / 2, width: side, height: side)
    }

}
