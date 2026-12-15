import SwiftUI

/// Single source of truth for the OOTD pink-and-white look.
enum Theme {
    // MARK: Palette

    /// Primary deep pink used for every piece of line art and typography accent.
    static let primary = Color(hex: 0xED5A8B)
    /// Soft pink used behind the selected tab and other filled highlights.
    static let highlight = Color(hex: 0xFDE8EE)
    /// Deep pink at 15% opacity, for borders and translucent fills.
    static let translucentPrimary = Color(hex: 0xED5A8B, opacity: 0.15)
    /// Deep pink at 35% opacity, for placeholder artwork.
    static let mutedPrimary = Color(hex: 0xED5A8B, opacity: 0.35)
    /// The pink used by the repeating heart wallpaper on the closet page.
    static let heart = Color(hex: 0xFDE8EE)
    static let background = Color.white
    static let hairline = Color.black.opacity(0.08)

    // MARK: Metrics

    enum Metrics {
        static let tabBarHeight: CGFloat = 49
        static let tabIconSize: CGFloat = 26
        static let tabHighlightWidth: CGFloat = 74
        static let tabHighlightHeight: CGFloat = 40

        static let categoryColumnWidth: CGFloat = 96
        static let categoryIconSize: CGFloat = 34

        static let thumbnailWidth: CGFloat = 88
        static let thumbnailHeight: CGFloat = 110
        static let thumbnailSpacing: CGFloat = 12
        static let thumbnailCornerRadius: CGFloat = 14

        static let rowVerticalPadding: CGFloat = 14
        static let screenHorizontalPadding: CGFloat = 16

        static let lineArtWidth: CGFloat = 2
        static let boldLineArtWidth: CGFloat = 2.4
        static let dividerThickness: CGFloat = 2

        /// Height of one closet row: a thumbnail plus its breathing room.
        static var rowHeight: CGFloat { thumbnailHeight + rowVerticalPadding * 2 }
    }

    // MARK: Strokes

    static let lineArtStroke = StrokeStyle(
        lineWidth: Metrics.lineArtWidth,
        lineCap: .round,
        lineJoin: .round
    )

    static let boldLineArtStroke = StrokeStyle(
        lineWidth: Metrics.boldLineArtWidth,
        lineCap: .round,
        lineJoin: .round
    )

    static let dashedDividerStroke = StrokeStyle(
        lineWidth: Metrics.dividerThickness,
        lineCap: .round,
        dash: [5, 4]
    )

    // MARK: Motion

    static let tabSelection = Animation.spring(response: 0.35, dampingFraction: 0.82)
}
