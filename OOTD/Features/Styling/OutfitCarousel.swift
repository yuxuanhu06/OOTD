import SwiftUI

struct OutfitCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

/// Soft white sheet behind each look. A step more solid than the first pass, still translucent.
enum OutfitCardChrome {
    static let fill = Color.white.opacity(0.66)
    static let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
}

#if DEBUG
enum CollageDebug {
    static var showGuides = false
}
#endif

struct OutfitCardView: View {
    let outfit: Outfit
    let garments: [Garment]
    let inspiration: UIImage?

    private static let layouts = CollageLayoutLoader.loadBundled()

    var body: some View {
        Button(action: {}) {
            GeometryReader { geo in
                collage(in: geo.size)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { OutfitCardChrome.shape.fill(OutfitCardChrome.fill) }
            .overlay {
                GeometryReader { geo in
                    if !outfit.styleTags.isEmpty, let layouts = Self.layouts {
                        let canvas = CollageCanvas.make(
                            cardSize: geo.size,
                            inset: layouts.cardInset,
                            widthOverHeight: layouts.canvasWidthOverHeight
                        )
                        let gapTop = canvas.origin.y + canvas.size.height
                        Text(outfit.styleTags.map(\.rawValue).joined(separator: " · "))
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.primary)
                            .lineLimit(2)
                            .padding(.horizontal, 12)
                            .padding(.top, 4)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .padding(.top, gapTop)
                    }
                }
                .allowsHitTesting(false)
                .clipped()
            }
        }
        .buttonStyle(OutfitCardButtonStyle())
        .accessibilityLabel("Outfit \(outfit.slotIndex)")
    }

    @ViewBuilder
    private func collage(in cardSize: CGSize) -> some View {
        if let layouts = Self.layouts {
            let canvas = CollageCanvas.make(
                cardSize: cardSize,
                inset: layouts.cardInset,
                widthOverHeight: layouts.canvasWidthOverHeight
            )
            let layoutID = CollageAssignment.layoutID(for: garments, slotIndex: outfit.slotIndex)
            let placed = CollageAssignment.backToFront(
                CollageAssignment.placements(garments: garments, layoutID: layoutID, file: layouts),
                layoutID: layoutID,
                file: layouts
            )
            ZStack(alignment: .topLeading) {
                ForEach(placed) { piece in
                    if let slot = layouts.slot(piece.slot, in: layoutID) {
                        pieceView(piece, slot: slot, canvas: canvas)
                    }
                }
                referenceView(layouts.reference, canvas: canvas)
                #if DEBUG
                if CollageDebug.showGuides {
                    guideOverlay(layouts: layouts, canvas: canvas, layoutID: layoutID)
                }
                #endif
            }
        }
    }

    private func pieceView(_ piece: CollagePlacement, slot: CollageSlot, canvas: CollageCanvas) -> some View {
        let rect = canvas.frame(for: slot.rect)
        let image = OpaqueImageCache.image(for: piece.garment)
        return SlotImage(
            image: image,
            title: piece.garment.category.displayName,
            alignTop: CollageSlotKind.alignsToTop(piece.slot)
        )
        .frame(width: rect.width, height: rect.height)
        .position(x: rect.midX, y: rect.midY)
    }

    private func referenceView(_ style: CollageReferenceStyle, canvas: CollageCanvas) -> some View {
        let rect = canvas.frame(for: style.rect)
        let shape = RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)
        return Group {
            if let inspiration {
                Image(uiImage: inspiration)
                    .resizable()
                    .scaledToFill()
            } else {
                shape
                    .fill(Theme.highlight)
                    .overlay {
                        Image(systemName: "hanger")
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(Theme.primary)
                    }
            }
        }
        .frame(width: rect.width, height: rect.height)
        .clipShape(shape)
        .overlay {
            shape.stroke(Color.white, lineWidth: style.borderWidth)
        }
        .shadow(color: .black.opacity(style.shadowOpacity), radius: style.shadowRadius)
        .position(x: rect.midX, y: rect.midY)
        .accessibilityLabel("Outfit reference")
    }

    #if DEBUG
    private func guideOverlay(layouts: CollageLayoutFile, canvas: CollageCanvas, layoutID: Int) -> some View {
        let slots = layouts.slots(for: layoutID)
        return ZStack(alignment: .topLeading) {
            Rectangle()
                .stroke(Color.black.opacity(0.45), lineWidth: 1)
                .frame(width: canvas.size.width, height: canvas.size.height)
                .position(
                    x: canvas.origin.x + canvas.size.width / 2,
                    y: canvas.origin.y + canvas.size.height / 2
                )
            ForEach(slots) { slot in
                guideBox(slot.rect, name: slot.name, canvas: canvas, color: CollageGuideColor.color(for: slot.name))
            }
            guideBox(
                layouts.reference.rect,
                name: "reference",
                canvas: canvas,
                color: .black
            )
        }
    }

    private func guideBox(_ rect: CollageRect, name: String, canvas: CollageCanvas, color: Color) -> some View {
        let frame = canvas.frame(for: rect)
        return ZStack(alignment: .topLeading) {
            Rectangle().stroke(color.opacity(0.9), lineWidth: 1)
            Text(name)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(color)
                .padding(2)
        }
        .frame(width: frame.width, height: frame.height)
        .position(x: frame.midX, y: frame.midY)
    }
    #endif
}

private struct SlotImage: View {
    let image: UIImage?
    let title: String
    let alignTop: Bool

    var body: some View {
        GeometryReader { geo in
            if let image {
                let fitted = fittedSize(image.size, in: geo.size)
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: fitted.width, height: fitted.height)
                    .position(
                        x: geo.size.width / 2,
                        y: alignTop ? fitted.height / 2 : geo.size.height / 2
                    )
            } else {
                Text(title)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.primary)
                    .multilineTextAlignment(.center)
                    .padding(4)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: alignTop ? .top : .center)
            }
        }
    }

    private func fittedSize(_ image: CGSize, in box: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0, box.width > 0, box.height > 0 else { return .zero }
        let scale = min(box.width / image.width, box.height / image.height)
        return CGSize(width: image.width * scale, height: image.height * scale)
    }
}

#if DEBUG
private enum CollageGuideColor {
    static func color(for name: String) -> Color {
        switch name {
        case "top", "singleTop": return .pink
        case "innerTop": return .purple
        case "bottom": return .blue
        case "dress": return .orange
        case "hat": return .green
        case "jewelry": return .yellow
        case "bag": return .mint
        case "footwear": return .teal
        default: return .gray
        }
    }
}
#endif

struct OutfitPlaceholderCard: View {
    var body: some View {
        Text("Not enough clothes to make another combo")
            .font(.system(size: 15, weight: .medium, design: .rounded))
            .foregroundStyle(Theme.primary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { OutfitCardChrome.shape.fill(OutfitCardChrome.fill) }
            .accessibilityLabel("Not enough clothes to make another combo")
    }
}

struct OutfitCarousel: View {
    let outfits: [Outfit]
    let garments: (Outfit) -> [Garment]
    let inspiration: (Outfit) -> UIImage?
    @Binding var selectedSlot: Int?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(1...3, id: \.self) { slot in
                    Group {
                        if let outfit = outfits.first(where: { $0.slotIndex == slot }) {
                            OutfitCardView(
                                outfit: outfit,
                                garments: garments(outfit),
                                inspiration: inspiration(outfit)
                            )
                        } else {
                            OutfitPlaceholderCard()
                        }
                    }
                    .containerRelativeFrame(.horizontal) { width, _ in
                        max(width - 72, 220)
                    }
                    .id(slot)
                    .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                        content
                            .scaleEffect(phase.isIdentity ? 1 : 0.92)
                            .opacity(phase.isIdentity ? 1 : 0.7)
                    }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $selectedSlot)
        .contentMargins(.horizontal, 36, for: .scrollContent)
    }
}
