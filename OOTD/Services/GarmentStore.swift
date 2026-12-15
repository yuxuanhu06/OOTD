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

    init(garments: [Garment] = []) {
        self.garments = garments
    }

    func garments(in category: GarmentCategory) -> [Garment] {
        self.garments
            .filter { $0.category == category }
            .sorted { $0.createdAt < $1.createdAt }
    }

    func add(_ garment: Garment) {
        garments.append(garment)
    }

    func remove(_ garment: Garment) {
        garments.removeAll { $0.id == garment.id }
    }
}
