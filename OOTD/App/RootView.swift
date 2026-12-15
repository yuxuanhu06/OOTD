import SwiftUI

/// Hosts the two pages and the custom bottom bar.
///
/// The view models live here so switching tabs never throws away in-flight
/// state (a capture that is still being processed, for instance).
struct RootView: View {
    @State private var selection: OOTDTab = .wardrobe
    @State private var wardrobeViewModel: WardrobeViewModel
    @State private var stylingViewModel: StylingViewModel

    init() {
        _wardrobeViewModel = State(initialValue: WardrobeViewModel())
        _stylingViewModel = State(initialValue: StylingViewModel())
    }

    var body: some View {
        ZStack {
            Theme.background
                .ignoresSafeArea()

            switch selection {
            case .wardrobe:
                WardrobeView(viewModel: wardrobeViewModel)
            case .styling:
                StylingView(viewModel: stylingViewModel)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            OOTDTabBar(selection: $selection)
        }
        .preferredColorScheme(.light)
    }
}

#Preview("Root") {
    RootView()
}
