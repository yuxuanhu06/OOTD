import SwiftUI

/// Full-screen detail page for one closet piece. Edits are made on a draft;
/// Cancel throws them away and Done hands the draft back to be saved.
struct GarmentDetailView: View {
    let onSave: (Garment) -> Void
    let onDelete: (Garment) -> Void
    let onCancel: () -> Void

    @State private var draft: Garment
    @State private var isZoomed = false
    @State private var confirmsDelete = false
    @FocusState private var notesFocused: Bool

    init(
        garment: Garment,
        onSave: @escaping (Garment) -> Void,
        onDelete: @escaping (Garment) -> Void,
        onCancel: @escaping () -> Void
    ) {
        _draft = State(initialValue: garment)
        self.onSave = onSave
        self.onDelete = onDelete
        self.onCancel = onCancel
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        CutoutFrame(height: 360) {
                            if let image = draft.image {
                                ZoomableCutout(image: image, isZoomed: $isZoomed)
                            } else {
                                draft.category.glyph
                                    .stroke(Theme.mutedPrimary, style: Theme.lineArtStroke)
                                    .padding(80)
                            }
                        }

                        CategoryPickerField(category: $draft.category)

                        NotesField(text: $draft.notes, isFocused: $notesFocused)

                        Color.clear
                            .frame(height: 0)
                            .id(Self.notesAnchor)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
                .scrollDisabled(isZoomed)
                .scrollDismissesKeyboard(.interactively)
                .keepsFieldAboveKeyboard(Self.notesAnchor, isFocused: notesFocused, text: draft.notes, proxy: proxy)
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                BottomActionBar {
                    CapsuleActionButton(
                        title: "Delete",
                        fill: Theme.highlight,
                        foreground: Theme.primary
                    ) {
                        confirmsDelete = true
                    }
                    .confirmationDialog(
                        "Delete this piece? This can't be undone.",
                        isPresented: $confirmsDelete,
                        titleVisibility: .visible
                    ) {
                        Button("Delete", role: .destructive) { onDelete(draft) }
                        Button("Cancel", role: .cancel) {}
                    }
                }
            }
            .navigationTitle(draft.category.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                        .tint(Theme.primary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { onSave(draft) }
                        .fontWeight(.bold)
                        .tint(Theme.primary)
                }
            }
        }
        .dismissesKeyboardOnOutsideTap()
    }

    private static let notesAnchor = "notes"
}

/// Pinch to zoom, drag to pan while zoomed, double-tap to reset.
private struct ZoomableCutout: View {
    let image: UIImage
    @Binding var isZoomed: Bool

    @State private var scale: CGFloat = 1
    @State private var settledScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var settledOffset: CGSize = .zero

    private let maxScale: CGFloat = 5

    var body: some View {
        GeometryReader { geometry in
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .padding(16)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .scaleEffect(scale)
                .offset(offset)
                .contentShape(Rectangle())
                .gesture(magnify(in: geometry.size))
                .simultaneousGesture(pan(in: geometry.size), including: scale > 1 ? .all : .subviews)
                .onTapGesture(count: 2) { reset() }
        }
        .accessibilityLabel("Cutout with a transparent background")
        .accessibilityHint("Pinch to zoom. Double-tap to reset.")
    }

    private func magnify(in size: CGSize) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                scale = min(max(settledScale * value.magnification, 1), maxScale)
                offset = clamped(offset, in: size)
                isZoomed = scale > 1
            }
            .onEnded { _ in
                settledScale = scale
                if scale <= 1.01 {
                    reset()
                } else {
                    settledOffset = offset
                }
            }
    }

    private func pan(in size: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                guard scale > 1 else { return }
                let proposed = CGSize(
                    width: settledOffset.width + value.translation.width,
                    height: settledOffset.height + value.translation.height
                )
                offset = clamped(proposed, in: size)
            }
            .onEnded { _ in
                settledOffset = offset
            }
    }

    private func clamped(_ proposed: CGSize, in size: CGSize) -> CGSize {
        let limitX = size.width * (scale - 1) / 2
        let limitY = size.height * (scale - 1) / 2
        return CGSize(
            width: min(max(proposed.width, -limitX), limitX),
            height: min(max(proposed.height, -limitY), limitY)
        )
    }

    private func reset() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            scale = 1
            settledScale = 1
            offset = .zero
            settledOffset = .zero
        }
        isZoomed = false
    }
}
