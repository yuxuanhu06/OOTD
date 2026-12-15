import SwiftUI

struct StylingDrawer: View {
    let onPreferences: () -> Void
    let onCreators: () -> Void
    let onClose: () -> Void
    @State private var drag: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                Color.clear
                    .frame(width: geo.size.width * 0.25)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onClose)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Settings")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.primary)
                        .padding(.top, 24)
                        .padding(.bottom, 12)

                    drawerRow("Preferences", action: onPreferences)
                    drawerRow("Favorite Creators", action: onCreators)
                    Spacer()
                }
                .padding(.horizontal, 22)
                .frame(width: geo.size.width * 0.75)
                .frame(maxHeight: .infinity)
                .background {
                    UnevenRoundedRectangle(
                        topLeadingRadius: 28,
                        bottomLeadingRadius: 28,
                        bottomTrailingRadius: 0,
                        topTrailingRadius: 0,
                        style: .continuous
                    )
                    .fill(Theme.highlight)
                }
                .offset(x: max(drag, 0))
                .gesture(
                    DragGesture(minimumDistance: 12)
                        .onChanged { value in
                            drag = value.translation.width
                        }
                        .onEnded { value in
                            if value.translation.width > 90 {
                                drag = 0
                                onClose()
                            } else {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) {
                                    drag = 0
                                }
                            }
                        }
                )
            }
        }
    }

    private func drawerRow(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(Theme.primary)
            .padding(.vertical, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct PreferencesView: View {
    let saved: Set<StyleTag>
    let onCancel: () -> Void
    let onSave: (Set<StyleTag>) -> Void

    @State private var draft: Set<StyleTag>

    init(saved: Set<StyleTag>, onCancel: @escaping () -> Void, onSave: @escaping (Set<StyleTag>) -> Void) {
        self.saved = saved
        self.onCancel = onCancel
        self.onSave = onSave
        _draft = State(initialValue: saved)
    }

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(StyleTag.allCases) { style in
                        styleChip(style)
                    }
                }
                .padding(20)
            }
            .background(Theme.background)
            .navigationTitle("Preferences")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 12) {
                    Button("Cancel", action: onCancel)
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                    CapsuleActionButton(title: "Save") {
                        onSave(draft)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .background(Theme.background)
            }
        }
    }

    private func styleChip(_ style: StyleTag) -> some View {
        let selected = draft.contains(style)
        return Button {
            if selected {
                draft.remove(style)
            } else {
                draft.insert(style)
            }
        } label: {
            Text(style.rawValue)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(selected ? Color.white : Theme.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(selected ? Theme.primary : Theme.highlight)
                }
        }
        .buttonStyle(.plain)
    }
}

struct FavoriteCreatorsView: View {
    let creators: [StyleCreator]
    let savedStyles: Set<StyleTag>
    let favoriteNames: Set<String>
    let onToggle: (String) -> Void
    let onChooseStyles: () -> Void
    let onClose: () -> Void

    @State private var filter: StyleTag?

    var body: some View {
        NavigationStack {
            Group {
                if CreatorCatalog.pageState(savedStyles: savedStyles) == .needsStyles {
                    needsStyles
                } else {
                    creatorList
                }
            }
            .background(Theme.background)
            .navigationTitle("Favorite Creators")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", action: onClose)
                        .foregroundStyle(Theme.primary)
                }
            }
        }
    }

    private var needsStyles: some View {
        VStack(spacing: 16) {
            Text("Pick a few styles first, then you can browse creators who wear them.")
                .font(.system(size: 16, design: .rounded))
                .foregroundStyle(Theme.primary)
                .multilineTextAlignment(.center)
            Button("Choose styles", action: onChooseStyles)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
                .background(Capsule().fill(Theme.primary))
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var creatorList: some View {
        let rows = CreatorCatalog.ranked(creators: creators, savedStyles: savedStyles, filter: filter)
        return VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    filterChip(title: "All", selected: filter == nil) { filter = nil }
                    ForEach(savedStyles.sorted { $0.rawValue < $1.rawValue }) { style in
                        filterChip(title: style.rawValue, selected: filter == style) {
                            filter = style
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { creator in
                        creatorRow(creator)
                    }
                }
            }
        }
    }

    private func filterChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(selected ? Color.white : Theme.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(selected ? Theme.primary : Theme.highlight))
        }
        .buttonStyle(.plain)
    }

    private func creatorRow(_ creator: StyleCreator) -> some View {
        let favorite = favoriteNames.contains(creator.name)
        return Button {
            onToggle(creator.name)
        } label: {
            HStack(spacing: 14) {
                Text(monogram(creator.name))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primary)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(Theme.highlight))
                VStack(alignment: .leading, spacing: 2) {
                    Text(creator.name)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                    Text(creator.styles.map(\.rawValue).joined(separator: " · "))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.mutedPrimary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: favorite ? "heart.fill" : "heart")
                    .foregroundStyle(Theme.primary)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .foregroundStyle(Theme.primary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func monogram(_ name: String) -> String {
        let letters = name.split(separator: " ").prefix(2).compactMap(\.first)
        return String(letters).uppercased()
    }
}
