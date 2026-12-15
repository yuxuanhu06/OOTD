import SwiftUI

struct OutfitCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

/// Soft white sheet behind each look. High enough that the hearts recede, still not solid.
enum OutfitCardChrome {
    static let fill = Color.white.opacity(0.78)
    static let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
}

struct OutfitCardView: View {
    let outfit: Outfit
    let garments: [Garment]
    let inspiration: UIImage?

    var body: some View {
        Button(action: {}) {
            VStack(alignment: .leading, spacing: 12) {
                collage
                if !outfit.styleTags.isEmpty {
                    Text(outfit.styleTags.map(\.rawValue).joined(separator: " · "))
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.primary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background { OutfitCardChrome.shape.fill(OutfitCardChrome.fill) }
        }
        .buttonStyle(OutfitCardButtonStyle())
        .accessibilityLabel("Outfit \(outfit.slotIndex)")
    }

    private var collage: some View {
        GeometryReader { geo in
            let grouped = Dictionary(grouping: garments, by: \.category.outfitGroup)
            let slot = outfit.slotIndex
            ZStack {
                if let piece = grouped[.onePiece]?.first {
                    placed(piece, FlatLay.onePiece(slot), in: geo.size)
                } else {
                    if let outer = grouped[.outerwear]?.first {
                        placed(outer, FlatLay.outerwear(slot), in: geo.size)
                    }
                    if let top = grouped[.top]?.first {
                        placed(top, FlatLay.top(slot), in: geo.size)
                    }
                    if let bottom = grouped[.bottom]?.first {
                        placed(bottom, FlatLay.bottom(slot), in: geo.size)
                    }
                }
                let accessories = grouped[.accessory] ?? []
                let boxes = FlatLay.accessories(slot, skippingFirst: grouped[.outerwear] != nil && slot == 1)
                ForEach(Array(zip(accessories, boxes).enumerated()), id: \.offset) { _, pair in
                    placed(pair.0, pair.1, in: geo.size)
                }
                if let inspiration {
                    inspirationView(inspiration, in: geo.size)
                }
            }
        }
        .frame(height: 360)
    }

    private func placed(_ garment: Garment, _ box: FlatLay.Box, in size: CGSize) -> some View {
        cutout(garment)
            .frame(width: size.width * box.width, height: size.height * box.height)
            .position(
                x: size.width * (box.x + box.width / 2),
                y: size.height * (box.y + box.height / 2)
            )
    }

    private func cutout(_ garment: Garment) -> some View {
        Group {
            if let image = garment.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Text(garment.category.displayName)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.primary)
                    .multilineTextAlignment(.center)
                    .padding(6)
            }
        }
    }

    private func inspirationView(_ image: UIImage, in size: CGSize) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: size.width * 0.22, height: size.width * 0.22)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .position(x: size.width * 0.84, y: size.height * 0.14)
    }
}

/// The three shop-the-look arrangements. Tops and pants never share one line.
private enum FlatLay {
    struct Box {
        var x: CGFloat
        var y: CGFloat
        var width: CGFloat
        var height: CGFloat
    }

    /// Card 1: top upper left, pants lower and a little to the right.
    /// Card 2: top upper center, pants centered underneath.
    /// Card 3: top upper right, pants centered underneath.
    static func top(_ slot: Int) -> Box {
        switch slot {
        case 2: return Box(x: 0.20, y: 0.02, width: 0.42, height: 0.38)
        case 3: return Box(x: 0.50, y: 0.02, width: 0.46, height: 0.40)
        default: return Box(x: 0.04, y: 0.02, width: 0.50, height: 0.42)
        }
    }

    static func bottom(_ slot: Int) -> Box {
        switch slot {
        case 2: return Box(x: 0.30, y: 0.36, width: 0.38, height: 0.58)
        case 3: return Box(x: 0.28, y: 0.38, width: 0.40, height: 0.56)
        default: return Box(x: 0.26, y: 0.40, width: 0.42, height: 0.56)
        }
    }

    static func outerwear(_ slot: Int) -> Box {
        switch slot {
        case 2: return Box(x: 0.54, y: 0.04, width: 0.42, height: 0.36)
        case 3: return Box(x: 0.04, y: 0.04, width: 0.36, height: 0.32)
        default: return Box(x: 0.54, y: 0.06, width: 0.40, height: 0.32)
        }
    }

    static func onePiece(_ slot: Int) -> Box {
        switch slot {
        case 2: return Box(x: 0.26, y: 0.08, width: 0.46, height: 0.80)
        case 3: return Box(x: 0.32, y: 0.10, width: 0.44, height: 0.76)
        default: return Box(x: 0.14, y: 0.10, width: 0.50, height: 0.76)
        }
    }

    static func accessories(_ slot: Int, skippingFirst: Bool) -> [Box] {
        let boxes: [Box]
        switch slot {
        case 2:
            boxes = [
                Box(x: 0.02, y: 0.34, width: 0.26, height: 0.24),
                Box(x: 0.72, y: 0.46, width: 0.24, height: 0.20),
                Box(x: 0.02, y: 0.70, width: 0.24, height: 0.24)
            ]
        case 3:
            boxes = [
                Box(x: 0.02, y: 0.40, width: 0.24, height: 0.18),
                Box(x: 0.02, y: 0.64, width: 0.26, height: 0.26),
                Box(x: 0.72, y: 0.68, width: 0.24, height: 0.24)
            ]
        default:
            boxes = [
                Box(x: 0.62, y: 0.02, width: 0.30, height: 0.22),
                Box(x: 0.66, y: 0.40, width: 0.28, height: 0.16),
                Box(x: 0.02, y: 0.72, width: 0.24, height: 0.24)
            ]
        }
        return skippingFirst ? Array(boxes.dropFirst()) : boxes
    }
}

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
