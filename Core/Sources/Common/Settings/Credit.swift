import Foundation

/// One entry of `credits.json`: a Freesound sound and the bundled files that the app cut from it.
struct Credit: Decodable, Sendable {
    /// The id of the Scene that plays the files.
    let scene: String
    let title: String
    let author: String
    /// The license's short name, such as "CC BY 4.0".
    let license: String
    /// The license's page.
    let licenseURL: URL
    /// The sound's Freesound page.
    let url: URL
    /// The bundled files, as paths in the bundle, such as `Audio/forest/714265.mp3`.
    let files: [String]

    /// The credits in a `credits.json` file, in the file's order.
    static func list(file: URL) throws -> [Credit] {
        try JSONDecoder().decode([Credit].self, from: Data(contentsOf: file))
    }

    /// The credits that the app bundles.
    static func bundled(in bundle: Bundle = .main) throws -> [Credit] {
        guard let file = bundle.url(forResource: "credits", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try list(file: file)
    }
}
