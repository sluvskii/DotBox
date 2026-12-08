import Foundation

/// Identity of one of the 12 puzzle pieces, in specification order.
public enum PieceID: Int, CaseIterable, Sendable, Hashable {
    case v3
    case i4
    case o4
    case l4
    case l5
    case p5
    case n5
    case u5
    case v5
    case w5
    case y5
    case x5

    /// Short catalog name, e.g. `"L5"`.
    public var displayName: String {
        switch self {
        case .v3: return "V3"
        case .i4: return "I4"
        case .o4: return "O4"
        case .l4: return "L4"
        case .l5: return "L5"
        case .p5: return "P5"
        case .n5: return "N5"
        case .u5: return "U5"
        case .v5: return "V5"
        case .w5: return "W5"
        case .y5: return "Y5"
        case .x5: return "X5"
        }
    }
}

/// Immutable definition of a puzzle piece: base cells + brand color.
public struct PieceDefinition: Sendable, Hashable {
    public let id: PieceID
    public let baseCells: [GridCell]
    /// Hex color from the specification, e.g. `"#7C4DFF"`.
    public let colorHex: String
    /// sRGB components in `0...1` derived from `colorHex`.
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(id: PieceID, baseCells: [GridCell], colorHex: String) {
        self.id = id
        self.baseCells = baseCells
        self.colorHex = colorHex
        let rgb = PieceDefinition.parseHex(colorHex)
        self.red = rgb.0
        self.green = rgb.1
        self.blue = rgb.2
    }

    public var cellCount: Int { baseCells.count }

    /// Short catalog name of the piece, e.g. `"L5"`.
    public var displayName: String { id.displayName }

    static func parseHex(_ hex: String) -> (Double, Double, Double) {
        var h = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6, let value = UInt32(h, radix: 16) else {
            return (1, 1, 1)
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return (r, g, b)
    }
}

/// The fixed catalog of 12 pieces. Total cells = 55 = 5 × 11.
public enum PieceCatalog {
    public static let boardWidth = 5
    public static let boardHeight = 11
    public static let totalCells = 55

    public static let all: [PieceDefinition] = [
        PieceDefinition(id: .v3, baseCells: [GridCell(x: 0, y: 0), GridCell(x: 1, y: 0), GridCell(x: 0, y: 1)], colorHex: "#F5F5F7"),
        PieceDefinition(id: .i4, baseCells: [GridCell(x: 0, y: 0), GridCell(x: 1, y: 0), GridCell(x: 2, y: 0), GridCell(x: 3, y: 0)], colorHex: "#7C4DFF"),
        PieceDefinition(id: .o4, baseCells: [GridCell(x: 0, y: 0), GridCell(x: 1, y: 0), GridCell(x: 0, y: 1), GridCell(x: 1, y: 1)], colorHex: "#4CE0B3"),
        PieceDefinition(id: .l4, baseCells: [GridCell(x: 0, y: 0), GridCell(x: 1, y: 0), GridCell(x: 2, y: 0), GridCell(x: 0, y: 1)], colorHex: "#FF8A2B"),
        PieceDefinition(id: .l5, baseCells: [GridCell(x: 0, y: 0), GridCell(x: 1, y: 0), GridCell(x: 2, y: 0), GridCell(x: 3, y: 0), GridCell(x: 0, y: 1)], colorHex: "#2979FF"),
        PieceDefinition(id: .p5, baseCells: [GridCell(x: 0, y: 0), GridCell(x: 1, y: 0), GridCell(x: 2, y: 0), GridCell(x: 0, y: 1), GridCell(x: 1, y: 1)], colorHex: "#7ED957"),
        PieceDefinition(id: .n5, baseCells: [GridCell(x: 0, y: 0), GridCell(x: 1, y: 0), GridCell(x: 1, y: 1), GridCell(x: 2, y: 1), GridCell(x: 3, y: 1)], colorHex: "#FF4F9A"),
        PieceDefinition(id: .u5, baseCells: [GridCell(x: 0, y: 0), GridCell(x: 2, y: 0), GridCell(x: 0, y: 1), GridCell(x: 1, y: 1), GridCell(x: 2, y: 1)], colorHex: "#FFD43B"),
        PieceDefinition(id: .v5, baseCells: [GridCell(x: 0, y: 0), GridCell(x: 1, y: 0), GridCell(x: 2, y: 0), GridCell(x: 0, y: 1), GridCell(x: 0, y: 2)], colorHex: "#38C6FF"),
        PieceDefinition(id: .w5, baseCells: [GridCell(x: 0, y: 0), GridCell(x: 1, y: 0), GridCell(x: 1, y: 1), GridCell(x: 2, y: 1), GridCell(x: 2, y: 2)], colorHex: "#D938FF"),
        PieceDefinition(id: .y5, baseCells: [GridCell(x: 0, y: 0), GridCell(x: 1, y: 0), GridCell(x: 2, y: 0), GridCell(x: 3, y: 0), GridCell(x: 1, y: 1)], colorHex: "#FF4757"),
        PieceDefinition(id: .x5, baseCells: [GridCell(x: 1, y: 0), GridCell(x: 0, y: 1), GridCell(x: 1, y: 1), GridCell(x: 2, y: 1), GridCell(x: 1, y: 2)], colorHex: "#B8C1CC"),
    ]

    public static func definition(for id: PieceID) -> PieceDefinition {
        // `all` is ordered by rawValue, so index lookup is exact.
        all[id.rawValue]
    }

    public static var totalCellCount: Int {
        all.reduce(0) { $0 + $1.cellCount }
    }
}
