import UIKit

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

    init(
        id: UUID = UUID(),
        category: GarmentCategory,
        image: UIImage? = nil,
        notes: String = "",
        createdAt: Date = .now
    ) {
        self.id = id
        self.category = category
        self.image = image
        self.notes = notes
        self.createdAt = createdAt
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
