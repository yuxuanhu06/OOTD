import SwiftUI

// Line-art glyphs drawn on a 100x100 canvas. Every glyph is stroke-only so the
// pink line weight stays consistent across the tab bar, the category column and
// the thumbnail placeholders.

/// Wardrobe / closet: the first tab.
struct ClosetGlyph: UnitCanvasShape {
    func draw(into path: inout Path) {
        path.addRoundedRect(
            in: CGRect(x: 14, y: 8, width: 72, height: 78),
            cornerSize: CGSize(width: 8, height: 8)
        )

        path.move(to: CGPoint(x: 50, y: 8))
        path.addLine(to: CGPoint(x: 50, y: 86))

        // Door handles, kept clear of the centre line so they stay legible at 26pt.
        path.move(to: CGPoint(x: 37, y: 45))
        path.addLine(to: CGPoint(x: 37, y: 57))
        path.move(to: CGPoint(x: 63, y: 45))
        path.addLine(to: CGPoint(x: 63, y: 57))

        path.move(to: CGPoint(x: 26, y: 86))
        path.addLine(to: CGPoint(x: 26, y: 95))
        path.move(to: CGPoint(x: 74, y: 86))
        path.addLine(to: CGPoint(x: 74, y: 95))
    }
}

/// Women's top: the second tab.
struct WomensTopGlyph: UnitCanvasShape {
    func draw(into path: inout Path) {
        path.move(to: CGPoint(x: 35, y: 18))
        path.addQuadCurve(to: CGPoint(x: 65, y: 18), control: CGPoint(x: 50, y: 36))
        path.addLine(to: CGPoint(x: 78, y: 24))
        path.addLine(to: CGPoint(x: 88, y: 45))
        path.addLine(to: CGPoint(x: 74, y: 51))
        // Cinched waist flaring into the hem.
        path.addCurve(
            to: CGPoint(x: 80, y: 86),
            control1: CGPoint(x: 66, y: 61),
            control2: CGPoint(x: 70, y: 76)
        )
        path.addCurve(
            to: CGPoint(x: 20, y: 86),
            control1: CGPoint(x: 62, y: 94),
            control2: CGPoint(x: 38, y: 94)
        )
        path.addCurve(
            to: CGPoint(x: 26, y: 51),
            control1: CGPoint(x: 30, y: 76),
            control2: CGPoint(x: 34, y: 61)
        )
        path.addLine(to: CGPoint(x: 12, y: 45))
        path.addLine(to: CGPoint(x: 22, y: 24))
        path.closeSubpath()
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

/// Long-sleeve crew-neck top, without a hood.
struct LongSleeveGlyph: UnitCanvasShape {
    func draw(into path: inout Path) {
        path.move(to: CGPoint(x: 37, y: 14))
        path.addCurve(
            to: CGPoint(x: 63, y: 14),
            control1: CGPoint(x: 43, y: 27),
            control2: CGPoint(x: 57, y: 27)
        )
        path.addLine(to: CGPoint(x: 79, y: 20))
        path.addLine(to: CGPoint(x: 92, y: 80))
        path.addLine(to: CGPoint(x: 80, y: 84))
        path.addLine(to: CGPoint(x: 73, y: 44))
        path.addLine(to: CGPoint(x: 75, y: 90))
        path.addLine(to: CGPoint(x: 25, y: 90))
        path.addLine(to: CGPoint(x: 27, y: 44))
        path.addLine(to: CGPoint(x: 20, y: 84))
        path.addLine(to: CGPoint(x: 8, y: 80))
        path.addLine(to: CGPoint(x: 21, y: 20))
        path.closeSubpath()
    }
}

/// Pullover hoodie: long sleeves, hood, kangaroo pocket.
struct PulloverHoodieGlyph: UnitCanvasShape {
    func draw(into path: inout Path) {
        path.move(to: CGPoint(x: 36, y: 27))
        path.addLine(to: CGPoint(x: 20, y: 33))
        path.addLine(to: CGPoint(x: 10, y: 61))
        path.addLine(to: CGPoint(x: 25, y: 67))
        path.addLine(to: CGPoint(x: 25, y: 90))
        path.addLine(to: CGPoint(x: 75, y: 90))
        path.addLine(to: CGPoint(x: 75, y: 67))
        path.addLine(to: CGPoint(x: 90, y: 61))
        path.addLine(to: CGPoint(x: 80, y: 33))
        path.addLine(to: CGPoint(x: 64, y: 27))
        path.closeSubpath()

        // Hood
        path.move(to: CGPoint(x: 36, y: 27))
        path.addCurve(
            to: CGPoint(x: 64, y: 27),
            control1: CGPoint(x: 37, y: 4),
            control2: CGPoint(x: 63, y: 4)
        )

        // Kangaroo pocket
        path.move(to: CGPoint(x: 33, y: 64))
        path.addLine(to: CGPoint(x: 33, y: 76))
        path.addLine(to: CGPoint(x: 67, y: 76))
        path.addLine(to: CGPoint(x: 67, y: 64))
    }
}

/// Zip-up hoodie: same body, hood, and a full-length centre zipper.
struct ZipHoodieGlyph: UnitCanvasShape {
    func draw(into path: inout Path) {
        path.move(to: CGPoint(x: 36, y: 27))
        path.addLine(to: CGPoint(x: 20, y: 33))
        path.addLine(to: CGPoint(x: 10, y: 61))
        path.addLine(to: CGPoint(x: 25, y: 67))
        path.addLine(to: CGPoint(x: 25, y: 90))
        path.addLine(to: CGPoint(x: 75, y: 90))
        path.addLine(to: CGPoint(x: 75, y: 67))
        path.addLine(to: CGPoint(x: 90, y: 61))
        path.addLine(to: CGPoint(x: 80, y: 33))
        path.addLine(to: CGPoint(x: 64, y: 27))
        path.closeSubpath()

        // Hood
        path.move(to: CGPoint(x: 36, y: 27))
        path.addCurve(
            to: CGPoint(x: 64, y: 27),
            control1: CGPoint(x: 37, y: 4),
            control2: CGPoint(x: 63, y: 4)
        )

        // Full-length zipper
        path.move(to: CGPoint(x: 50, y: 29))
        path.addLine(to: CGPoint(x: 50, y: 90))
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

/// Shorts.
struct ShortsGlyph: UnitCanvasShape {
    func draw(into path: inout Path) {
        path.move(to: CGPoint(x: 20, y: 22))
        path.addLine(to: CGPoint(x: 80, y: 22))
        path.addLine(to: CGPoint(x: 88, y: 76))
        path.addLine(to: CGPoint(x: 57, y: 80))
        path.addLine(to: CGPoint(x: 50, y: 50))
        path.addLine(to: CGPoint(x: 43, y: 80))
        path.addLine(to: CGPoint(x: 12, y: 76))
        path.closeSubpath()

        // Waistband
        path.move(to: CGPoint(x: 20, y: 34))
        path.addLine(to: CGPoint(x: 80, y: 34))
    }
}

/// A-line skirt.
struct SkirtGlyph: UnitCanvasShape {
    func draw(into path: inout Path) {
        // Waistband
        path.addRoundedRect(
            in: CGRect(x: 30, y: 14, width: 40, height: 12),
            cornerSize: CGSize(width: 3, height: 3)
        )

        path.move(to: CGPoint(x: 31, y: 26))
        path.addLine(to: CGPoint(x: 13, y: 84))
        path.addQuadCurve(to: CGPoint(x: 87, y: 84), control: CGPoint(x: 50, y: 93))
        path.addLine(to: CGPoint(x: 69, y: 26))
    }
}

/// Short-sleeve dress: crew neck, soft non-puffed sleeves, A-line skirt.
struct DressGlyph: UnitCanvasShape {
    func draw(into path: inout Path) {
        // Neckline
        path.move(to: CGPoint(x: 37, y: 16))
        path.addCurve(
            to: CGPoint(x: 63, y: 16),
            control1: CGPoint(x: 42, y: 28),
            control2: CGPoint(x: 58, y: 28)
        )
        // Right short sleeve (straight, not ballooned)
        path.addLine(to: CGPoint(x: 78, y: 22))
        path.addLine(to: CGPoint(x: 90, y: 40))
        path.addLine(to: CGPoint(x: 74, y: 48))
        // Bodice into flared skirt
        path.addLine(to: CGPoint(x: 72, y: 52))
        path.addLine(to: CGPoint(x: 86, y: 90))
        path.addQuadCurve(to: CGPoint(x: 14, y: 90), control: CGPoint(x: 50, y: 98))
        path.addLine(to: CGPoint(x: 28, y: 52))
        // Left short sleeve
        path.addLine(to: CGPoint(x: 26, y: 48))
        path.addLine(to: CGPoint(x: 10, y: 40))
        path.addLine(to: CGPoint(x: 22, y: 22))
        path.closeSubpath()

        // Waist seam
        path.move(to: CGPoint(x: 30, y: 52))
        path.addLine(to: CGPoint(x: 70, y: 52))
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
        Sample(id: "Tee", shape: AnyShape(ShortSleeveGlyph())),
        Sample(id: "Long", shape: AnyShape(LongSleeveGlyph())),
        Sample(id: "Hoodie", shape: AnyShape(PulloverHoodieGlyph())),
        Sample(id: "Zip", shape: AnyShape(ZipHoodieGlyph())),
        Sample(id: "Pants", shape: AnyShape(PantsGlyph())),
        Sample(id: "Shorts", shape: AnyShape(ShortsGlyph())),
        Sample(id: "Skirt", shape: AnyShape(SkirtGlyph())),
        Sample(id: "Dress", shape: AnyShape(DressGlyph())),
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
