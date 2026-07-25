import SwiftUI

// Line-art glyphs drawn on a 100x100 canvas. Every glyph is stroke-only so the
// pink line weight stays consistent across the tab bar, the category column and
// the thumbnail placeholders.

/// Wardrobe / closet: the first tab.
struct ClosetGlyph: UnitCanvasShape {
    func draw(into path: inout Path) {
        path.addRoundedRect(
            in: CGRect(x: 14, y: 8, width: 72, height: 82),
            cornerSize: CGSize(width: 8, height: 8)
        )

        path.move(to: CGPoint(x: 50, y: 8))
        path.addLine(to: CGPoint(x: 50, y: 90))

        path.move(to: CGPoint(x: 43, y: 44))
        path.addLine(to: CGPoint(x: 43, y: 58))
        path.move(to: CGPoint(x: 57, y: 44))
        path.addLine(to: CGPoint(x: 57, y: 58))

        path.move(to: CGPoint(x: 24, y: 90))
        path.addLine(to: CGPoint(x: 24, y: 98))
        path.move(to: CGPoint(x: 76, y: 90))
        path.addLine(to: CGPoint(x: 76, y: 98))
    }
}

/// Women's top: the second tab.
struct WomensTopGlyph: UnitCanvasShape {
    func draw(into path: inout Path) {
        path.move(to: CGPoint(x: 34, y: 16))
        path.addCurve(
            to: CGPoint(x: 66, y: 16),
            control1: CGPoint(x: 42, y: 34),
            control2: CGPoint(x: 58, y: 34)
        )
        path.addLine(to: CGPoint(x: 84, y: 26))
        path.addCurve(
            to: CGPoint(x: 90, y: 48),
            control1: CGPoint(x: 90, y: 32),
            control2: CGPoint(x: 92, y: 41)
        )
        path.addLine(to: CGPoint(x: 74, y: 54))
        path.addLine(to: CGPoint(x: 78, y: 86))
        path.addCurve(
            to: CGPoint(x: 22, y: 86),
            control1: CGPoint(x: 60, y: 93),
            control2: CGPoint(x: 40, y: 93)
        )
        path.addLine(to: CGPoint(x: 26, y: 54))
        path.addLine(to: CGPoint(x: 10, y: 48))
        path.addCurve(
            to: CGPoint(x: 16, y: 26),
            control1: CGPoint(x: 8, y: 41),
            control2: CGPoint(x: 10, y: 32)
        )
        path.closeSubpath()
    }
}

/// Collared button-down shirt.
struct ShirtGlyph: UnitCanvasShape {
    func draw(into path: inout Path) {
        path.move(to: CGPoint(x: 34, y: 14))
        path.addLine(to: CGPoint(x: 18, y: 22))
        path.addLine(to: CGPoint(x: 10, y: 46))
        path.addLine(to: CGPoint(x: 26, y: 52))
        path.addLine(to: CGPoint(x: 22, y: 90))
        path.addLine(to: CGPoint(x: 78, y: 90))
        path.addLine(to: CGPoint(x: 74, y: 52))
        path.addLine(to: CGPoint(x: 90, y: 46))
        path.addLine(to: CGPoint(x: 82, y: 22))
        path.addLine(to: CGPoint(x: 66, y: 14))
        path.addLine(to: CGPoint(x: 50, y: 32))
        path.closeSubpath()

        path.move(to: CGPoint(x: 50, y: 32))
        path.addLine(to: CGPoint(x: 50, y: 88))
    }
}

/// Short-sleeve tee.
struct ShortSleeveGlyph: UnitCanvasShape {
    func draw(into path: inout Path) {
        path.move(to: CGPoint(x: 36, y: 16))
        path.addCurve(
            to: CGPoint(x: 64, y: 16),
            control1: CGPoint(x: 42, y: 30),
            control2: CGPoint(x: 58, y: 30)
        )
        path.addLine(to: CGPoint(x: 80, y: 22))
        path.addLine(to: CGPoint(x: 92, y: 42))
        path.addLine(to: CGPoint(x: 76, y: 52))
        path.addLine(to: CGPoint(x: 78, y: 90))
        path.addLine(to: CGPoint(x: 22, y: 90))
        path.addLine(to: CGPoint(x: 24, y: 52))
        path.addLine(to: CGPoint(x: 8, y: 42))
        path.addLine(to: CGPoint(x: 20, y: 22))
        path.closeSubpath()
    }
}

/// Pullover hoodie: long sleeves, hood, kangaroo pocket.
struct PulloverHoodieGlyph: UnitCanvasShape {
    func draw(into path: inout Path) {
        path.move(to: CGPoint(x: 36, y: 24))
        path.addLine(to: CGPoint(x: 20, y: 30))
        path.addLine(to: CGPoint(x: 10, y: 60))
        path.addLine(to: CGPoint(x: 25, y: 66))
        path.addLine(to: CGPoint(x: 25, y: 92))
        path.addLine(to: CGPoint(x: 75, y: 92))
        path.addLine(to: CGPoint(x: 75, y: 66))
        path.addLine(to: CGPoint(x: 90, y: 60))
        path.addLine(to: CGPoint(x: 80, y: 30))
        path.addLine(to: CGPoint(x: 64, y: 24))
        path.closeSubpath()

        // Hood
        path.move(to: CGPoint(x: 36, y: 24))
        path.addCurve(
            to: CGPoint(x: 64, y: 24),
            control1: CGPoint(x: 38, y: 4),
            control2: CGPoint(x: 62, y: 4)
        )

        // Neckline
        path.move(to: CGPoint(x: 39, y: 25))
        path.addQuadCurve(to: CGPoint(x: 61, y: 25), control: CGPoint(x: 50, y: 40))

        // Kangaroo pocket
        path.move(to: CGPoint(x: 32, y: 68))
        path.addLine(to: CGPoint(x: 32, y: 80))
        path.addLine(to: CGPoint(x: 68, y: 80))
        path.addLine(to: CGPoint(x: 68, y: 68))
    }
}

/// Zip-up hoodie: same body, hood, and a full-length centre zipper.
struct ZipHoodieGlyph: UnitCanvasShape {
    func draw(into path: inout Path) {
        path.move(to: CGPoint(x: 36, y: 24))
        path.addLine(to: CGPoint(x: 20, y: 30))
        path.addLine(to: CGPoint(x: 10, y: 60))
        path.addLine(to: CGPoint(x: 25, y: 66))
        path.addLine(to: CGPoint(x: 25, y: 92))
        path.addLine(to: CGPoint(x: 75, y: 92))
        path.addLine(to: CGPoint(x: 75, y: 66))
        path.addLine(to: CGPoint(x: 90, y: 60))
        path.addLine(to: CGPoint(x: 80, y: 30))
        path.addLine(to: CGPoint(x: 64, y: 24))
        path.closeSubpath()

        // Hood
        path.move(to: CGPoint(x: 36, y: 24))
        path.addCurve(
            to: CGPoint(x: 64, y: 24),
            control1: CGPoint(x: 38, y: 4),
            control2: CGPoint(x: 62, y: 4)
        )

        // Zipper
        path.move(to: CGPoint(x: 50, y: 26))
        path.addLine(to: CGPoint(x: 50, y: 92))
        path.addRoundedRect(
            in: CGRect(x: 46, y: 58, width: 8, height: 11),
            cornerSize: CGSize(width: 3, height: 3)
        )
    }
}

/// Trousers.
struct PantsGlyph: UnitCanvasShape {
    func draw(into path: inout Path) {
        path.move(to: CGPoint(x: 26, y: 10))
        path.addLine(to: CGPoint(x: 74, y: 10))
        path.addLine(to: CGPoint(x: 78, y: 92))
        path.addLine(to: CGPoint(x: 58, y: 92))
        path.addLine(to: CGPoint(x: 50, y: 46))
        path.addLine(to: CGPoint(x: 42, y: 92))
        path.addLine(to: CGPoint(x: 22, y: 92))
        path.closeSubpath()

        // Waistband
        path.move(to: CGPoint(x: 26, y: 24))
        path.addLine(to: CGPoint(x: 74, y: 24))
    }
}

/// Accessories, drawn as a handbag.
struct AccessoryGlyph: UnitCanvasShape {
    func draw(into path: inout Path) {
        path.addRoundedRect(
            in: CGRect(x: 14, y: 40, width: 72, height: 50),
            cornerSize: CGSize(width: 10, height: 10)
        )

        // Handle
        path.move(to: CGPoint(x: 34, y: 40))
        path.addCurve(
            to: CGPoint(x: 66, y: 40),
            control1: CGPoint(x: 33, y: 10),
            control2: CGPoint(x: 67, y: 10)
        )

        // Clasp
        path.move(to: CGPoint(x: 43, y: 56))
        path.addLine(to: CGPoint(x: 57, y: 56))
    }
}

/// Camera used by the closet page's capture button.
struct CameraGlyph: UnitCanvasShape {
    func draw(into path: inout Path) {
        path.addRoundedRect(
            in: CGRect(x: 6, y: 26, width: 88, height: 60),
            cornerSize: CGSize(width: 12, height: 12)
        )

        path.move(to: CGPoint(x: 33, y: 26))
        path.addLine(to: CGPoint(x: 39, y: 13))
        path.addLine(to: CGPoint(x: 61, y: 13))
        path.addLine(to: CGPoint(x: 67, y: 26))

        path.addEllipse(in: CGRect(x: 35, y: 41, width: 30, height: 30))
        path.addEllipse(in: CGRect(x: 74, y: 36, width: 7, height: 7))
    }
}

private struct GlyphGallery: View {
    private struct Sample: Identifiable {
        let id: String
        let shape: AnyShape
    }

    private let samples: [Sample] = [
        Sample(id: "Closet", shape: AnyShape(ClosetGlyph())),
        Sample(id: "Top", shape: AnyShape(WomensTopGlyph())),
        Sample(id: "Shirt", shape: AnyShape(ShirtGlyph())),
        Sample(id: "Tee", shape: AnyShape(ShortSleeveGlyph())),
        Sample(id: "Hoodie", shape: AnyShape(PulloverHoodieGlyph())),
        Sample(id: "Zip", shape: AnyShape(ZipHoodieGlyph())),
        Sample(id: "Pants", shape: AnyShape(PantsGlyph())),
        Sample(id: "Bag", shape: AnyShape(AccessoryGlyph())),
        Sample(id: "Camera", shape: AnyShape(CameraGlyph()))
    ]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 24) {
            ForEach(samples) { sample in
                VStack(spacing: 8) {
                    sample.shape
                        .stroke(Theme.primary, style: Theme.boldLineArtStroke)
                        .frame(width: 54, height: 54)
                    Text(sample.id)
                        .font(.caption)
                        .foregroundStyle(Theme.primary)
                }
            }
        }
        .padding(32)
        .background(Theme.background)
    }
}

#Preview("Glyphs") {
    GlyphGallery()
}
