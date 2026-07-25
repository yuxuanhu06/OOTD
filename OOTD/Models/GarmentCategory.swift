import SwiftUI

/// The closet rows, in the order they appear on the wardrobe page.
enum GarmentCategory: String, CaseIterable, Identifiable, Codable, Hashable {
    case shirts
    case shortSleeve
    case pulloverHoodie
    case zipHoodie
    case pants
    case accessories

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .shirts: return "Shirts"
        case .shortSleeve: return "Short Sleeve"
        case .pulloverHoodie: return "Pullover Hoodie"
        case .zipHoodie: return "Zip Hoodie"
        case .pants: return "Pants"
        case .accessories: return "Accessories"
        }
    }

    var glyph: AnyShape {
        switch self {
        case .shirts: return AnyShape(ShirtGlyph())
        case .shortSleeve: return AnyShape(ShortSleeveGlyph())
        case .pulloverHoodie: return AnyShape(PulloverHoodieGlyph())
        case .zipHoodie: return AnyShape(ZipHoodieGlyph())
        case .pants: return AnyShape(PantsGlyph())
        case .accessories: return AnyShape(AccessoryGlyph())
        }
    }
}
