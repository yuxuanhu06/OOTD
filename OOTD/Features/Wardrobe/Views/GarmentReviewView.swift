import SwiftUI

/// Full-screen add page: confirm the cutout's category and notes before it is
/// filed in the closet.
///
/// The camera path fills `recognizedCategory` with what Vision guessed.
/// A row's pink plus leaves that nil and starts on the row's own category.
struct GarmentReviewView: View {
    @Bindable var review: GarmentReview
    let onSave: () -> Void
    let onCancel: () -> Void

    @FocusState private var notesFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        CutoutFrame(height: 320) {
                            Image(uiImage: review.image)
                                .resizable()
                                .scaledToFit()
                                .padding(16)
                        }
                        .accessibilityLabel("Cutout with a transparent background")

                        Button {
                            review.image = review.image.rotated90Clockwise()
                        } label: {
                            Label("Rotate", systemImage: "rotate.right")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Theme.primary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background {
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(Theme.highlight)
                                }
                        }
                        .buttonStyle(.plain)

                        copy

                        CategoryPickerField(category: $review.category)

                        NotesField(text: $review.notes, isFocused: $notesFocused)

                        Color.clear
                            .frame(height: 0)
                            .id(Self.notesAnchor)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
                .keepsFieldAboveKeyboard(Self.notesAnchor, isFocused: notesFocused, text: review.notes, proxy: proxy)
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                BottomActionBar {
                    CapsuleActionButton(title: "Add", action: onSave)
                }
            }
            .navigationTitle("Check this piece")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                        .tint(Theme.primary)
                }
            }
        }
        .dismissesKeyboardOnOutsideTap()
    }

    private static let notesAnchor = "notes"

    @ViewBuilder
    private var copy: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let recognized = review.recognizedCategory {
                Text("Recognized as \(recognized.displayName).")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primary)
                Text("This will be added as \(review.category.displayName). Pick another category if it isn’t right.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.primary.opacity(0.85))
            } else {
                Text("This will be added as \(review.category.displayName).")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primary)
                Text("Change the category if it belongs in a different row.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.primary.opacity(0.85))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
