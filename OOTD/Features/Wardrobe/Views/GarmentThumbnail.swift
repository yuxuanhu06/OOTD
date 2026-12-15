import SwiftUI

/// One cutout garment card inside a horizontally scrolling row.
struct GarmentThumbnail: View {
    let garment: Garment
    var isHighlighted: Bool = false

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.Metrics.thumbnailCornerRadius, style: .continuous)
    }

    var body: some View {
        ZStack {
            shape.fill(Theme.background)

            if let image = garment.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(8)
            } else {
                garment.category.glyph
                    .stroke(Theme.mutedPrimary, style: Theme.lineArtStroke)
                    .padding(20)
            }
        }
        .frame(width: Theme.Metrics.thumbnailWidth, height: Theme.Metrics.thumbnailHeight)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(
                isHighlighted ? Theme.primary : Theme.translucentPrimary,
                lineWidth: isHighlighted ? 2 : 1
            )
        }
        .shadow(color: Theme.primary.opacity(0.08), radius: 4, y: 2)
        .accessibilityLabel("\(garment.category.displayName) item")
    }
}

/// Trailing affordance in every row: shoot a new garment straight into it.
struct AddGarmentButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: Theme.Metrics.thumbnailCornerRadius, style: .continuous)
                    .fill(Theme.highlight.opacity(0.7))
                RoundedRectangle(cornerRadius: Theme.Metrics.thumbnailCornerRadius, style: .continuous)
                    .strokeBorder(Theme.translucentPrimary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.primary)
            }
            .frame(width: Theme.Metrics.thumbnailWidth, height: Theme.Metrics.thumbnailHeight)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add a garment")
    }
}

#Preview("Thumbnails") {
    HStack(spacing: Theme.Metrics.thumbnailSpacing) {
        GarmentThumbnail(garment: Garment(category: .longSleeve))
        GarmentThumbnail(garment: Garment(category: .pants), isHighlighted: true)
        AddGarmentButton(action: {})
    }
    .padding()
    .background(Theme.background)
}
