import SwiftUI
import UIKit

/// Category menu used by the add page and the detail page.
struct CategoryPickerField: View {
    @Binding var category: GarmentCategory

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel("Category")

            Picker("Category", selection: $category) {
                ForEach(GarmentCategory.allCases) { category in
                    Text(category.displayName).tag(category)
                }
            }
            .pickerStyle(.menu)
            .tint(Theme.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.highlight)
            }
        }
    }
}

/// Multi-line notes input shared by the add page and the detail page.
struct NotesField: View {
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel("Notes")

            TextField(
                "Notes",
                text: $text,
                prompt: Text("Brand, size, how to wash and care…")
                    .foregroundStyle(Theme.primary.opacity(0.45)),
                axis: .vertical
            )
            .lineLimit(3...)
            .focused(isFocused)
            .font(.system(size: 16))
            .foregroundStyle(Color.primary)
            .tint(Theme.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.highlight)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        isFocused.wrappedValue ? Theme.primary : Theme.translucentPrimary,
                        lineWidth: isFocused.wrappedValue ? 1.5 : 1
                    )
            }
        }
    }
}

struct FieldLabel: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.primary.opacity(0.7))
    }
}

/// Full-width capsule used for the bottom action on both pages.
struct CapsuleActionButton: View {
    let title: String
    var fill: Color = Theme.primary
    var foreground: Color = .white
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(foreground)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Capsule().fill(fill))
        }
        .buttonStyle(.plain)
    }
}

/// White bar pinned to the bottom of a full-screen page.
struct BottomActionBar<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background {
                Theme.background
                    .overlay(alignment: .top) {
                        Rectangle().fill(Theme.hairline).frame(height: 0.5)
                    }
                    .ignoresSafeArea(edges: .bottom)
            }
    }
}

/// Light checkerboard so a transparent cutout reads as transparent.
struct Checkerboard: View {
    var body: some View {
        Canvas { context, size in
            let cell: CGFloat = 14
            var row = 0
            var y: CGFloat = 0
            while y < size.height {
                var column = 0
                var x: CGFloat = 0
                while x < size.width {
                    if (row + column).isMultiple(of: 2) {
                        let rect = CGRect(x: x, y: y, width: cell, height: cell)
                        context.fill(Path(rect), with: .color(Color(white: 0.93)))
                    }
                    x += cell
                    column += 1
                }
                y += cell
                row += 1
            }
        }
        .background(Color.white)
    }
}

/// Rounded checkerboard frame around a cutout.
struct CutoutFrame<Content: View>: View {
    var height: CGFloat
    @ViewBuilder var content: () -> Content

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
    }

    var body: some View {
        ZStack {
            Checkerboard()
            content()
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(Theme.translucentPrimary, lineWidth: 1)
        }
    }
}

extension UIImage {
    /// 90° clockwise, used on the add page when a flat-lay still looks tilted.
    func rotated90Clockwise() -> UIImage {
        let size = CGSize(width: self.size.height, height: self.size.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            ctx.cgContext.translateBy(x: size.width / 2, y: size.height / 2)
            ctx.cgContext.rotate(by: .pi / 2)
            draw(in: CGRect(
                x: -self.size.width / 2,
                y: -self.size.height / 2,
                width: self.size.width,
                height: self.size.height
            ))
        }
    }
}

extension View {
    /// Resigns the keyboard on a tap anywhere outside a text input, without
    /// stealing taps from buttons, menus or the text field itself.
    func dismissesKeyboardOnOutsideTap() -> some View {
        background(KeyboardDismissTapInstaller())
    }

    /// Scrolls `anchor` above the keyboard while the field is focused: on
    /// focus, as the text grows, and whenever the keyboard frame changes.
    func keepsFieldAboveKeyboard(
        _ anchor: some Hashable,
        isFocused: Bool,
        text: String,
        proxy: ScrollViewProxy
    ) -> some View {
        modifier(KeepFieldAboveKeyboard(anchor: AnyHashable(anchor), isFocused: isFocused, text: text, proxy: proxy))
    }
}

private struct KeepFieldAboveKeyboard: ViewModifier {
    let anchor: AnyHashable
    let isFocused: Bool
    let text: String
    let proxy: ScrollViewProxy

    func body(content: Content) -> some View {
        content
            .onChange(of: isFocused) { _, focused in
                if focused { scroll(after: .milliseconds(250)) }
            }
            .onChange(of: text) { _, _ in
                if isFocused { scroll(after: .zero) }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidChangeFrameNotification)) { _ in
                if isFocused { scroll(after: .zero) }
            }
    }

    private func scroll(after delay: Duration) {
        Task { @MainActor in
            if delay > .zero { try? await Task.sleep(for: delay) }
            withAnimation(.easeOut(duration: 0.25)) {
                proxy.scrollTo(anchor, anchor: .bottom)
            }
        }
    }
}

private struct KeyboardDismissTapInstaller: UIViewRepresentable {
    func makeUIView(context: Context) -> InstallerView {
        InstallerView()
    }

    func updateUIView(_ uiView: InstallerView, context: Context) {}

    final class InstallerView: UIView, UIGestureRecognizerDelegate {
        private weak var installedWindow: UIWindow?
        private lazy var recognizer: UITapGestureRecognizer = {
            let tap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
            tap.cancelsTouchesInView = false
            tap.delegate = self
            return tap
        }()

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            installedWindow?.removeGestureRecognizer(recognizer)
            installedWindow = window
            window?.addGestureRecognizer(recognizer)
        }

        @objc private func dismissKeyboard() {
            installedWindow?.endEditing(true)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            var view = touch.view
            while let current = view {
                if current is UITextView || current is UITextField { return false }
                view = current.superview
            }
            return true
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }
}
