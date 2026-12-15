import UIKit

/// Turns a raw photo into a closet-ready cutout, and on the camera path also
/// guesses a category.
///
/// `recognizeGarment` is the top-right camera. It returns nil when the photo
/// does not look like clothing, so the closet can ask for another photo
/// instead of filing the picture under Accessories.
///
/// `cutOutGarment` is the pink plus on a row. It only removes the background.
/// The row the plus belongs to is the category, and this method does not guess.
protocol GarmentProcessing {
    func recognizeGarment(in image: UIImage) async -> (cutoutImage: UIImage, category: GarmentCategory)?
    func cutOutGarment(in image: UIImage) async -> UIImage
}

/// Stand-in used by previews. Wide photos count as "no clothing" so the
/// camera-path alert can be exercised without the on-device classifier.
struct MockGarmentProcessingService: GarmentProcessing {
    var latency: Duration = .milliseconds(400)

    func recognizeGarment(in image: UIImage) async -> (cutoutImage: UIImage, category: GarmentCategory)? {
        try? await Task.sleep(for: latency)
        let ratio = image.size.width / max(image.size.height, 1)
        guard ratio < 1.45 else { return nil }
        return (Self.makeCutout(from: image), Self.recognizeCategory(for: image))
    }

    func cutOutGarment(in image: UIImage) async -> UIImage {
        try? await Task.sleep(for: latency)
        return Self.makeCutout(from: image)
    }

    private static func makeCutout(from image: UIImage) -> UIImage {
        let side = max(image.size.width, image.size.height)
        guard side > 0 else { return image }

        let canvas = CGSize(width: side, height: side)
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = false
        format.scale = image.scale

        return UIGraphicsImageRenderer(size: canvas, format: format).image { _ in
            let bounds = CGRect(origin: .zero, size: canvas).insetBy(dx: side * 0.06, dy: side * 0.06)
            UIBezierPath(roundedRect: bounds, cornerRadius: side * 0.18).addClip()
            let drawRect = CGRect(
                x: (side - image.size.width) / 2,
                y: (side - image.size.height) / 2,
                width: image.size.width,
                height: image.size.height
            )
            image.draw(in: drawRect)
        }
    }

    private static func recognizeCategory(for image: UIImage) -> GarmentCategory {
        let ratio = image.size.height / max(image.size.width, 1)
        switch ratio {
        case ..<0.85: return .accessories
        case ..<1.0: return .shorts
        case ..<1.15: return .shortSleeve
        case ..<1.3: return .longSleeve
        case ..<1.45: return .pulloverHoodie
        case ..<1.6: return .zipHoodie
        case ..<1.8: return .skirt
        case ..<2.05: return .dress
        default: return .pants
        }
    }
}
