import LexicalCore
import SwiftUI

/// A place for a word around the root, taken from the Figma design.
/// All numbers are shares of the matrix's width.
struct MatrixSlot {
    /// The distance from the middle of the matrix.
    let x: Double
    let y: Double
    let diameter: Double

    static let height = 1.16
    static let rootDiameter = 0.27

    private static let topLeft = MatrixSlot(x: -0.19, y: -0.46, diameter: 0.22)
    private static let topRight = MatrixSlot(x: 0.20, y: -0.42, diameter: 0.25)
    private static let left = MatrixSlot(x: -0.35, y: -0.17, diameter: 0.22)
    private static let right = MatrixSlot(x: 0.31, y: 0.19, diameter: 0.24)
    private static let bottomLeft = MatrixSlot(x: -0.29, y: 0.28, diameter: 0.26)
    private static let bottom = MatrixSlot(x: 0.02, y: 0.46, diameter: 0.22)

    /// Smaller families leave out places so that the rest stay balanced.
    private static func slots(count: Int) -> [MatrixSlot] {
        switch count {
        case ...3: [topRight, bottomLeft, right]
        case 4: [topLeft, topRight, right, bottomLeft]
        case 5: [topRight, left, right, bottomLeft, bottom]
        default: [topLeft, topRight, left, right, bottomLeft, bottom]
        }
    }

    /// Gives the longest words the largest places.
    /// ponytail: shows six words at most, which is the largest family there is.
    static func places(for words: [Word]) -> [(word: Word, slot: MatrixSlot)] {
        let slots = slots(count: words.count).sorted { $0.diameter > $1.diameter }
        return Array(zip(words.sorted { $0.text.count > $1.text.count }, slots)).map { (word: $0, slot: $1) }
    }

    func center(in size: CGSize) -> CGPoint {
        CGPoint(x: size.width * (0.5 + x), y: size.height / 2 + size.width * y)
    }
}
