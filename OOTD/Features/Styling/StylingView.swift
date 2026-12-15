import SwiftUI

struct StylingView: View {
    let viewModel: StylingViewModel
    var openCloset: () -> Void = {}

    var body: some View {
        ZStack(alignment: .top) {
            HeartPatternBackground()
                .ignoresSafeArea()

            stylingBody
                .safeAreaInset(edge: .top, spacing: 0) {
                    topBar
                }

            if viewModel.isDrawerOpen {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
                            viewModel.isDrawerOpen = false
                        }
                    }
                    .transition(.opacity)

                StylingDrawer(
                    onPreferences: { viewModel.openPreferences() },
                    onCreators: { viewModel.openCreators() },
                    onClose: {
                        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
                            viewModel.isDrawerOpen = false
                        }
                    }
                )
                .ignoresSafeArea()
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.spring(response: 0.38, dampingFraction: 0.86), value: viewModel.isDrawerOpen)
        .task { await viewModel.onAppear() }
        .fullScreenCover(isPresented: Binding(
            get: { viewModel.showsPreferences },
            set: { viewModel.showsPreferences = $0 }
        )) {
            PreferencesView(
                saved: viewModel.store.selectedStyles,
                onCancel: { viewModel.showsPreferences = false },
                onSave: { viewModel.saveStyles($0) }
            )
        }
        .fullScreenCover(isPresented: Binding(
            get: { viewModel.showsCreators },
            set: { viewModel.showsCreators = $0 }
        )) {
            FavoriteCreatorsView(
                creators: viewModel.creators,
                savedStyles: viewModel.store.selectedStyles,
                favoriteNames: viewModel.store.favoriteCreatorNames,
                onToggle: { viewModel.store.toggleFavorite(named: $0) },
                onChooseStyles: {
                    viewModel.showsCreators = false
                    viewModel.openPreferences()
                },
                onClose: { viewModel.showsCreators = false }
            )
        }
    }

    private var topBar: some View {
        HStack {
            Text("Styling")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.primary)

            Spacer()

            Button {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
                    viewModel.isDrawerOpen = true
                }
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.primary)
                    .frame(width: 26, height: 26)
                    .padding(9)
                    .background(Circle().fill(Theme.highlight))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Styling settings")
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
            Text(viewModel.weatherLine)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.Metrics.screenHorizontalPadding)
                .padding(.top, 4)
                .padding(.bottom, 8)

            if viewModel.isEmpty {
                emptyState
            } else if viewModel.outfits.isEmpty {
                Spacer()
                ProgressView()
                    .tint(Theme.primary)
                Spacer()
            } else {
                OutfitCarousel(
                    outfits: viewModel.outfits,
                    garments: { viewModel.garments(in: $0) },
                    inspiration: { viewModel.inspirationImage(for: $0) },
                    selectedSlot: Binding(
                        get: { viewModel.selectedSlot },
                        set: { viewModel.selectedSlot = $0 }
                    )
                )
                .padding(.top, 8)

                slotChips
                    .padding(.top, 16)

                if viewModel.currentOutfit != nil {
                    reactionRow
                        .padding(.top, 18)
                }

                Spacer(minLength: 12)
            }
        }
    }

    private var slotChips: some View {
        HStack(spacing: 10) {
            ForEach(1...3, id: \.self) { slot in
                let selected = viewModel.selectedSlot == slot
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                        viewModel.selectedSlot = slot
                    }
                } label: {
                    Text("\(slot)")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(selected ? Color.white : Theme.primary)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(selected ? Theme.primary : Theme.highlight))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var reactionRow: some View {
        HStack(spacing: 36) {
            reactionButton(
                symbol: viewModel.currentOutfit?.isLiked == true ? "hand.thumbsup.fill" : "hand.thumbsup",
                label: "Like outfit"
            ) {
                viewModel.toggleLike()
            }
            reactionButton(symbol: "hand.thumbsdown", label: "Dislike outfit") {
                viewModel.dislike()
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func reactionButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Theme.primary)
                .frame(width: Theme.Metrics.tabHighlightWidth, height: Theme.Metrics.tabHighlightHeight)
                .background(Capsule(style: .continuous).fill(Theme.highlight))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            Text("Add a few tops and bottoms in Closet to get outfit ideas")
                .font(.system(size: 16, design: .rounded))
                .foregroundStyle(Theme.primary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)
            Button(action: openCloset) {
                Text("Go to Closet")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Theme.primary))
            }
            .buttonStyle(.plain)
            Spacer()
        }
    }
}

#Preview("Styling") {
    StylingView(viewModel: StylingViewModel(closet: ClosetStore()))
}
