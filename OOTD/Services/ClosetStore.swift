import Foundation
import Observation

/// Every read and write of closet data goes through this type.
///
/// Contents live in memory and are cleared when the app quits. When we add
/// saving later, keep every read and write in this type.
@MainActor
@Observable
final class ClosetStore {
    private(set) var garments: [Garment]

    init(garments: [Garment] = []) {
        self.garments = garments
    }

    func garments(in category: GarmentCategory) -> [Garment] {
        garments
            .filter { $0.category == category }
            .sorted { $0.createdAt < $1.createdAt }
    }

    func garment(withID id: UUID) -> Garment? {
        garments.first { $0.id == id }
    }

    func add(_ garment: Garment) {
        garments.append(garment)
    }

    /// Replaces the stored garment with the same id. Changing `category`
    /// moves it to that row.
    func update(_ garment: Garment) {
        guard let index = garments.firstIndex(where: { $0.id == garment.id }) else { return }
        garments[index] = garment
    }

    func remove(_ garment: Garment) {
        garments.removeAll { $0.id == garment.id }
    }
}
