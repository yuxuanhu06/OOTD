import SwiftUI

/// A closet row: a frozen category cell plus a horizontally scrolling shelf of
/// garments. Only the shelf moves, the way a frozen pane behaves in a
/// spreadsheet. The shelf is clipped to its own frame so cards never slide
/// under the category cell.
struct CategoryRowView: View {
    let category: GarmentCategory
    let garments: [Garment]
    let highlightedGarmentID: UUID?
    let onSelect: (Garment) -> Void
    let onTakePhoto: () -> Void
    let onUpload: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            CategoryLabelColumn(category: category, count: garments.count)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: Theme.Metrics.thumbnailSpacing) {
                    ForEach(garments) { garment in
                        Button {
                            onSelect(garment)
                        } label: {
                            GarmentThumbnail(
                                garment: garment,
                                isHighlighted: garment.id == highlightedGarmentID
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens details")
                    }

                    AddGarmentButton(onTakePhoto: onTakePhoto, onUpload: onUpload)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, Theme.Metrics.rowVerticalPadding)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .clipped()
        }
        .frame(height: Theme.Metrics.rowHeight)
    }
}

#Preview("Closet row") {
    VStack(spacing: 0) {
        CategoryRowView(
            category: .shortSleeve,
            garments: (0..<5).map { _ in Garment(category: .shortSleeve) },
            highlightedGarmentID: nil,
            onSelect: { _ in },
            onTakePhoto: {},
            onUpload: {}
        )
        DashedDivider()
        CategoryRowView(
            category: .accessories,
            garments: [],
            highlightedGarmentID: nil,
            onSelect: { _ in },
            onTakePhoto: {},
            onUpload: {}
        )
    }
    .background(HeartPatternBackground())
}
