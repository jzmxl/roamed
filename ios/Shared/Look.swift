import SwiftUI
import simd

/// The three looks. Everything on screen takes its colours and lettering from here.
enum Look: String, CaseIterable, Identifiable, Codable {
    case gold, passport, night
    var id: String { rawValue }
    var index: Int { Look.allCases.firstIndex(of: self)! }
    var name: String { ["Gold foil", "Passport", "Night flight"][index] }
    var about: String { ["Scratch away gold to find satellite terrain", "Ink the page and collect stamps", "City lights and flight paths after dark"][index] }
    var dark: Bool { self != .passport }

    var bg: Color { Self.hex([0x10202E, 0xF3EADA, 0x0B0D17][index]) }
    var card: Color { Self.hex([0x1A2F41, 0xFFFAF0, 0x171B2E][index]) }
    var raised: Color { Self.hex([0x27425A, 0xEADFC9, 0x262C48][index]) }
    var text: Color { Self.hex([0xF6EBD0, 0x2B2A33, 0xEDEFFA][index]) }
    var soft: Color { Self.hex([0xA9BAC6, 0x665F54, 0x9FA5C2][index]) }
    var accent: Color { Self.hex([0xDDB24A, 0xB23A3A, 0xFFB454][index]) }
    var second: Color { Self.hex([0x7FB6A6, 0x2F5D8C, 0x6FE0D2][index]) }
    var onAccent: Color { Self.hex([0x2A1D02, 0xFFFFFF, 0x2A1700][index]) }
    static let inks: [Color] = [0xB23A3A, 0x2F5D8C, 0x3C7A57, 0x7A4B8C, 0xA85A1F, 0x277277].map(hex)

    static func hex(_ v: Int) -> Color { Color(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) }
    static func rgba(_ v: Int, _ a: Float) -> SIMD4<Float> { SIMD4(Float(v >> 16 & 255) / 255, Float(v >> 8 & 255) / 255, Float(v & 255) / 255, a) }
    var sky: SIMD4<Float> { Self.rgba([0x10202E, 0xF3EADA, 0x0B0D17][index], 1) }
    var lines: (coast: SIMD4<Float>, border: SIMD4<Float>, inner: SIMD4<Float>) {
        switch self {
        case .gold: (Self.rgba(0x3A2A08, 0.75), Self.rgba(0x3A2A08, 0.85), Self.rgba(0x3A2A08, 0.55))
        case .passport: (Self.rgba(0x7D7263, 0.8), Self.rgba(0x7D7263, 0.9), Self.rgba(0x7D7263, 0.5))
        case .night: (Self.rgba(0x4C568A, 0.9), Self.rgba(0x5A659C, 0.85), Self.rgba(0x5A659C, 0.45))
        }
    }
    var arc: SIMD4<Float> { [Self.rgba(0xFFF3CF, 0.95), Self.rgba(0x2B2A33, 0.85), Self.rgba(0x6FE0D2, 0.95)][index] }
    var pin: SIMD4<Float> { [Self.rgba(0xD2553C, 1), Self.rgba(0x2B2A33, 1), Self.rgba(0x6FE0D2, 1)][index] }

    var face: (String, String) { [("JosefinSans-Regular", "JosefinSans-SemiBold"), ("ZillaSlab-Regular", "ZillaSlab-SemiBold"), ("SairaSemiCondensed-Regular", "SairaSemiCondensed-SemiBold")][index] }
    /// Lettering that grows with the phone's text size setting.
    func font(_ size: CGFloat, bold: Bool = false, _ style: Font.TextStyle = .body) -> Font { .custom(bold ? face.1 : face.0, size: size, relativeTo: style) }
    func uiFont(_ size: CGFloat, bold: Bool = true) -> UIFont { UIFont(name: bold ? face.1 : face.0, size: size) ?? .systemFont(ofSize: size, weight: bold ? .semibold : .regular) }
}

private struct LookKey: EnvironmentKey { static let defaultValue = Look.gold }
extension EnvironmentValues { var look: Look { get { self[LookKey.self] } set { self[LookKey.self] = newValue } } }
