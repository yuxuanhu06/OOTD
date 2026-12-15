import UIKit

/// Turns a raw camera frame into a closet-ready cutout plus a recognised category.
///
/// This is the seam where a real pipeline plugs in: Vision's
/// `VNGenerateForegroundInstanceMaskRequest` for segmentation and a Core ML
/// classifier (or a server call) for the category.
protocol GarmentProcessing {
    func processGarmentImage(_ image: UIImage) async -> (cutoutImage: UIImage, category: GarmentCategory)
}

/// Stand-in implementation used until the real AI pipeline lands.
///
/// It fakes segmentation by re-drawing the photo onto a transparent square and
/// clipping it to a rounded silhouette, and fakes recognition with an aspect
/// ratio heuristic. Both steps are deterministic so previews stay stable.
struct MockGarmentProcessingService: GarmentProcessing {
    /// Simulated round trip so callers exercise their loading states.
    var latency: Duration = .milliseconds(900)

    func processGarmentImage(_ image: UIImage) async -> (cutoutImage: UIImage, category: GarmentCategory) {
        try? await Task.sleep(for: latency)
        return (Self.makeCutout(from: image), Self.recognizeCategory(for: image))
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
