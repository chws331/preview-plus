import Foundation

/// Lightweight greeting model for Quick Look source preview.
struct Greeting: Sendable {
    let target: String
    let repeatCount: Int

    func render() -> [String] {
        (0..<repeatCount).map { index in
            "[\(index + 1)] Hello, \(target)!"
        }
    }
}

let sample = Greeting(target: "Preview Plus", repeatCount: 3)
for line in sample.render() {
    print(line)
}
