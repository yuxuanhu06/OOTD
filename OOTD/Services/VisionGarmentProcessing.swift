import CoreImage
import UIKit
import Vision

/// Category check and the transparent cutout both use Vision. The cutout is the
/// foreground-instance mask, which separates a garment from a wrinkled surface
/// instead of matching one backdrop color.
struct VisionGarmentProcessingService: GarmentProcessing {
    func recognizeGarment(in image: UIImage) async -> (cutoutImage: UIImage, category: GarmentCategory)? {
        let prepared = ImagePrep.prepared(image)
        return await ImagePrep.offMain {
            guard let category = ClothingClassifier.category(of: prepared) else { return nil }
            let cutout = ForegroundCutout.cutOut(prepared) ?? prepared
            return (cutout, category)
        }
    }

    func cutOutGarment(in image: UIImage) async -> UIImage {
        let prepared = ImagePrep.prepared(image)
        return await ImagePrep.offMain {
            ForegroundCutout.cutOut(prepared) ?? prepared
        }
    }
}

private enum ImagePrep {
    static func prepared(_ image: UIImage) -> UIImage {
        downscaled(normalized(image), maxSide: 1280)
    }

    static func offMain<T>(_ work: @escaping () -> T) async -> T {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: work())
            }
        }
    }

    private static func normalized(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }

    private static func downscaled(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        guard longest > maxSide, longest > 0 else { return image }
        let scale = maxSide / longest
        let size = CGSize(
            width: (image.size.width * scale).rounded(.down),
            height: (image.size.height * scale).rounded(.down)
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

/// Maps Vision's image labels onto closet rows, and rejects scenery.
enum ClothingClassifier {
    static func category(of image: UIImage) -> GarmentCategory? {
        guard let cgImage = image.cgImage else { return nil }
        let request = VNClassifyImageRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        guard (try? handler.perform([request])) != nil else { return nil }
        let ranked = (request.results ?? []).sorted { $0.confidence > $1.confidence }
        guard let top = ranked.first else { return nil }

        let hits: [(category: GarmentCategory, confidence: VNConfidence, rank: Int)] = ranked.enumerated().compactMap { index, observation in
            guard let category = ClothingLabelMap.category(for: observation.identifier) else { return nil }
            return (category, observation.confidence, index)
        }
        guard let best = hits.max(by: { $0.confidence < $1.confidence }) else { return nil }

        if best.confidence >= 0.25 {
            return best.category
        }
        if ClothingLabelMap.isScenery(top.identifier), top.confidence >= 0.10 {
            return nil
        }
        if best.confidence >= 0.10, best.rank < 8 {
            return best.category
        }
        return nil
    }
}

enum ClothingLabelMap {
    static func category(for identifier: String) -> GarmentCategory? {
        let key = normalize(identifier)
        if blocked.contains(key) { return nil }
        if let exact = categories[key] { return exact }
        for part in key.split(separator: "_") {
            let token = String(part)
            if let category = categories[token], token.count > 3 {
                return category
            }
        }
        return nil
    }

    static func isScenery(_ identifier: String) -> Bool {
        let key = normalize(identifier)
        if scenery.contains(key) { return true }
        let parts = Set(key.split(separator: "_").map(String.init))
        return !parts.isDisjoint(with: scenery)
    }

    private static func normalize(_ identifier: String) -> String {
        identifier
            .lowercased()
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
    }

    private static let blocked: Set<String> = [
        "bottle_cap", "lens_cap", "hubcap", "seat_belt", "safety_belt", "suitcase", "bulletproof_vest"
    ]

    private static let scenery: Set<String> = [
        "alp", "valley", "volcano", "promontory", "cliff", "seashore", "lakeside", "lakeshore",
        "sandbar", "geyser", "breakwater", "beach", "ocean", "lake", "mountain", "forest",
        "sky", "desert", "glacier", "canyon", "waterfall", "island", "reef", "coral",
        "coastline", "snowfield", "horizon", "river", "sea", "landscape", "woodland", "sunset"
    ]

    private static let categories: [String: GarmentCategory] = [
        "abaya": .dress,
        "academic_gown": .dress,
        "apron": .accessories,
        "backpack": .accessories,
        "bag": .accessories,
        "baseball_cap": .accessories,
        "bathing_cap": .accessories,
        "beanie": .accessories,
        "belt": .accessories,
        "beret": .accessories,
        "bikini": .accessories,
        "blazer": .longSleeve,
        "blouse": .shortSleeve,
        "bonnet": .accessories,
        "boot": .accessories,
        "boots": .accessories,
        "bow_tie": .accessories,
        "bowtie": .accessories,
        "brassiere": .accessories,
        "cap": .accessories,
        "cardigan": .longSleeve,
        "chinos": .pants,
        "cloak": .longSleeve,
        "coat": .zipHoodie,
        "cowboy_boot": .accessories,
        "cowboy_hat": .accessories,
        "dress": .dress,
        "feather_boa": .accessories,
        "fur_coat": .zipHoodie,
        "glove": .accessories,
        "gown": .dress,
        "handbag": .accessories,
        "hat": .accessories,
        "hoodie": .pulloverHoodie,
        "hoody": .pulloverHoodie,
        "hoopskirt": .skirt,
        "jacket": .zipHoodie,
        "jean": .pants,
        "jeans": .pants,
        "jersey": .shortSleeve,
        "kimono": .dress,
        "lab_coat": .longSleeve,
        "leggings": .pants,
        "loafer": .accessories,
        "maillot": .dress,
        "military_uniform": .longSleeve,
        "miniskirt": .skirt,
        "mitten": .accessories,
        "muffler": .accessories,
        "necklace": .accessories,
        "neckerchief": .accessories,
        "overskirt": .skirt,
        "pajama": .longSleeve,
        "pants": .pants,
        "poncho": .pulloverHoodie,
        "pullover": .pulloverHoodie,
        "purse": .accessories,
        "running_shoe": .accessories,
        "sandal": .accessories,
        "sarong": .skirt,
        "scarf": .accessories,
        "shawl": .accessories,
        "shirt": .shortSleeve,
        "shorts": .shorts,
        "ski_mask": .accessories,
        "skirt": .skirt,
        "slacks": .pants,
        "sneaker": .accessories,
        "sneakers": .accessories,
        "sock": .accessories,
        "sombrero": .accessories,
        "stole": .accessories,
        "suit": .longSleeve,
        "sundress": .dress,
        "sunglasses": .accessories,
        "sweater": .longSleeve,
        "sweatshirt": .pulloverHoodie,
        "swimming_trunks": .shorts,
        "t_shirt": .shortSleeve,
        "tank_top": .shortSleeve,
        "tee_shirt": .shortSleeve,
        "tote_bag": .accessories,
        "trench_coat": .zipHoodie,
        "trousers": .pants,
        "vest": .accessories,
        "vestment": .dress,
        "waistcoat": .accessories,
        "wallet": .accessories,
        "wig": .accessories,
        "windsor_tie": .accessories,
        "wool": .accessories,
        "zip_hoodie": .zipHoodie
    ]
}

/// Subject mask from Vision, then cropped to the opaque pixels.
private enum ForegroundCutout {
    private static let context = CIContext(options: nil)

    static func cutOut(_ image: UIImage) -> UIImage? {
        guard let cgImage = image.cgImage else { return nil }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        do {
            try handler.perform([request])
            guard let result = request.results?.first, !result.allInstances.isEmpty else { return nil }
            let mask = try result.generateScaledMaskForImage(forInstances: result.allInstances, from: handler)
            guard let cutout = apply(mask: mask, to: cgImage) else { return nil }
            return straighten(cropToContent(cutout))
        } catch {
            return nil
        }
    }

    /// Rotate the cutout so the long axis of the opaque pixels stands upright.
    /// Flat-lays that were shot on a slant (jeans on a bed, etc.) come out
    /// vertical without asking the user to crop again.
    private static func straighten(_ image: UIImage) -> UIImage {
        guard let cgImage = image.cgImage,
              let data = cgImage.dataProvider?.data,
              let bytes = CFDataGetBytePtr(data) else { return image }

        let width = cgImage.width
        let height = cgImage.height
        let bytesPerRow = cgImage.bytesPerRow
        let bytesPerPixel = max(cgImage.bitsPerPixel / 8, 1)
        guard width > 8, height > 8, bytesPerRow >= width * bytesPerPixel else { return image }

        let alphaOffset: Int
        switch cgImage.alphaInfo {
        case .premultipliedLast, .last, .noneSkipLast:
            alphaOffset = bytesPerPixel - 1
        case .premultipliedFirst, .first, .noneSkipFirst:
            alphaOffset = 0
        default:
            return image
        }
        guard alphaOffset < bytesPerPixel else { return image }

        var sumX = 0.0
        var sumY = 0.0
        var count = 0.0
        let step = max(1, min(width, height) / 180)
        for y in stride(from: 0, to: height, by: step) {
            let row = bytes.advanced(by: y * bytesPerRow)
            for x in stride(from: 0, to: width, by: step) {
                guard row[x * bytesPerPixel + alphaOffset] > 16 else { continue }
                sumX += Double(x)
                sumY += Double(y)
                count += 1
            }
        }
        guard count > 40 else { return image }

        let meanX = sumX / count
        let meanY = sumY / count
        var xx = 0.0
        var yy = 0.0
        var xy = 0.0
        for y in stride(from: 0, to: height, by: step) {
            let row = bytes.advanced(by: y * bytesPerRow)
            for x in stride(from: 0, to: width, by: step) {
                guard row[x * bytesPerPixel + alphaOffset] > 16 else { continue }
                let dx = Double(x) - meanX
                let dy = Double(y) - meanY
                xx += dx * dx
                yy += dy * dy
                xy += dx * dy
            }
        }

        // Angle of the major axis. Skip near-square shapes and tiny tilts.
        let angle = 0.5 * atan2(2 * xy, xx - yy)
        let degrees = abs(angle * 180 / .pi)
        guard degrees >= 4, degrees <= 86 else { return image }

        let elongated = max(xx, yy) > min(xx, yy) * 1.25
        guard elongated else { return image }

        // Rotate so the long axis is vertical (π/2 from the major-axis angle).
        let target = angle - (.pi / 2)
        var turn = target
        while turn > .pi / 2 { turn -= .pi }
        while turn < -.pi / 2 { turn += .pi }
        if abs(turn) < 4 * .pi / 180 { return image }

        return rotate(image, byRadians: -turn) ?? image
    }

    private static func rotate(_ image: UIImage, byRadians radians: CGFloat) -> UIImage? {
        let size = image.size
        let transform = CGAffineTransform(rotationAngle: radians)
        let bounds = CGRect(origin: .zero, size: size).applying(transform)
        let canvas = CGSize(width: abs(bounds.width), height: abs(bounds.height))
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        format.opaque = false
        let rotated = UIGraphicsImageRenderer(size: canvas, format: format).image { ctx in
            ctx.cgContext.translateBy(x: canvas.width / 2, y: canvas.height / 2)
            ctx.cgContext.rotate(by: radians)
            image.draw(in: CGRect(
                x: -size.width / 2,
                y: -size.height / 2,
                width: size.width,
                height: size.height
            ))
        }
        return cropToContent(rotated)
    }

    private static func apply(mask: CVPixelBuffer, to cgImage: CGImage) -> UIImage? {
        let original = CIImage(cgImage: cgImage)
        var maskImage = CIImage(cvPixelBuffer: mask)
        let scaleX = original.extent.width / max(maskImage.extent.width, 1)
        let scaleY = original.extent.height / max(maskImage.extent.height, 1)
        maskImage = maskImage.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        let clear = CIImage(color: .clear).cropped(to: original.extent)
        let blended = original.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: clear,
            kCIInputMaskImageKey: maskImage.cropped(to: original.extent)
        ])
        guard let output = context.createCGImage(blended, from: original.extent) else { return nil }
        return UIImage(cgImage: output, scale: 1, orientation: .up)
    }

    private static func cropToContent(_ image: UIImage) -> UIImage {
        guard let cgImage = image.cgImage,
              let data = cgImage.dataProvider?.data,
              let bytes = CFDataGetBytePtr(data) else { return image }

        let width = cgImage.width
        let height = cgImage.height
        let bytesPerRow = cgImage.bytesPerRow
        let bytesPerPixel = max(cgImage.bitsPerPixel / 8, 1)
        guard width > 0, height > 0, bytesPerRow >= width * bytesPerPixel else { return image }
        let alphaOffset: Int
        switch cgImage.alphaInfo {
        case .premultipliedLast, .last, .noneSkipLast:
            alphaOffset = bytesPerPixel - 1
        case .premultipliedFirst, .first, .noneSkipFirst:
            alphaOffset = 0
        default:
            return image
        }
        guard alphaOffset < bytesPerPixel else { return image }

        var minX = width
        var minY = height
        var maxX = 0
        var maxY = 0
        var opaque = 0
        for y in 0..<height {
            let row = bytes.advanced(by: y * bytesPerRow)
            for x in 0..<width {
                let alpha = row[x * bytesPerPixel + alphaOffset]
                guard alpha > 16 else { continue }
                opaque += 1
                if x < minX { minX = x }
                if y < minY { minY = y }
                if x > maxX { maxX = x }
                if y > maxY { maxY = y }
            }
        }
        let total = width * height
        guard total > 0, opaque * 100 / total >= 1, maxX > minX, maxY > minY else { return image }

        let padX = max(8, (maxX - minX) / 25)
        let padY = max(8, (maxY - minY) / 25)
        let originX = max(0, minX - padX)
        let originY = max(0, minY - padY)
        let crop = CGRect(
            x: originX,
            y: originY,
            width: min(width, maxX + padX + 1) - originX,
            height: min(height, maxY + padY + 1) - originY
        )
        guard let cropped = cgImage.cropping(to: crop) else { return image }
        return UIImage(cgImage: cropped, scale: image.scale, orientation: .up)
    }
}
