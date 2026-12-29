import Foundation

struct Position: Codable {
    var x: Double, y: Double
    var scale = 1.0, visible = true
}
enum Light: String, CaseIterable, Codable {
    case dawn = "清晨"
    case day = "午后"
    case dusk = "黄昏"
    case night = "夜晚"
}
enum Weather: String, CaseIterable, Codable {
    case sun = "晴天"
    case rain = "雨天"
    case snow = "雪天"
}
struct Preferences: Codable {
    var clock = Position(x: 0.5, y: 0.18)
    var timer = Position(x: 0.5, y: 0.33)
    var exam = Position(x: 0.5, y: 0.83)
    var cat = Position(x: 0.78, y: 0.7)
    var editorCat = Position(x: 0.78, y: 0.75, visible: false)
    var light = Light.day, weather = Weather.sun
    var remind = false
    var appearance: Palette?
    var recentBook: UUID?
    var recentlyOpened: [UUID]?
    mutating func noteOpening(_ id: UUID) {
        var trail = recentlyOpened ?? []
        if let last = recentBook { trail.insert(last, at: 0) }
        trail.insert(id, at: 0)
        var seen = Set<UUID>()
        recentlyOpened = Array(trail.filter { seen.insert($0).inserted }.prefix(8))
        recentBook = id
    }
}

struct Palette: Codable, Equatable {
    var background = 0xF6F6F6
    var symbols = 0x101010
    var text = 0x151515
    var toolbar = 0xFFFFFF
    var selection = 0x111111
    var glass = true
    var opacity = 0.52
    var tone: PaperTone?
    var lastTone: PaperTone?
    // Optional overlay keeps pre-2.4 palettes and the old enum readable.
    var moonlight: Bool?
    var isMoon: Bool { moonlight == true }
    var paletteIndex: Int {
        get { isMoon ? 1 : (tone == nil ? 0 : 2) }
        set {
            moonlight = newValue == 1 ? true : nil
            if newValue != 1 { tone = newValue == 2 ? (lastTone ?? tone ?? .sea) : nil }
        }
    }
}
extension Preferences {
    var look: Palette {
        get { appearance ?? Palette() }
        set { appearance = newValue }
    }
}

// Leave the five user-selected colors intact when trying a tint.
enum PaperTone: String, Codable, CaseIterable {
    case sea = "晴海"
    case pine = "青竹"
    case iris = "暮紫"
    var tones: (page: Int, text: Int, icon: Int, bar: Int, accent: Int) {
        switch self {
        case .sea: (0xEDF3F9, 0x1B2B41, 0x315D88, 0xF6FAFF, 0x2260B3)
        case .pine: (0xEDF5F1, 0x1E332F, 0x26655C, 0xF7FFFA, 0x126C61)
        case .iris: (0xF4F0F9, 0x2F2543, 0x624D8B, 0xFDF9FF, 0x6944AC)
        }
    }
}

extension Palette {
    var presented: Palette {
        if isMoon {
            var copy = self
            copy.tone = nil
            copy.background = 0xF4F3EF
            copy.toolbar = 0xFFFDF8
            copy.text = 0x202A36
            copy.symbols = 0x425364
            copy.selection = 0x305674
            return copy
        }
        guard let c = tone?.tones else { return self }
        var copy = self
        copy.background = c.page
        copy.symbols = c.icon
        copy.text = c.text
        copy.toolbar = c.bar
        copy.selection = c.accent
        return copy
    }
}

extension Palette {
    // sRGB relative luminance. Choose the more legible of black and white
    // for both the preset accents and colors from the custom color picker.
    static func luminance(_ rgb: Int) -> Double {
        func linear(_ byte: Int) -> Double {
            let c = Double(byte & 255) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(rgb >> 16) + 0.7152 * linear(rgb >> 8) + 0.0722 * linear(rgb)
    }
    var usesDarkLabel: Bool {
        let base = Self.luminance(selection) + 0.05
        return base / 0.05 >= 1.05 / base
    }
}

// Preserve older palette fields in backups without applying their colors to chrome.
extension Palette {
    var interfaceColors: Palette { Palette(glass: glass, opacity: opacity) }
}

enum DockLocation: String, CaseIterable {
    case automatic = "自动", left = "左侧", bottom = "底部"
    func vertical(_ size: CGSize) -> Bool {
        switch self {
        case .automatic: LayoutRules.useRail(width: size.width, height: size.height)
        case .left: size.height >= 360 && size.width >= 540
        case .bottom: false
        }
    }
}
