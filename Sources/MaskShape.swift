import CoreGraphics
import Foundation

enum MaskShape: String, CaseIterable, Codable {
    // Keep the saved identifier from the former sharp-cornered rectangle.
    case subtitleBar = "rectangle"
    case roundedRectangle
    case square
    case circle
    case ellipse
    case capsule
    case triangle
    case diamond
    case hexagon
    case star
    case heart

    var title: String {
        switch self {
        case .roundedRectangle: "圆角矩形"
        case .subtitleBar: "默认"
        case .square: "正方形"
        case .circle: "圆形"
        case .ellipse: "椭圆"
        case .capsule: "胶囊形"
        case .triangle: "三角形"
        case .diamond: "菱形"
        case .hexagon: "六边形"
        case .star: "五角星"
        case .heart: "心形"
        }
    }

    static let subtitleSize = CGSize(width: 680, height: 54)

    var keepsSquareBounds: Bool { self == .circle || self == .square }
    var hasRoundedCorners: Bool { self == .roundedRectangle || self == .subtitleBar }
    var hasRectangularBorder: Bool { hasRoundedCorners || self == .square }
    var defaultsToStandardProportions: Bool { self == .star || self == .heart }

    var standardAspectRatio: CGFloat {
        switch self {
        case .subtitleBar: Self.subtitleSize.width / Self.subtitleSize.height
        case .roundedRectangle: 4 / 3
        case .ellipse: 3 / 2
        case .capsule: 3
        case .triangle, .hexagon: 2 / sqrt(3)
        case .star: 2 * sin(2 * .pi / 5) / (1 + cos(.pi / 5))
        case .heart: 1.1
        case .circle, .square, .diamond: 1
        }
    }

    func standardBounds(in bounds: CGRect) -> CGRect {
        let width = min(bounds.width, bounds.height * standardAspectRatio)
        let height = min(bounds.height, bounds.width / standardAspectRatio)
        return CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2,
                      width: width, height: height)
    }

    func clippingPath(in bounds: CGRect, inset: Bool = false) -> CGPath? {
        switch self {
        case .roundedRectangle, .subtitleBar:
            // The backing layer supplies continuous corners when the mask fills the view.
            guard inset else { return nil }
            let radius = min(14, min(bounds.width, bounds.height) / 3)
            return CGPath(roundedRect: bounds, cornerWidth: radius, cornerHeight: radius, transform: nil)
        case .square:
            return nil
        case .circle, .ellipse:
            return CGPath(ellipseIn: bounds, transform: nil)
        case .capsule:
            let radius = min(bounds.width, bounds.height) / 2
            return CGPath(roundedRect: bounds, cornerWidth: radius, cornerHeight: radius, transform: nil)
        case .triangle:
            return Self.polygon(in: bounds, points: [(0.5, 1), (0, 0), (1, 0)])
        case .diamond:
            return Self.polygon(in: bounds, points: [(0.5, 1), (0, 0.5), (0.5, 0), (1, 0.5)])
        case .hexagon:
            return Self.polygon(in: bounds, points: [(0.25, 1), (0, 0.5), (0.25, 0),
                                                     (0.75, 0), (1, 0.5), (0.75, 1)])
        case .star:
            let points = (0..<10).map { index -> (CGFloat, CGFloat) in
                let angle = CGFloat.pi / 2 + CGFloat(index) * CGFloat.pi / 5
                let radius: CGFloat = index.isMultiple(of: 2) ? 1 : 0.382
                let halfWidth = sin(2 * CGFloat.pi / 5)
                let bottom = -cos(CGFloat.pi / 5)
                return (0.5 + cos(angle) * radius / (2 * halfWidth),
                        (sin(angle) * radius - bottom) / (1 - bottom))
            }
            return Self.polygon(in: bounds, points: points)
        case .heart:
            let path = CGMutablePath()
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: bounds.minX + x * bounds.width, y: bounds.minY + y * bounds.height)
            }
            path.move(to: point(0.5, 0))
            path.addCurve(to: point(0, 0.69), control1: point(0.28, 0.21), control2: point(0, 0.46))
            path.addCurve(to: point(0.25, 1), control1: point(0, 0.87), control2: point(0.11, 1))
            path.addCurve(to: point(0.5, 0.83), control1: point(0.36, 1), control2: point(0.45, 0.94))
            path.addCurve(to: point(0.75, 1), control1: point(0.55, 0.94), control2: point(0.64, 1))
            path.addCurve(to: point(1, 0.69), control1: point(0.89, 1), control2: point(1, 0.87))
            path.addCurve(to: point(0.5, 0), control1: point(1, 0.46), control2: point(0.72, 0.21))
            path.closeSubpath()
            return path
        }
    }

    private static func polygon(in bounds: CGRect, points: [(CGFloat, CGFloat)]) -> CGPath {
        let path = CGMutablePath()
        let vertices = points.map { CGPoint(x: bounds.minX + $0.0 * bounds.width,
                                            y: bounds.minY + $0.1 * bounds.height) }
        path.addLines(between: vertices)
        path.closeSubpath()
        return path
    }
}
