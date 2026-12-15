import Observation
import UIKit

/// A cutout waiting for the user to confirm its category. Nothing is stored
/// until they tap Add.
@MainActor
@Observable
final class GarmentReview: Identifiable {
    let id = UUID()
    var image: UIImage
    /// Vision's guess on the camera path. Nil when the photo came from a row's plus.
    let recognizedCategory: GarmentCategory?
    var category: GarmentCategory
    var notes = ""

    init(image: UIImage, recognizedCategory: GarmentCategory?, category: GarmentCategory) {
        self.image = image
        self.recognizedCategory = recognizedCategory
        self.category = category
    }
}

@MainActor
@Observable
final class WardrobeViewModel {
    private let store: ClosetStore
    private let processor: any GarmentProcessing

    /// Action sheet: take a photo or upload one. Both entry points use it.
    var isChoosingSource = false
    /// Camera sheet presentation.
    var isCapturing = false
    /// Photo library picker.
    var isPickingPhoto = false
    /// True while cutout (and, for the camera, recognition) is running.
    var isProcessing = false
    var processingMessage = "Cutting out your garment…"
    /// Camera path: the photo did not look like clothing.
    var showsNoClothingAlert = false
    /// Set after a successful cutout, before the garment is saved.
    var review: GarmentReview?
    /// The garment produced by the most recent confirmed add.
    private(set) var lastAddedGarment: Garment?
    /// The piece whose detail page is open.
    var selectedGarment: Garment?
    /// Bumped on every closet change so the list always redraws.
    private(set) var closetGeneration = 0

    /// Nil means the top-right camera, which classifies the photo.
    /// A category means the pink plus on that row, which skips classification.
    private var presetCategory: GarmentCategory?

    init(
        store: ClosetStore? = nil,
        processor: any GarmentProcessing = VisionGarmentProcessingService()
    ) {
        self.store = store ?? ClosetStore()
        self.processor = processor
    }

    /// Optional screenshot helpers. Set defaults key `OOTD_UI` to
    /// `seed` / `detail` / `review` before launch. No effect in normal use.
    func applyLaunchOverridesIfNeeded() {
        let defaults = UserDefaults.standard
        let mode = defaults.string(forKey: "OOTD_UI") ?? ""
        defaults.removeObject(forKey: "OOTD_UI")
        guard mode == "seed" || mode == "detail" || mode == "review" else { return }
        guard store.garments.isEmpty else { return }

        let cutout = UIImage(systemName: "figure.stand") ?? UIImage()
        let sample = Garment(
            category: .pants,
            image: cutout,
            notes: "Levi's 501, size 26, cold wash"
        )
        store.add(sample)
        noteClosetChange()

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            if mode == "detail" {
                selectedGarment = sample
            }
            if mode == "review" {
                let review = GarmentReview(
                    image: cutout,
                    recognizedCategory: .pants,
                    category: .pants
                )
                review.notes = "Brand, size…"
                self.review = review
            }
        }
    }

    var categories: [GarmentCategory] { GarmentCategory.allCases }

    func garments(in category: GarmentCategory) -> [Garment] {
        _ = closetGeneration
        return store.garments(in: category)
    }

    private func noteClosetChange() {
        closetGeneration += 1
    }

    /// Top-right button, camera. Classification runs.
    func takePhoto() {
        beginTakePhoto(preset: nil)
    }

    /// Top-right button, library. Classification runs.
    func uploadPhoto() {
        beginUpload(preset: nil)
    }

    /// Pink plus, camera. The row is the category.
    func takePhoto(preset category: GarmentCategory) {
        beginTakePhoto(preset: category)
    }

    /// Pink plus, library. The row is the category.
    func uploadPhoto(preset category: GarmentCategory) {
        beginUpload(preset: category)
    }

    private func beginTakePhoto(preset: GarmentCategory?) {
        presetCategory = preset
        presentSource { self.isCapturing = true }
    }

    private func beginUpload(preset: GarmentCategory?) {
        presetCategory = preset
        presentSource { self.isPickingPhoto = true }
    }

    func cancelCapture() {
        isCapturing = false
    }

    func retryNoClothingCapture() {
        showsNoClothingAlert = false
        presetCategory = nil
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            isChoosingSource = true
        }
    }

    /// Waits for the action sheet to finish dismissing before presenting a picker.
    private func presentSource(_ present: @escaping @MainActor () -> Void) {
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            present()
        }
    }

    /// Runs the photo, then either asks for another photo or opens the review sheet.
    /// The closet is unchanged until `confirmReview`.
    func handleCapturedImage(_ image: UIImage) async {
        guard !isProcessing else { return }
        isCapturing = false
        isProcessing = true
        let preset = presetCategory
        processingMessage = preset == nil
            ? "Looking for clothing…"
            : "Cutting out your garment…"

        if let preset {
            let cutout = await processor.cutOutGarment(in: image)
            isProcessing = false
            review = GarmentReview(image: cutout, recognizedCategory: nil, category: preset)
        } else if let found = await processor.recognizeGarment(in: image) {
            isProcessing = false
            review = GarmentReview(
                image: found.cutoutImage,
                recognizedCategory: found.category,
                category: found.category
            )
        } else {
            isProcessing = false
            showsNoClothingAlert = true
        }
    }

    func confirmReview() {
        guard let review else { return }
        let garment = Garment(category: review.category, image: review.image, notes: review.notes)
        store.add(garment)
        noteClosetChange()
        lastAddedGarment = garment
        self.review = nil
    }

    func cancelReview() {
        review = nil
    }

    func openDetail(for garment: Garment) {
        selectedGarment = store.garment(withID: garment.id) ?? garment
    }

    func saveDetail(_ garment: Garment) {
        store.update(garment)
        noteClosetChange()
        selectedGarment = nil
    }

    func deleteGarment(_ garment: Garment) {
        store.remove(garment)
        noteClosetChange()
        selectedGarment = nil
    }

    func closeDetail() {
        selectedGarment = nil
    }
}
