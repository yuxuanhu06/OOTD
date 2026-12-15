import SwiftUI

/// The closet rows, in the order they appear on the wardrobe page.
enum GarmentCategory: String, CaseIterable, Identifiable, Codable, Hashable {
    case shortSleeve
    case longSleeve
    case pulloverHoodie
    case zipHoodie
    case pants
    case shorts
    case skirt
    case dress
    case accessories

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .shortSleeve: return "Short Sleeve"
        case .longSleeve: return "Long Sleeve"
        case .pulloverHoodie: return "Pullover Hoodie"
        case .zipHoodie: return "Zip Hoodie"
        case .pants: return "Pants"
        case .shorts: return "Shorts"
        case .skirt: return "Skirt"
        case .dress: return "Dress"
        case .accessories: return "Accessories"
        }
    }

    var glyph: AnyShape {
        switch self {
        case .shortSleeve: return AnyShape(ShortSleeveGlyph())
        case .longSleeve: return AnyShape(LongSleeveGlyph())
        case .pulloverHoodie: return AnyShape(PulloverHoodieGlyph())
        case .zipHoodie: return AnyShape(ZipHoodieGlyph())
        case .pants: return AnyShape(PantsGlyph())
        case .shorts: return AnyShape(ShortsGlyph())
        case .skirt: return AnyShape(SkirtGlyph())
        case .dress: return AnyShape(DressGlyph())
        case .accessories: return AnyShape(AccessoryGlyph())
        }
    }
}
