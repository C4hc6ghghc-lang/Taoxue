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
}

struct Palette: Codable, Equatable {
    var background = 0xF6F6F6
    var symbols = 0x101010
    var text = 0x151515
    var toolbar = 0xFFFFFF
    var selection = 0x111111
    var glass = true
    var opacity = 0.52
}
extension Preferences {
    var look: Palette {
        get { appearance ?? Palette() }
        set { appearance = newValue }
    }
}
