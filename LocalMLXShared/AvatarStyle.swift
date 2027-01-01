import SwiftUI

/// How the person dressed their avatar. Stored in the app group so the widgets and the Dynamic
/// Island show the same one. Depends on SwiftUI only, like the avatar that draws it.
nonisolated struct AvatarStyle: Codable, Equatable, Sendable {
    /// An sRGB colour that can be saved.
    nonisolated struct Paint: Codable, Equatable, Sendable {
        var red: Double
        var green: Double
        var blue: Double

        init(_ red: Double, _ green: Double, _ blue: Double) {
            self.red = red
            self.green = green
            self.blue = blue
        }

        init(_ color: Color) {
            let resolved = color.resolve(in: EnvironmentValues())
            self.init(Double(resolved.red), Double(resolved.green), Double(resolved.blue))
        }

        var color: Color {
            Color(.sRGB, red: Self.unit(red), green: Self.unit(green), blue: Self.unit(blue))
        }

        private static func unit(_ value: Double) -> Double {
            value.isFinite ? min(max(value, 0), 1) : 0
        }
    }

    nonisolated enum HeadShape: String, Codable, CaseIterable, Sendable { case soft, round, square, dome, hexagon }
    nonisolated enum Eyes: String, Codable, CaseIterable, Sendable { case pill, round, square, happy, ring, heart, wink }
    nonisolated enum Mouth: String, Codable, CaseIterable, Sendable { case line, smile, grin, open, cat, none }
    nonisolated enum Antenna: String, Codable, CaseIterable, Sendable { case single, double, bolt, loop, sprout, none }
    nonisolated enum Ears: String, Codable, CaseIterable, Sendable { case capsule, round, cat, fins, bars, none }
    nonisolated enum Cheeks: String, Codable, CaseIterable, Sendable { case none, blush, freckles }
    nonisolated enum Accessory: String, Codable, CaseIterable, Sendable {
        case none, glasses, sunglasses, monocle, headphones, cap, crown, halo, flower, bowTie
    }

    var top: Paint
    var bottom: Paint
    var glow: Paint
    var visor: Paint
    var head = HeadShape.soft
    var eyes = Eyes.pill
    var mouth = Mouth.line
    var antenna = Antenna.single
    var ears = Ears.capsule
    var cheeks = Cheeks.none
    var accessory = Accessory.none

    /// The app's own colours, also used for the app icon.
    static let standard = AvatarStyle(
        top: Paint(0.49, 0.45, 1.0),
        bottom: Paint(0.11, 0.74, 0.78),
        glow: Paint(0.55, 1.0, 0.86),
        visor: Paint(0.07, 0.08, 0.17)
    )

    /// Ready-made colour sets; shapes and accessory are kept when one is applied.
    static let palettes: [AvatarStyle] = [
        .standard,
        AvatarStyle(top: Paint(1.0, 0.55, 0.35), bottom: Paint(0.93, 0.25, 0.50), glow: Paint(1.0, 0.88, 0.55), visor: Paint(0.19, 0.07, 0.12)),
        AvatarStyle(top: Paint(0.30, 0.85, 0.55), bottom: Paint(0.04, 0.52, 0.45), glow: Paint(0.80, 1.0, 0.65), visor: Paint(0.04, 0.14, 0.11)),
        AvatarStyle(top: Paint(0.36, 0.66, 1.0), bottom: Paint(0.16, 0.28, 0.85), glow: Paint(0.62, 0.92, 1.0), visor: Paint(0.05, 0.08, 0.20)),
        AvatarStyle(top: Paint(0.98, 0.80, 0.30), bottom: Paint(0.95, 0.52, 0.12), glow: Paint(1.0, 0.95, 0.70), visor: Paint(0.17, 0.10, 0.03)),
        AvatarStyle(top: Paint(0.95, 0.60, 0.82), bottom: Paint(0.62, 0.38, 0.92), glow: Paint(1.0, 0.80, 0.95), visor: Paint(0.15, 0.07, 0.19)),
        AvatarStyle(top: Paint(0.55, 0.58, 0.66), bottom: Paint(0.22, 0.24, 0.32), glow: Paint(0.60, 0.95, 1.0), visor: Paint(0.05, 0.06, 0.09)),
        AvatarStyle(top: Paint(0.97, 0.97, 0.99), bottom: Paint(0.72, 0.76, 0.86), glow: Paint(0.35, 0.90, 1.0), visor: Paint(0.10, 0.12, 0.20)),
        AvatarStyle(top: Paint(1.0, 0.45, 0.45), bottom: Paint(0.70, 0.08, 0.20), glow: Paint(1.0, 0.78, 0.72), visor: Paint(0.16, 0.04, 0.06)),
        AvatarStyle(top: Paint(0.34, 0.34, 0.40), bottom: Paint(0.10, 0.10, 0.12), glow: Paint(1.0, 0.82, 0.35), visor: Paint(0.04, 0.04, 0.05)),
        AvatarStyle(top: Paint(0.78, 0.72, 1.0), bottom: Paint(0.45, 0.82, 0.74), glow: Paint(0.85, 1.0, 0.90), visor: Paint(0.10, 0.09, 0.20)),
        AvatarStyle(top: Paint(0.10, 0.55, 0.70), bottom: Paint(0.04, 0.18, 0.40), glow: Paint(0.45, 1.0, 0.95), visor: Paint(0.02, 0.07, 0.13))
    ]

    func recoloured(like palette: AvatarStyle) -> AvatarStyle {
        var style = self
        style.top = palette.top
        style.bottom = palette.bottom
        style.glow = palette.glow
        style.visor = palette.visor
        return style
    }

    /// A random look built from the ready-made colours.
    static func surprise(using generator: inout some RandomNumberGenerator) -> AvatarStyle {
        var style = standard.recoloured(like: palettes.randomElement(using: &generator) ?? standard)
        style.head = HeadShape.allCases.randomElement(using: &generator) ?? .soft
        style.eyes = Eyes.allCases.randomElement(using: &generator) ?? .pill
        style.mouth = Mouth.allCases.randomElement(using: &generator) ?? .line
        style.antenna = Antenna.allCases.randomElement(using: &generator) ?? .single
        style.ears = Ears.allCases.randomElement(using: &generator) ?? .capsule
        style.cheeks = Cheeks.allCases.randomElement(using: &generator) ?? .none
        style.accessory = Accessory.allCases.randomElement(using: &generator) ?? .none
        return style
    }

    // MARK: Storage

    static let storageKey = "localMLX.avatarStyle.v1"

    static var defaults: UserDefaults {
        let group = "group.com.theonoel.LocalMLX"
        guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil else {
            return .standard
        }
        return UserDefaults(suiteName: group) ?? .standard
    }

    /// Saved data that is missing or damaged gives the standard look.
    init(data: Data?) {
        self = data.flatMap { try? JSONDecoder().decode(AvatarStyle.self, from: $0) } ?? .standard
    }

    var data: Data? { try? JSONEncoder().encode(self) }

    /// A look saved by an earlier version lacks the newer choices, and one saved by a later
    /// version may name a choice this one cannot draw: only that choice falls back.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func read<Value: Decodable>(_ key: CodingKeys, or fallback: Value) -> Value {
            (try? values.decode(Value.self, forKey: key)) ?? fallback
        }
        top = read(.top, or: Self.standard.top)
        bottom = read(.bottom, or: Self.standard.bottom)
        glow = read(.glow, or: Self.standard.glow)
        visor = read(.visor, or: Self.standard.visor)
        head = read(.head, or: .soft)
        eyes = read(.eyes, or: .pill)
        mouth = read(.mouth, or: .line)
        antenna = read(.antenna, or: .single)
        ears = read(.ears, or: .capsule)
        cheeks = read(.cheeks, or: .none)
        accessory = read(.accessory, or: .none)
    }

    private init(top: Paint, bottom: Paint, glow: Paint, visor: Paint) {
        self.top = top
        self.bottom = bottom
        self.glow = glow
        self.visor = visor
    }
}
