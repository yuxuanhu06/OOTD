import SwiftUI

/// Page 2: holding the spot for the styling experience.
struct StylingView: View {
    let viewModel: StylingViewModel

    var body: some View {
        ZStack(alignment: .top) {
            HeartPatternBackground()
                .ignoresSafeArea()

            stylingBody
                .safeAreaInset(edge: .top, spacing: 0) {
                    topBar
                }
        }
    }

    private var topBar: some View {
        HStack {
            Text("Today's OOTD")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.primary)

            Spacer()

            // Same footprint as Closet's camera button so the title sits on
            // the same vertical line even though this page has no control here.
            Color.clear
                .frame(width: 44, height: 44)
        }
        .padding(.horizontal, Theme.Metrics.screenHorizontalPadding)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background {
            Theme.background
                .ignoresSafeArea(edges: .top)
        }
    }

    private var stylingBody: some View {
        VStack(spacing: 0) {
            Spacer()
            placeholder
            Spacer()
        }
    }

    private var placeholder: some View {
        VStack(spacing: 10) {
            WomensTopGlyph()
                .stroke(Theme.mutedPrimary, style: Theme.boldLineArtStroke)
                .frame(width: 56, height: 56)

            Text(viewModel.subtitle)
                .font(.system(size: 14))
                .foregroundStyle(Theme.mutedPrimary)
        }
    }
}

#Preview("Styling") {
    StylingView(viewModel: StylingViewModel())
}
