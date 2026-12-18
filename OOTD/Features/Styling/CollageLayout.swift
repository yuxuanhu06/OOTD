import CoreGraphics
import Foundation

struct CollageRect: Equatable {
    var x: CGFloat
    var y: CGFloat
    var w: CGFloat
    var h: CGFloat
}

struct CollageSlot: Equatable, Identifiable {
    var name: String
    var rect: CollageRect
    var id: String { name }
}

struct CollageReferenceStyle: Equatable {
    var rect: CollageRect
    var cornerRadius: CGFloat
    var borderWidth: CGFloat
    var shadowRadius: CGFloat
    var shadowOpacity: CGFloat
}

struct CollageLayoutFile: Equatable {
    var canvasWidthOverHeight: CGFloat
    var cardInset: CGFloat
    var reference: CollageReferenceStyle
    var layouts: [Int: [CollageSlot]]

    func slots(for layoutID: Int) -> [CollageSlot] {
        layouts[layoutID] ?? []
    }

    func slot(_ name: String, in layoutID: Int) -> CollageSlot? {
        slots(for: layoutID).first { $0.name == name }
    }
}

enum CollageLayoutLoader {
    static func load(from data: Data) throws -> CollageLayoutFile {
        try JSONDecoder().decode(File.self, from: data).parsed()
    }

    static func loadBundled() -> CollageLayoutFile? {
        guard
            let url = Bundle.main.url(forResource: "collage_layouts", withExtension: "json"),
            let data = try? Data(contentsOf: url)
        else { return nil }
        return try? load(from: data)
    }

    private struct File: Decodable {
        var canvasWidthOverHeight: CGFloat
        var cardInset: CGFloat
        var reference: Reference
        var layouts: [Layout]

        struct Reference: Decodable {
            var x: CGFloat
            var y: CGFloat
            var w: CGFloat
            var h: CGFloat
            var cornerRadius: CGFloat
            var borderWidth: CGFloat
            var shadowRadius: CGFloat
            var shadowOpacity: CGFloat
        }

        struct Layout: Decodable {
            var id: Int
            var slots: [Slot]
        }

        struct Slot: Decodable {
            var name: String
            var x: CGFloat
            var y: CGFloat
            var w: CGFloat
            var h: CGFloat
        }

        func parsed() -> CollageLayoutFile {
            var byID: [Int: [CollageSlot]] = [:]
            for layout in layouts {
                byID[layout.id] = layout.slots.map {
                    CollageSlot(name: $0.name, rect: CollageRect(x: $0.x, y: $0.y, w: $0.w, h: $0.h))
                }
            }
            return CollageLayoutFile(
                canvasWidthOverHeight: canvasWidthOverHeight,
                cardInset: cardInset,
                reference: CollageReferenceStyle(
                    rect: CollageRect(
                        x: reference.x,
                        y: reference.y,
                        w: reference.w,
                        h: reference.h
                    ),
                    cornerRadius: reference.cornerRadius,
                    borderWidth: reference.borderWidth,
                    shadowRadius: reference.shadowRadius,
                    shadowOpacity: reference.shadowOpacity
                ),
                layouts: byID
            )
        }
    }
}

struct CollageCanvas: Equatable {
    var origin: CGPoint
    var size: CGSize

    /// Largest 0.95-wide canvas that fits inside the card after `inset`, centered.
    static func make(cardSize: CGSize, inset: CGFloat, widthOverHeight: CGFloat) -> CollageCanvas {
        let available = CGSize(
            width: max(cardSize.width - inset * 2, 0),
            height: max(cardSize.height - inset * 2, 0)
        )
        let size: CGSize
        if available.height <= 0 || available.width / available.height < widthOverHeight {
            size = CGSize(width: available.width, height: available.width / widthOverHeight)
        } else {
            size = CGSize(width: available.height * widthOverHeight, height: available.height)
        }
        return CollageCanvas(
            origin: CGPoint(
                x: inset + (available.width - size.width) / 2,
                y: inset + (available.height - size.height) / 2
            ),
            size: size
        )
    }

    func frame(for rect: CollageRect) -> CGRect {
        CGRect(
            x: origin.x + rect.x * size.width,
            y: origin.y + rect.y * size.height,
            width: rect.w * size.width,
            height: rect.h * size.height
        )
    }
}

enum CollageSlotKind {
    static let topLike: Set<String> = ["top", "singleTop", "innerTop"]
    static let accessoryOrder = ["hat", "jewelry", "bag", "footwear"]

    static func isTopCategory(_ category: GarmentCategory) -> Bool {
        switch category {
        case .shortSleeve, .longSleeve, .pulloverHoodie, .zipHoodie:
            return true
        default:
            return false
        }
    }

    static func isInnerTop(_ category: GarmentCategory) -> Bool {
        category == .shortSleeve || category == .longSleeve
    }

    static func isOuterTop(_ category: GarmentCategory) -> Bool {
        category == .pulloverHoodie || category == .zipHoodie
    }

    static func isBottom(_ category: GarmentCategory) -> Bool {
        switch category {
        case .pants, .shorts, .skirt:
            return true
        default:
            return false
        }
    }

    /// Tops and the single top sit centered. Pants and dresses sit on the top edge of their box.
    static func alignsToTop(_ slot: String) -> Bool {
        slot == "bottom" || slot == "dress"
    }
}

struct CollagePlacement: Equatable, Identifiable {
    var slot: String
    var garment: Garment
    var id: String { slot }
}

enum CollageAssignment {
    /// One top keeps the card's own layout. Two tops use layout 2, which has both layers.
    static func layoutID(for garments: [Garment], slotIndex: Int) -> Int {
        let tops = garments.filter { CollageSlotKind.isTopCategory($0.category) }
        return tops.count >= 2 ? 2 : slotIndex
    }

    /// Two tops of the same layer on layout 2 are not placed. That case has no slot in the spec.
    static func placements(
        garments: [Garment],
        layoutID: Int,
        file: CollageLayoutFile
    ) -> [CollagePlacement] {
        let defined = Set(file.slots(for: layoutID).map(\.name))
        var placed: [CollagePlacement] = []

        if let dress = garments.first(where: { $0.category == .dress }), defined.contains("dress") {
            placed.append(CollagePlacement(slot: "dress", garment: dress))
            placed.append(contentsOf: accessories(in: garments, slots: file.slots(for: layoutID), taken: []))
            return placed
        }

        let tops = garments.filter { CollageSlotKind.isTopCategory($0.category) }
        if layoutID == 2 {
            if tops.count >= 2 {
                let inners = tops.filter { CollageSlotKind.isInnerTop($0.category) }
                let outers = tops.filter { CollageSlotKind.isOuterTop($0.category) }
                if inners.count == 1, outers.count == 1,
                   defined.contains("innerTop"), defined.contains("top") {
                    placed.append(CollagePlacement(slot: "innerTop", garment: inners[0]))
                    placed.append(CollagePlacement(slot: "top", garment: outers[0]))
                }
            } else if let only = tops.first, defined.contains("singleTop") {
                placed.append(CollagePlacement(slot: "singleTop", garment: only))
            }
        } else if tops.count == 1, let only = tops.first, defined.contains("top") {
            placed.append(CollagePlacement(slot: "top", garment: only))
        }

        if let bottom = garments.first(where: { CollageSlotKind.isBottom($0.category) }),
           defined.contains("bottom") {
            placed.append(CollagePlacement(slot: "bottom", garment: bottom))
        }

        let taken = Set(placed.map(\.slot))
        placed.append(contentsOf: accessories(in: garments, slots: file.slots(for: layoutID), taken: taken))
        return placed
    }

    /// Draw order, back to front. The reference image is added by the view, above these.
    static func backToFront(_ placements: [CollagePlacement], layoutID: Int, file: CollageLayoutFile) -> [CollagePlacement] {
        let accessoryNames = file.slots(for: layoutID).map(\.name).filter(CollageSlotKind.accessoryOrder.contains)
        let layers = accessoryNames + ["innerTop", "bottom", "dress", "top", "singleTop"]
        return layers.compactMap { name in placements.first { $0.slot == name } }
    }

    private static func accessories(
        in garments: [Garment],
        slots: [CollageSlot],
        taken: Set<String>
    ) -> [CollagePlacement] {
        let defined = Set(slots.map(\.name))
        let tableOrder = slots.map(\.name).filter(CollageSlotKind.accessoryOrder.contains)
        var used = taken
        var result: [CollagePlacement] = []
        let pieces = garments.filter { $0.category == .accessories }

        for piece in pieces where piece.accessoryType != .other {
            let name = piece.accessoryType.rawValue
            guard defined.contains(name), !used.contains(name) else { continue }
            used.insert(name)
            result.append(CollagePlacement(slot: name, garment: piece))
        }

        var cursor = tableOrder.filter { !used.contains($0) }
        for piece in pieces where piece.accessoryType == .other {
            guard !cursor.isEmpty else { break }
            let name = cursor.removeFirst()
            used.insert(name)
            result.append(CollagePlacement(slot: name, garment: piece))
        }
        return result
    }
}

enum CollageOverlap {
    static func area(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let hit = a.intersection(b)
        guard !hit.isNull, !hit.isEmpty, hit.width > 0, hit.height > 0 else { return 0 }
        return hit.width * hit.height
    }
}
