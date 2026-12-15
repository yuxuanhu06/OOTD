import UIKit

enum AccessoryType: String, Hashable {
    case hat
    case footwear
    case bag
    case jewelry
    case other
}

/// One item hanging in the closet.
///
/// `image` is the background-removed cutout confirmed on the add page.
/// It is optional so seeded samples and future placeholder states can render
/// the category glyph instead of a photo.
struct Garment: Identifiable {
    let id: UUID
    var category: GarmentCategory
    var image: UIImage?
    var notes: String
    var createdAt: Date
    /// Reserved for hat / footwear / bag / jewelry. Closet items stay `other` until a picker exists.
    var accessoryType: AccessoryType

    init(
        id: UUID = UUID(),
        category: GarmentCategory,
        image: UIImage? = nil,
        notes: String = "",
        createdAt: Date = .now,
        accessoryType: AccessoryType = .other
    ) {
        self.id = id
        self.category = category
        self.image = image
        self.notes = notes
        self.createdAt = createdAt
        self.accessoryType = accessoryType
    }
}

extension Garment: Hashable {
    static func == (lhs: Garment, rhs: Garment) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
