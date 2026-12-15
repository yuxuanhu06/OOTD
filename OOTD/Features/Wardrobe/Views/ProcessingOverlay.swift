import SwiftUI

/// Shown while a fresh photo is being segmented and categorised.
struct ProcessingOverlay: View {
    var message = "Cutting out your garment…"

    var body: some View {
        ZStack {
            Color.black.opacity(0.12)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(Theme.primary)

                Text(message)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.primary)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Theme.background)
                    .shadow(color: Theme.primary.opacity(0.18), radius: 18, y: 8)
            }
        }
        .transition(.opacity)
    }
}

#Preview("Processing") {
    ZStack {
        HeartPatternBackground()
        ProcessingOverlay()
    }
}
