import SwiftUI

/// Instagram-style bottom bar: white, hairline top border, evenly spread icons.
/// The selected tab sits inside a soft pink capsule that slides between tabs.
struct OOTDTabBar: View {
    @Binding var selection: OOTDTab

    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 0) {
            ForEach(OOTDTab.allCases) { tab in
                Button {
                    select(tab)
                } label: {
                    item(for: tab)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.accessibilityLabel)
                .accessibilityAddTraits(tab == selection ? [.isButton, .isSelected] : .isButton)
            }
        }
        .frame(height: Theme.Metrics.tabBarHeight)
        .padding(.top, 6)
        .background {
            Theme.background
                .shadow(color: Color.black.opacity(0.05), radius: 8, y: -2)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Theme.hairline)
                        .frame(height: 0.5)
                }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func select(_ tab: OOTDTab) {
        guard tab != selection else { return }
        withAnimation(Theme.tabSelection) {
            selection = tab
        }
    }

    @ViewBuilder
    private func item(for tab: OOTDTab) -> some View {
        let isSelected = tab == selection

        ZStack {
            if isSelected {
                Capsule(style: .continuous)
                    .fill(Theme.highlight)
                    .frame(width: Theme.Metrics.tabHighlightWidth, height: Theme.Metrics.tabHighlightHeight)
                    .matchedGeometryEffect(id: "selectedTab", in: highlight)
            }

            tab.glyph
                .stroke(Theme.primary, style: Theme.boldLineArtStroke)
                .frame(width: Theme.Metrics.tabIconSize, height: Theme.Metrics.tabIconSize)
                .scaleEffect(isSelected ? 1.06 : 1)
                .animation(Theme.tabSelection, value: isSelected)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

private struct TabBarPreviewHost: View {
    @State private var selection: OOTDTab = .wardrobe

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Text(selection.accessibilityLabel)
                .font(.headline)
                .foregroundStyle(Theme.primary)
            Spacer()
            OOTDTabBar(selection: $selection)
        }
        .background(Theme.background)
    }
}

#Preview("Tab bar") {
    TabBarPreviewHost()
}
