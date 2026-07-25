import SwiftUI

/// The frozen left-hand cell of a closet row: category glyph over its label.
/// It lives outside the horizontal scroll view, so it stays put while the
/// garments slide underneath the finger.
struct CategoryLabelColumn: View {
    let category: GarmentCategory
    let count: Int

    var body: some View {
        VStack(spacing: 6) {
            category.glyph
                .stroke(Theme.primary, style: Theme.boldLineArtStroke)
                .frame(width: Theme.Metrics.categoryIconSize, height: Theme.Metrics.categoryIconSize)

            Text(category.displayName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.primary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 8)
        .frame(width: Theme.Metrics.categoryColumnWidth)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(category.displayName), \(count) item\(count == 1 ? "" : "s")")
    }
}

#Preview("Category column") {
    VStack(spacing: 20) {
        ForEach(GarmentCategory.allCases) { category in
            CategoryLabelColumn(category: category, count: 3)
        }
    }
    .padding()
    .background(Theme.background)
}
