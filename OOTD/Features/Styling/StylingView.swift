import SwiftUI

/// Page 2: holding the spot for the styling experience.
struct StylingView: View {
    let viewModel: StylingViewModel

    var body: some View {
        ZStack(alignment: .top) {
            Theme.background
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Spacer()
                placeholder
                Spacer()
            }
        }
    }

    private var topBar: some View {
        HStack {
            Text("today's ootd")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.primary)

            Spacer()
        }
        .padding(.horizontal, Theme.Metrics.screenHorizontalPadding)
        .padding(.top, 8)
        .padding(.bottom, 12)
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
