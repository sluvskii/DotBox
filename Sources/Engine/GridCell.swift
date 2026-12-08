import Foundation

/// A single cell on the 5×11 board.
/// `x` ranges over `0..<5` (columns, left → right),
/// `y` ranges over `0..<11` (rows, bottom → top).
public struct GridCell: Hashable, Sendable, CustomStringConvertible {
    public let x: Int
    public let y: Int

    public init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }

    public var description: String { "(\(x),\(y))" }

    public func shifted(by offset: GridCell) -> GridCell {
        GridCell(x: x + offset.x, y: y + offset.y)
    }

    public static func + (lhs: GridCell, rhs: GridCell) -> GridCell {
        GridCell(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }
}
