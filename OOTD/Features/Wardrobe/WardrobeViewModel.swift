import Observation
import UIKit

@MainActor
@Observable
final class WardrobeViewModel {
    private let store: any GarmentStoring
    private let processor: any GarmentProcessing

    /// Camera sheet presentation.
    var isCapturing = false
    /// Photo library fallback presentation, used when no camera is available.
    var isPickingPhoto = false
    /// True while the (mock) segmentation and recognition pipeline is running.
    var isProcessing = false
    /// The garment produced by the most recent capture, kept so the UI can
    /// call it out once the cutout comes back.
    private(set) var lastAddedGarment: Garment?

    init(
        store: (any GarmentStoring)? = nil,
        processor: any GarmentProcessing = MockGarmentProcessingService()
    ) {
        self.store = store ?? InMemoryGarmentStore()
        self.processor = processor
    }

    var categories: [GarmentCategory] { GarmentCategory.allCases }

    func garments(in category: GarmentCategory) -> [Garment] {
        store.garments(in: category)
    }

    /// Camera when the device has one, photo library otherwise.
    func startCapture() {
        if CameraAvailability.isCameraAvailable {
            isCapturing = true
        } else {
            isPickingPhoto = true
        }
    }

    func cancelCapture() {
        isCapturing = false
    }

    /// Runs the captured photo through segmentation + recognition and files the
    /// resulting cutout under the recognised category.
    func handleCapturedImage(_ image: UIImage) async {
        isCapturing = false
        isProcessing = true
        defer { isProcessing = false }

        let result = await processor.processGarmentImage(image)
        let garment = Garment(category: result.category, image: result.cutoutImage)
        store.add(garment)
        lastAddedGarment = garment
    }
}
