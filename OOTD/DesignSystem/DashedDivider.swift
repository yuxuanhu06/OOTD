import SwiftUI

/// A horizontal rule spanning the full width of its frame.
struct HorizontalRule: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

/// The thick deep-pink dashed line that separates closet rows.
struct DashedDivider: View {
    var color: Color = Theme.primary
    var style: StrokeStyle = Theme.dashedDividerStroke

    var body: some View {
        HorizontalRule()
            .stroke(color, style: style)
            .frame(height: style.lineWidth)
            .accessibilityHidden(true)
    }
}

#Preview("Dashed divider") {
    VStack(spacing: 24) {
        DashedDivider()
        DashedDivider(color: Theme.mutedPrimary)
    }
    .padding()
    .background(Theme.background)
}
