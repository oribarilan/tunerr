/// The name that Save suggests for a new Mix: the Scene name and the lowest number from 2 up that no Mix has, such
/// as "Forest 2". The Scene's own settings count as the first.
enum MixName {
    static func suggested(for title: String, taken: [String]) -> String {
        let names = Set(taken)
        var number = 2
        while names.contains("\(title) \(number)") { number += 1 }
        return "\(title) \(number)"
    }
}
