import Foundation

/// The back wall of an indoor Scene with no window: it takes the sky's place, in the sky's colours made flatter and
/// darker, and a room light stands where the sun or the moon would stand.
struct ArtBackWall: Decodable, Sendable, Equatable {
    /// How far each sky colour moves toward the mean of the three.
    var flatten: Double
    /// How far each colour then moves toward black, or toward white below 0, in each Purpose and look.
    var darken: PerLook<Double>
    var light: RoomLight
}

/// The light of a back wall. The Scene file holds its colour and strength; the code holds its shape.
struct RoomLight: Decodable, Sendable, Equatable {
    enum Kind: String, Decodable, Sendable {
        /// A stage light with a faint cone down to the near layer.
        case spotlight
        /// A shade on a short arm from a small plate on the back wall, on the right of the shade.
        case wallLamp
    }

    var kind: Kind
    var color: PerPurpose<ArtColor>
    /// The factor for every opacity of the light.
    var strength: PerPurpose<Double>
    /// The factor for every opacity of a spotlight's cone. Only a spotlight has one, and it must have one.
    var cone: PerPurpose<Double>?
    /// A fixed x in phone points, in every Purpose: only the light's height follows the arc. A wider screen keeps the
    /// light's distance from the right edge. Nil puts the light where the sun or the moon would stand.
    var x: Double?

    private enum CodingKeys: CodingKey {
        case kind, color, strength, cone, x
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = try container.decode(Kind.self, forKey: .kind)
        color = try container.decode(PerPurpose<ArtColor>.self, forKey: .color)
        strength = try container.decode(PerPurpose<Double>.self, forKey: .strength)
        cone = try container.decodeIfPresent(PerPurpose<Double>.self, forKey: .cone)
        x = try container.decodeIfPresent(Double.self, forKey: .x)
        guard (kind == .spotlight) == (cone != nil) else {
            throw DecodingError.dataCorruptedError(
                forKey: .cone, in: container, debugDescription: "A spotlight has a cone, and a wall lamp has none")
        }
    }
}

/// A city line behind the far layer's wall, seen through its window. It is drawn as a land layer inside the far
/// layer, so it moves with the wall.
struct ArtCity: Decodable, Sendable, Equatable {
    /// Points in land box points, as a land ridge.
    var ridge: [CGPoint]
    /// How far the far paper moves toward the sky's middle colour.
    var skyMix: Double
    /// How far the colour then moves toward black.
    var darken: Double
}

extension RoomLight {
    /// Where the light stands at `angle` degrees on `arc`, on a screen of `size`: where the sun or the moon would
    /// stand, or at its fixed x. With `kindRowY`, Home's kind row's middle, it stays below the row, and with `floor`,
    /// from `SceneArt.sunFloor(screenHeight:)`, below the words.
    func centre(
        angle: Double, arc: PaperGeometry.Arc, in size: CGSize, kindRowY: Double? = nil, floor: Double? = nil
    ) -> CGPoint {
        let centre = PaperGeometry.skyBodyCentre(angle: angle, arc: arc, in: size, kindRowY: kindRowY, floor: floor)
        guard let x else { return centre }
        return CGPoint(x: size.width - (SceneArtSettings.phone.width - x), y: centre.y)
    }
}
