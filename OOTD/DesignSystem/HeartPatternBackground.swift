import SwiftUI

/// A single heart, drawn as two lobes over a pointed base.
struct HeartShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = rect.width
        let height = rect.height
        let tip = CGPoint(x: rect.midX, y: rect.minY + height * 0.96)
        let lobeY = rect.minY + height * 0.29
        let lobeRadius = width * 0.25

        path.move(to: tip)
        path.addCurve(
            to: CGPoint(x: rect.minX, y: lobeY),
            control1: CGPoint(x: rect.minX + width * 0.14, y: rect.minY + height * 0.74),
            control2: CGPoint(x: rect.minX, y: rect.minY + height * 0.54)
        )
        path.addArc(
            center: CGPoint(x: rect.minX + lobeRadius, y: lobeY),
            radius: lobeRadius,
            startAngle: .degrees(180),
            endAngle: .degrees(0),
            clockwise: false
        )
        path.addArc(
            center: CGPoint(x: rect.minX + width * 0.75, y: lobeY),
            radius: lobeRadius,
            startAngle: .degrees(180),
            endAngle: .degrees(0),
            clockwise: false
        )
        path.addCurve(
            to: tip,
            control1: CGPoint(x: rect.maxX, y: rect.minY + height * 0.54),
            control2: CGPoint(x: rect.maxX - width * 0.14, y: rect.minY + height * 0.74)
        )
        path.closeSubpath()
        return path
    }
}

/// White wallpaper sprinkled with tiny light-pink hearts, used by the closet page.
struct HeartPatternBackground: View {
    var heartSize: CGFloat = 13
    var spacing: CGFloat = 46
    var tint: Color = Theme.heart

    var body: some View {
        Canvas(opaque: false) { context, size in
            let heart = HeartShape()
            let columns = Int((size.width / spacing).rounded(.up)) + 2
            let rows = Int((size.height / spacing).rounded(.up)) + 2

            for row in 0..<rows {
                let staggered = row.isMultiple(of: 2) ? 0 : spacing / 2
                let tilt: CGFloat = row.isMultiple(of: 2) ? -0.21 : 0.21

                for column in 0..<columns {
                    let origin = CGPoint(
                        x: CGFloat(column) * spacing + staggered - spacing / 2,
                        y: CGFloat(row) * spacing - spacing / 2
                    )
                    let frame = CGRect(origin: origin, size: CGSize(width: heartSize, height: heartSize))
                    let center = CGPoint(x: frame.midX, y: frame.midY)
                    let rotation = CGAffineTransform(translationX: center.x, y: center.y)
                        .rotated(by: tilt)
                        .translatedBy(x: -center.x, y: -center.y)

                    context.fill(heart.path(in: frame).applying(rotation), with: .color(tint))
                }
            }
        }
        .background(Theme.background)
        .allowsHitTesting(false)
    }
}

#Preview("Heart pattern") {
    HeartPatternBackground()
        .ignoresSafeArea()
}
