import SwiftUI

enum OOTDTab: String, CaseIterable, Identifiable, Hashable {
    case wardrobe
    case styling

    var id: String { rawValue }

    var glyph: AnyShape {
        switch self {
        case .wardrobe: return AnyShape(ClosetGlyph())
        case .styling: return AnyShape(WomensTopGlyph())
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .wardrobe: return "Closet"
        case .styling: return "Styling"
        }
    }
}
