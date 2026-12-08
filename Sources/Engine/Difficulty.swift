import Foundation

/// Level difficulty — controls how many pieces are lifted into the player's tray.
public enum Difficulty: Int, CaseIterable, Sendable, Hashable, Identifiable {
    case easy
    case medium
    case hard
    case expert

    public var id: Int { rawValue }

    /// Russian UI title.
    public var title: String {
        switch self {
        case .easy: return "Разминка"
        case .medium: return "Классика"
        case .hard: return "Мастер"
        case .expert: return "Гений"
        }
    }

    /// Inclusive range of pieces removed from the solved board into the tray.
    public var removedPieceRange: ClosedRange<Int> {
        switch self {
        case .easy: return 3...4
        case .medium: return 5...6
        case .hard: return 7...8
        case .expert: return 9...10
        }
    }

    public var systemImageName: String {
        switch self {
        case .easy: return "leaf"
        case .medium: return "square.grid.2x2"
        case .hard: return "flame"
        case .expert: return "brain.head.profile"
        }
    }
}
