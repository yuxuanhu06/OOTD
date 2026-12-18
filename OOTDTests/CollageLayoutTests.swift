import UIKit
import XCTest
@testable import OOTD

final class CollageLayoutTests: XCTestCase {
    private var file: CollageLayoutFile!

    override func setUpWithError() throws {
        let url = try Self.resourceURL("collage_layouts")
        file = try CollageLayoutLoader.load(from: Data(contentsOf: url))
    }

    func testCanvasKeepsAspectAndStaysInsideTheInset() {
        let samples = [
            CGSize(width: 330, height: 420),
            CGSize(width: 330, height: 300),
            CGSize(width: 290, height: 380)
        ]
        for card in samples {
            let canvas = CollageCanvas.make(
                cardSize: card,
                inset: file.cardInset,
                widthOverHeight: file.canvasWidthOverHeight
            )
            XCTAssertEqual(
                canvas.size.width / canvas.size.height,
                file.canvasWidthOverHeight,
                accuracy: 0.0001
            )
            let available = CGSize(
                width: card.width - file.cardInset * 2,
                height: card.height - file.cardInset * 2
            )
            XCTAssertEqual(
                canvas.origin.x,
                file.cardInset + (available.width - canvas.size.width) / 2,
                accuracy: 0.01
            )
            XCTAssertEqual(
                canvas.origin.y,
                file.cardInset + (available.height - canvas.size.height) / 2,
                accuracy: 0.01
            )
            XCTAssertGreaterThanOrEqual(canvas.origin.x, file.cardInset - 0.01)
            XCTAssertGreaterThanOrEqual(canvas.origin.y, file.cardInset - 0.01)
            XCTAssertLessThanOrEqual(canvas.maxX, card.width - file.cardInset + 0.01)
            XCTAssertLessThanOrEqual(canvas.maxY, card.height - file.cardInset + 0.01)
            XCTAssertLessThanOrEqual(canvas.size.width, available.width + 0.01)
            XCTAssertLessThanOrEqual(canvas.size.height, available.height + 0.01)
        }
    }

    func testSlotFramesMatchTheConfiguredRatios() {
        let canvas = CollageCanvas.make(
            cardSize: CGSize(width: 330, height: 420),
            inset: file.cardInset,
            widthOverHeight: file.canvasWidthOverHeight
        )
        for layoutID in [1, 2, 3] {
            for slot in file.slots(for: layoutID) {
                let frame = canvas.frame(for: slot.rect)
                XCTAssertLessThan(abs(frame.origin.x - (canvas.origin.x + slot.rect.x * canvas.size.width)), 0.5)
                XCTAssertLessThan(abs(frame.origin.y - (canvas.origin.y + slot.rect.y * canvas.size.height)), 0.5)
                XCTAssertLessThan(abs(frame.width - slot.rect.w * canvas.size.width), 0.5)
                XCTAssertLessThan(abs(frame.height - slot.rect.h * canvas.size.height), 0.5)
            }
            let reference = canvas.frame(for: file.reference.rect)
            XCTAssertLessThan(abs(reference.width - file.reference.rect.w * canvas.size.width), 0.5)
            XCTAssertLessThan(abs(reference.height - file.reference.rect.h * canvas.size.height), 0.5)
        }
    }

    func testEverySlotStaysInsideTheCanvas() {
        let rects = file.layouts.values.flatMap { $0.map(\.rect) } + [file.reference.rect]
        for rect in rects {
            XCTAssertGreaterThanOrEqual(rect.x, 0)
            XCTAssertGreaterThanOrEqual(rect.y, 0)
            XCTAssertLessThanOrEqual(rect.x + rect.w, 1 + 0.000_001)
            XCTAssertLessThanOrEqual(rect.y + rect.h, 1 + 0.000_001)
        }
    }

    func testOverlapsFollowTheSpec() {
        let canvas = CollageCanvas(origin: .zero, size: CGSize(width: 306, height: 322))
        let reference = canvas.frame(for: file.reference.rect)
        let cases: [(layout: Int, clothing: [String])] = [
            (1, ["top", "bottom"]),
            (1, ["dress"]),
            (2, ["singleTop", "bottom"]),
            (2, ["innerTop", "top", "bottom"]),
            (2, ["dress"]),
            (3, ["top", "bottom"]),
            (3, ["dress"])
        ]
        for sample in cases {
            let accessories = file.slots(for: sample.layout)
                .map(\.name)
                .filter(CollageSlotKind.accessoryOrder.contains)
            let names = sample.clothing + accessories
            var frames: [(String, CGRect)] = names.map { name in
                let slot = file.slot(name, in: sample.layout)!
                return (name, canvas.frame(for: slot.rect))
            }
            frames.append(("reference", reference))
            for frame in frames where frame.0 != "reference" {
                XCTAssertEqual(
                    CollageOverlap.area(frame.1, reference),
                    0,
                    "\(frame.0) overlaps the reference on layout \(sample.layout)"
                )
            }
            for left in 0..<frames.count {
                for right in (left + 1)..<frames.count {
                    let a = frames[left]
                    let b = frames[right]
                    if a.0 == "reference" || b.0 == "reference" { continue }
                    let overlap = CollageOverlap.area(a.1, b.1)
                    let allowed = isAllowedClothingOverlap(a.0, b.0)
                    if allowed {
                        let smaller = min(a.1.width * a.1.height, b.1.width * b.1.height)
                        XCTAssertLessThanOrEqual(overlap / smaller, 0.15 + 0.000_001)
                    } else {
                        XCTAssertEqual(overlap, 0, "\(a.0) overlaps \(b.0) on layout \(sample.layout)")
                    }
                }
            }
        }
    }

    func testOneTopKeepsItsCardLayoutAndTwoTopsUseLayout2() {
        let tee = garment(.shortSleeve, 1)
        let pants = garment(.pants, 2)
        let hoodie = garment(.zipHoodie, 3)
        XCTAssertEqual(CollageAssignment.layoutID(for: [tee, pants], slotIndex: 1), 1)
        XCTAssertEqual(CollageAssignment.layoutID(for: [tee, pants], slotIndex: 2), 2)
        XCTAssertEqual(CollageAssignment.layoutID(for: [hoodie, pants], slotIndex: 3), 3)
        XCTAssertEqual(CollageAssignment.layoutID(for: [garment(.dress, 4)], slotIndex: 3), 3)
        XCTAssertEqual(CollageAssignment.layoutID(for: [tee, hoodie, pants], slotIndex: 1), 2)
        XCTAssertEqual(CollageAssignment.layoutID(for: [tee, hoodie, pants], slotIndex: 3), 2)
    }

    func testAssignmentPutsPiecesInTheSpecifiedSlots() {
        let top = garment(.shortSleeve, 1)
        let pants = garment(.pants, 2)
        let single = CollageAssignment.placements(garments: [top, pants], layoutID: 1, file: file)
        XCTAssertEqual(Set(single.map(\.slot)), ["top", "bottom"])

        let hoodie = garment(.zipHoodie, 3)
        let skirt = garment(.skirt, 4)
        let onlyOuter = CollageAssignment.placements(garments: [hoodie, skirt], layoutID: 2, file: file)
        XCTAssertEqual(Set(onlyOuter.map(\.slot)), ["singleTop", "bottom"])

        let sleeve = garment(.longSleeve, 5)
        let pullover = garment(.pulloverHoodie, 6)
        let layered = CollageAssignment.placements(
            garments: [sleeve, pullover, pants],
            layoutID: 2,
            file: file
        )
        XCTAssertEqual(
            layered.first { $0.slot == "innerTop" }?.garment.id,
            sleeve.id
        )
        XCTAssertEqual(layered.first { $0.slot == "top" }?.garment.id, pullover.id)
        XCTAssertTrue(layered.contains { $0.slot == "bottom" })
        XCTAssertFalse(layered.contains { $0.slot == "singleTop" })

        let dress = garment(.dress, 7)
        let dressLook = CollageAssignment.placements(garments: [dress, top, pants], layoutID: 3, file: file)
        XCTAssertEqual(dressLook.map(\.slot), ["dress"])

        let hat = garment(.accessories, 8)
        let sock = garment(.accessories, 9)
        let withExtras = CollageAssignment.placements(
            garments: [top, pants, hat, sock],
            layoutID: 1,
            file: file
        )
        XCTAssertEqual(withExtras.first { $0.garment.id == hat.id }?.slot, "hat")
        XCTAssertEqual(withExtras.first { $0.garment.id == sock.id }?.slot, "jewelry")
        XCTAssertFalse(withExtras.contains { $0.slot == "footwear" })

        let typedHat = garment(.accessories, 10, type: .hat)
        let other = garment(.accessories, 11)
        let typed = CollageAssignment.placements(
            garments: [pants, typedHat, other],
            layoutID: 3,
            file: file
        )
        XCTAssertEqual(typed.first { $0.garment.id == typedHat.id }?.slot, "hat")
        XCTAssertEqual(typed.first { $0.garment.id == other.id }?.slot, "jewelry")

        let missingBag = garment(.accessories, 12, type: .bag)
        let layout1Bag = CollageAssignment.placements(garments: [pants, missingBag], layoutID: 1, file: file)
        XCTAssertFalse(layout1Bag.contains { $0.slot == "bag" })
        XCTAssertEqual(layout1Bag.map(\.slot), ["bottom"])
    }

    func testCropRemovesTheTransparentMargin() {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20), format: format).image { context in
            UIColor.clear.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
            UIColor.black.setFill()
            context.fill(CGRect(x: 4, y: 5, width: 8, height: 6))
        }
        let cropped = OpaqueImageCrop.crop(image)
        XCTAssertEqual(cropped.size.width, 8, accuracy: 0.5)
        XCTAssertEqual(cropped.size.height, 6, accuracy: 0.5)
    }

    private func isAllowedClothingOverlap(_ a: String, _ b: String) -> Bool {
        let pair = Set([a, b])
        guard pair.count == 2 else { return false }
        let tops = CollageSlotKind.topLike
        return (tops.contains(a) && b == "bottom") || (tops.contains(b) && a == "bottom")
    }

    private func garment(_ category: GarmentCategory, _ n: Int, type: AccessoryType = .other) -> Garment {
        Garment(
            id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))!,
            category: category,
            accessoryType: type
        )
    }

    private static func resourceURL(_ name: String) throws -> URL {
        let bundles = [Bundle.main, Bundle(for: CollageLayoutTests.self)]
        for bundle in bundles {
            if let url = bundle.url(forResource: name, withExtension: "json") {
                return url
            }
        }
        throw NSError(
            domain: "OOTDTests",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Missing \(name).json"]
        )
    }
}

private extension CollageCanvas {
    var maxX: CGFloat { origin.x + size.width }
    var maxY: CGFloat { origin.y + size.height }
}
