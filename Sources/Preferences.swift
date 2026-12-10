import AppKit

struct MaskColor: Codable {
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0

    var native: NSColor {
        NSColor(srgbRed: Placement.clamp(red, 0, 1), green: Placement.clamp(green, 0, 1),
                blue: Placement.clamp(blue, 0, 1), alpha: 1)
    }

    init() {}

    init?(_ color: NSColor) {
        guard let color = color.usingColorSpace(.sRGB) else { return nil }
        red = color.redComponent
        green = color.greenComponent
        blue = color.blueComponent
    }
}

struct Preferences: Codable {
    private struct ShapeMemory: Codable {
        var placement: Placement?
        var color: MaskColor
        var opacity: CGFloat
        var mosaic: Bool?
        var standardShape: Bool?
    }

    var placement: Placement?
    var color = MaskColor()
    var opacity: CGFloat = 1
    // Optional so preferences saved by earlier versions still decode.
    var mosaic: Bool?
    var usesMosaic: Bool { mosaic == true }
    var maskShape: MaskShape?
    var shape: MaskShape { maskShape ?? .subtitleBar }
    var standardShape: Bool?
    var usesStandardShape: Bool { standardShape ?? shape.defaultsToStandardProportions }
    var visible = true
    var editing = true
    var shortcuts: [UInt32: Shortcut] = [:]
    private var shapeMemories: [String: ShapeMemory]?

    static let key = "SubtitleMask.preferences.v1"

    init() {}

    init(restoring defaults: UserDefaults) {
        self = defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(Self.self, from: $0) } ?? Self()
        if let memory = shapeMemories?[shape.rawValue] {
            apply(memory)
        } else {
            opacity = Placement.clamp(opacity, 0, 1)
        }
    }

    mutating func selectShape(_ shape: MaskShape) -> Bool {
        rememberCurrentShape()
        maskShape = shape
        guard let memory = shapeMemories?[shape.rawValue] else {
            placement = nil
            standardShape = shape.defaultsToStandardProportions
            return false
        }
        apply(memory)
        return true
    }

    private mutating func rememberCurrentShape() {
        let memory = ShapeMemory(placement: placement, color: color, opacity: opacity,
                                 mosaic: mosaic, standardShape: standardShape)
        let key = shape.rawValue
        if shapeMemories == nil { shapeMemories = [:] }
        shapeMemories?[key] = memory
    }

    private mutating func apply(_ memory: ShapeMemory) {
        placement = memory.placement
        color = memory.color
        opacity = Placement.clamp(memory.opacity, 0, 1)
        mosaic = memory.mosaic
        standardShape = memory.standardShape
    }

    mutating func save(to defaults: UserDefaults) {
        rememberCurrentShape()
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.key)
        }
    }

    func shortcut(for action: ShortcutAction) -> Shortcut {
        shortcuts[action.rawValue] ?? action.defaultShortcut
    }
}
