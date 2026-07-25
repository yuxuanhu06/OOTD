import Foundation
import Observation

/// Read/write access to the closet. Backed by memory today; a SwiftData or
/// file-backed implementation can adopt this protocol without touching the UI.
@MainActor
protocol GarmentStoring: AnyObject {
    var garments: [Garment] { get }
    func garments(in category: GarmentCategory) -> [Garment]
    func add(_ garment: Garment)
    func remove(_ garment: Garment)
}

@MainActor
@Observable
final class InMemoryGarmentStore: GarmentStoring {
    private(set) var garments: [Garment]

    init(garments: [Garment]? = nil) {
        self.garments = garments ?? Self.makeSampleCloset()
    }

    func garments(in category: GarmentCategory) -> [Garment] {
        self.garments
            .filter { $0.category == category }
            .sorted { $0.createdAt > $1.createdAt }
    }

    func add(_ garment: Garment) {
        garments.insert(garment, at: 0)
    }

    func remove(_ garment: Garment) {
        garments.removeAll { $0.id == garment.id }
    }
}

extension InMemoryGarmentStore {
    /// Placeholder closet so the layout has something to show before the first
    /// photo is captured. Items have no image, so thumbnails fall back to the
    /// category glyph.
    ///
    /// `nonisolated` so it can seed the store from default initializers without
    /// hopping onto the main actor first.
    nonisolated static func makeSampleCloset() -> [Garment] {
        let counts: [GarmentCategory: Int] = [
            .shirts: 5,
            .shortSleeve: 4,
            .pulloverHoodie: 3,
            .zipHoodie: 2,
            .pants: 6,
            .accessories: 4
        ]

        let now = Date.now
        var offset: TimeInterval = 0

        return GarmentCategory.allCases.flatMap { category -> [Garment] in
            (0..<(counts[category] ?? 0)).map { _ in
                offset -= 60
                return Garment(category: category, createdAt: now.addingTimeInterval(offset))
            }
        }
    }
}
