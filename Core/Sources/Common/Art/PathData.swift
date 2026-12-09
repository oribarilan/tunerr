import SwiftUI

/// Reads the path data of the Scene files: absolute `M`, `L`, `C` and `Q` commands and `Z`, the form that the port
/// of the compose scenes writes.
enum PathData {
    struct Failure: Error, Equatable {
        var data: String
    }

    static func path(_ data: String) throws(Failure) -> Path {
        var path = Path()
        var numbers: [Double] = []
        var command: Character?

        func finish() throws(Failure) {
            guard let command else {
                if !numbers.isEmpty { throw Failure(data: data) }
                return
            }
            let count = ["M": 2, "L": 2, "C": 6, "Q": 4, "Z": 0][command]!
            guard numbers.count == count, command == "M" || command == "Z" || !path.isEmpty else {
                throw Failure(data: data)
            }
            let points = stride(from: 0, to: count, by: 2).map { CGPoint(x: numbers[$0], y: numbers[$0 + 1]) }
            switch command {
            case "M": path.move(to: points[0])
            case "L": path.addLine(to: points[0])
            case "C": path.addCurve(to: points[2], control1: points[0], control2: points[1])
            case "Q": path.addQuadCurve(to: points[1], control: points[0])
            default: path.closeSubpath()
            }
            numbers = []
        }

        var token = ""
        func endNumber() throws(Failure) {
            guard !token.isEmpty else { return }
            guard let value = Double(token) else { throw Failure(data: data) }
            numbers.append(value)
            token = ""
        }

        for character in data {
            switch character {
            case "M", "L", "C", "Q", "Z":
                try endNumber()
                try finish()
                command = character
            case " ", ",":
                try endNumber()
            case "-" where !token.isEmpty && token.last != "e":
                try endNumber()
                token = "-"
            case "0"..."9", ".", "-", "e":
                token.append(character)
            default:
                throw Failure(data: data)
            }
        }
        try endNumber()
        try finish()
        return path
    }
}
