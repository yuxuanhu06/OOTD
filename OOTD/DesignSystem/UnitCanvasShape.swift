import SwiftUI

/// A shape whose artwork is authored on a fixed 100x100 canvas and then scaled,
/// aspect-fit and centered, into whatever rect SwiftUI hands it.
///
/// Strokes are applied after the transform, so a glyph keeps the same visual
/// line weight at any size.
protocol UnitCanvasShape: Shape {
    /// Draw the artwork using coordinates in the `0...100` range.
    func draw(into path: inout Path)
}

extension UnitCanvasShape {
    func path(in rect: CGRect) -> Path {
        var artwork = Path()
        draw(into: &artwork)

        let side = min(rect.width, rect.height)
        guard side > 0 else { return artwork }

        let transform = CGAffineTransform(
            translationX: rect.minX + (rect.width - side) / 2,
            y: rect.minY + (rect.height - side) / 2
        )
        .scaledBy(x: side / 100, y: side / 100)

        return artwork.applying(transform)
    }
}
