import SwiftUI

/// A closet row: a frozen category cell plus a horizontally scrolling shelf of
/// garments. Only the shelf moves, the way a frozen pane behaves in a
/// spreadsheet.
struct CategoryRowView: View {
    let category: GarmentCategory
    let garments: [Garment]
    let highlightedGarmentID: UUID?
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            CategoryLabelColumn(category: category, count: garments.count)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: Theme.Metrics.thumbnailSpacing) {
                    ForEach(garments) { garment in
                        GarmentThumbnail(
                            garment: garment,
                            isHighlighted: garment.id == highlightedGarmentID
                        )
                    }

                    AddGarmentButton(action: onAdd)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, Theme.Metrics.rowVerticalPadding)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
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
            onAdd: {}
        )
        DashedDivider()
        CategoryRowView(
            category: .accessories,
            garments: [],
            highlightedGarmentID: nil,
            onAdd: {}
        )
    }
    .background(HeartPatternBackground())
}
