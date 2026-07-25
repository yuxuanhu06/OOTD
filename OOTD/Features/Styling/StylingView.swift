import SwiftUI

/// Page 2: deliberately blank, holding the spot for the styling experience.
struct StylingView: View {
    let viewModel: StylingViewModel

    var body: some View {
        ZStack {
            Theme.background
                .ignoresSafeArea()

            VStack(spacing: 10) {
                WomensTopGlyph()
                    .stroke(Theme.mutedPrimary, style: Theme.boldLineArtStroke)
                    .frame(width: 56, height: 56)

                Text(viewModel.title)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.primary)

                Text(viewModel.subtitle)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.mutedPrimary)
            }
        }
    }
}

#Preview("Styling") {
    StylingView(viewModel: StylingViewModel())
}
