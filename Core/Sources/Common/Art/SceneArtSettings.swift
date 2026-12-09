import Foundation
import SwiftUI

/// A Scene's Paper glow art, from the `art` key of its Scene file. The land and the details come from
/// `showcases/compose-scenes/<id>.js`; Train ride's train from outside comes from `tunerr-horizon-player.html`.
///
/// Places follow the compose tool: the phone is 393 x 852 pt and the land box is its bottom 382 pt, from y 470.
struct SceneArtSettings: Decodable, Sendable, Equatable {
    /// The base colours of the near, the middle and the far land, in this order.
    var palette: [ArtColor]
    /// The ridges of the far, the middle and the near land: points in the land box, from the left edge to the right.
    var ridges: [[CGPoint]]
    /// How fast each ridge scrolls to the left while the art moves, far to near, in phone points per second. Nil keeps
    /// the land still. A scrolling ridge repeats every screen width, so its two ends must meet.
    var scroll: [Double]?
    /// The back wall that takes the sky's place in a room with no window.
    var backWall: ArtBackWall?
    /// The city line behind the far layer's wall.
    var city: ArtCity?
    /// Where the sun or the moon stands on its arc in each Purpose, in degrees, in place of the Purpose's own angle, so
    /// that it shows whole in a window.
    var sunAngle: PerPurpose<Double>?
    /// How far the far paper moves toward black, or toward white below 0, in each Purpose and look: a wall's tone that
    /// keeps the words on it readable.
    var farTone: PerLook<Double>?
    var details: [ArtDetail]

    static let phone = CGSize(width: 393, height: 852)

    /// Whether the far ridge is a wall with a window, which covers the top of the screen beside the window.
    var hasFarWall: Bool { window != nil }
    static let landHeight = 382.0

    /// Reads the art of a Scene file.
    static func load(file: URL) throws -> SceneArtSettings {
        struct File: Decodable { var art: SceneArtSettings }
        return try JSONDecoder().decode(File.self, from: Data(contentsOf: file)).art
    }

    @MainActor private static var bundled: [String: SceneArtSettings] = [:]

    /// The art of a Scene that the app bundles in `Scenes/<id>.json`, read once. Nil when the file has no art.
    @MainActor
    static func bundled(_ id: String, in bundle: Bundle = .main) -> SceneArtSettings? {
        if let art = bundled[id] { return art }
        guard let file = bundle.url(forResource: id, withExtension: "json", subdirectory: "Scenes"),
            let art = try? load(file: file)
        else { return nil }
        bundled[id] = art
        return art
    }
}

extension SceneArtSettings {
    private enum CodingKeys: CodingKey {
        case palette, ridges, scroll, backWall, city, sunAngle, farTone, details
    }

    /// Rejects a `scroll` that does not give each ridge one speed.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            palette: try container.decode([ArtColor].self, forKey: .palette),
            ridges: try container.decode([[CGPoint]].self, forKey: .ridges),
            scroll: try container.decodeIfPresent([Double].self, forKey: .scroll),
            backWall: try container.decodeIfPresent(ArtBackWall.self, forKey: .backWall),
            city: try container.decodeIfPresent(ArtCity.self, forKey: .city),
            sunAngle: try container.decodeIfPresent(PerPurpose<Double>.self, forKey: .sunAngle),
            farTone: try container.decodeIfPresent(PerLook<Double>.self, forKey: .farTone),
            details: try container.decode([ArtDetail].self, forKey: .details))
        if let scroll, scroll.count != ridges.count {
            throw DecodingError.dataCorruptedError(
                forKey: .scroll, in: container, debugDescription: "One scroll speed for each ridge")
        }
    }
}

/// One detail: a paper-cut shape of the source of a signature sound, set in one land layer.
struct ArtDetail: Decodable, Sendable, Equatable {
    /// The Element whose sound the detail shows. Nil for a detail that only dresses the land, such as Train ride's
    /// telegraph poles.
    var element: String?
    /// The compose shape that the parts come from.
    var shape: String
    /// 0 far, 1 middle, 2 near.
    var layer: Int
    /// The anchor, as fractions of the phone's width and height. A grounded shape stands on its anchor.
    var x: Double
    var y: Double
    var size: Double
    /// Cut from the layer's paper: the layer's land covers its base.
    var cut = false
    /// How the detail moves while the Scene plays.
    var motion: DetailMotion?
    /// For the motion `scroll`: phone points per second.
    var speed: Double?
    /// How the detail answers each event of its Element.
    var event: DetailEvent?
    /// The Element of the detail that this one goes with in the player, as sparks go with their fire.
    var follows: String?
    /// The solid extent around the anchor, in shape units: x, y, width and height.
    var box: [Double]
    /// Shapes around the anchor, in shape units: one unit is one point at size 1.
    var parts: [ArtPart]
    /// Soft light under the shape.
    var glows: [ArtGlow] = []

    private enum CodingKeys: CodingKey {
        case element, shape, layer, x, y, size, cut, motion, speed, event, follows, box, parts, glows
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        element = try container.decodeIfPresent(String.self, forKey: .element)
        shape = try container.decode(String.self, forKey: .shape)
        layer = try container.decode(Int.self, forKey: .layer)
        x = try container.decode(Double.self, forKey: .x)
        y = try container.decode(Double.self, forKey: .y)
        size = try container.decode(Double.self, forKey: .size)
        cut = try container.decodeIfPresent(Bool.self, forKey: .cut) ?? false
        motion = try container.decodeIfPresent(DetailMotion.self, forKey: .motion)
        speed = try container.decodeIfPresent(Double.self, forKey: .speed)
        event = try container.decodeIfPresent(DetailEvent.self, forKey: .event)
        follows = try container.decodeIfPresent(String.self, forKey: .follows)
        box = try container.decode([Double].self, forKey: .box)
        parts = try container.decode([ArtPart].self, forKey: .parts)
        glows = try container.decodeIfPresent([ArtGlow].self, forKey: .glows) ?? []
        guard (0...2).contains(layer), box.count == 4 else {
            throw DecodingError.dataCorruptedError(forKey: .layer, in: container, debugDescription: "Bad layer or box")
        }
    }

    /// The solid extent as a rectangle in shape units.
    var bounds: CGRect { CGRect(x: box[0], y: box[1], width: box[2], height: box[3]) }
}

/// A filled shape of a detail.
struct ArtPart: Decodable, Sendable, Equatable {
    var path: Path
    var paint: PerPurpose<ArtColor>
    var evenOdd = false

    private enum CodingKeys: String, CodingKey {
        case d, paint, evenOdd
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let data = try container.decode(String.self, forKey: .d)
        do {
            path = try PathData.path(data)
        } catch {
            throw DecodingError.dataCorruptedError(forKey: .d, in: container, debugDescription: "Bad path: \(data)")
        }
        paint = try container.decode(PerPurpose<ArtColor>.self, forKey: .paint)
        evenOdd = try container.decodeIfPresent(Bool.self, forKey: .evenOdd) ?? false
    }
}

/// Soft light: an ellipse filled with a radial gradient, blended like light.
struct ArtGlow: Decodable, Sendable, Equatable {
    /// The centre and the radii, in shape units: x, y, horizontal radius, vertical radius.
    var at: [Double]
    var stops: [Stop]

    struct Stop: Decodable, Sendable, Equatable {
        var location: Double
        var color: PerPurpose<ArtColor>

        init(from decoder: any Decoder) throws {
            var container = try decoder.unkeyedContainer()
            location = try container.decode(Double.self)
            color = try container.decode(PerPurpose<ArtColor>.self)
        }
    }
}

/// How a detail moves while its Scene plays.
enum DetailMotion: String, Decodable, Sendable, CaseIterable {
    /// Leans to and fro from its base, like a tree in the wind.
    case sway
    /// Stretches up and down from its base, like a flame.
    case flicker
    /// Slides a little to and fro, like a wave.
    case drift
    /// Moves down and to the left through its box, wrapping, like rain.
    case fall
    /// Moves up through its box and fades, wrapping, like sparks.
    case rise
    /// Only its glow brightens and dims a little, like a lamp.
    case breathe
    /// Moves to the left at its `speed` and repeats every width of its box, like poles past a train window.
    case scroll
}

/// How a detail answers one event of its Element.
enum DetailEvent: String, Decodable, Sendable, CaseIterable {
    /// Lifts a little and settles, like a bird that calls.
    case hop
    /// Tilts once from its base and back, like a tree whose owl calls.
    case nod
    /// Shakes once, like a cup on a saucer.
    case jolt
    /// Dips once a little and comes back, with no tilt, like a train on a rail joint.
    case dip
    /// Grows a little and brightens, like a ring on a puddle.
    case pulse
    /// Lights the far sky, like thunder.
    case flash
}
