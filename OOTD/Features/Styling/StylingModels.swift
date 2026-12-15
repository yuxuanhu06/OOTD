import Foundation

enum StyleTag: String, CaseIterable, Codable, Hashable, Identifiable {
    case casual = "Casual"
    case streetwear = "Streetwear"
    case minimalist = "Minimalist"
    case athleisure = "Athleisure"
    case preppy = "Preppy"
    case y2k = "Y2K"
    case korean = "Korean"
    case vintage = "Vintage"
    case businessCasual = "Business Casual"
    case boho = "Boho"
    case oldMoney = "Old Money"
    case coquette = "Coquette"

    var id: String { rawValue }
}

enum OutfitGroup: String, Hashable {
    case top
    case outerwear
    case bottom
    case onePiece
    case accessory
}

extension GarmentCategory {
    var outfitGroup: OutfitGroup {
        switch self {
        case .shortSleeve, .longSleeve, .pulloverHoodie:
            return .top
        case .zipHoodie:
            return .outerwear
        case .pants, .shorts, .skirt:
            return .bottom
        case .dress:
            return .onePiece
        case .accessories:
            return .accessory
        }
    }
}

struct Outfit: Identifiable, Equatable {
    let id: UUID
    let slotIndex: Int
    var garmentIDs: [UUID]
    var styleTags: [StyleTag]
    var isLiked: Bool
    /// True when a dislike could not be replaced and the card stays up.
    var isDislikedHold: Bool

    init(
        id: UUID = UUID(),
        slotIndex: Int,
        garmentIDs: [UUID],
        styleTags: [StyleTag],
        isLiked: Bool = false,
        isDislikedHold: Bool = false
    ) {
        self.id = id
        self.slotIndex = slotIndex
        self.garmentIDs = garmentIDs
        self.styleTags = styleTags
        self.isLiked = isLiked
        self.isDislikedHold = isDislikedHold
    }

    var signature: String {
        OutfitSignature.make(garmentIDs)
    }
}

enum OutfitSignature {
    static func make(_ garmentIDs: [UUID]) -> String {
        garmentIDs.map(\.uuidString).sorted().joined(separator: "|")
    }
}

struct OutfitDayResult: Equatable {
    var outfits: [Outfit]
    var isEmptyWardrobe: Bool

    static let empty = OutfitDayResult(outfits: [], isEmptyWardrobe: true)
}

struct DailyWeather: Equatable {
    var highC: Double
    var lowC: Double
    var precipitationProbability: Double
    var weatherCode: Int?
    var label: String?
    var isAvailable: Bool

    static func unavailable(fallbackTemperatureC: Double) -> DailyWeather {
        DailyWeather(
            highC: fallbackTemperatureC,
            lowC: fallbackTemperatureC,
            precipitationProbability: 0,
            weatherCode: nil,
            label: nil,
            isAvailable: false
        )
    }

    var summary: String {
        guard isAvailable else { return "Weather unavailable" }
        let high = Int(highC.rounded())
        let low = Int(lowC.rounded())
        if let label, !label.isEmpty {
            return "\(high)° / \(low)° · \(label)"
        }
        return "\(high)° / \(low)°"
    }
}

struct OutfitHistory: Equatable {
    /// Signature → garment ids, so cancelling a like drops its weight immediately.
    var liked: [String: [UUID]]
    var dislikedSignatures: Set<String>
    var garmentIDsBySignature: [String: [UUID]]

    static let empty = OutfitHistory(liked: [:], dislikedSignatures: [], garmentIDsBySignature: [:])

    func likedGarmentCounts() -> [UUID: Int] {
        var counts: [UUID: Int] = [:]
        for ids in liked.values {
            for id in ids {
                counts[id, default: 0] += 1
            }
        }
        return counts
    }

    func dislikedGarmentCounts() -> [UUID: Int] {
        var counts: [UUID: Int] = [:]
        for signature in dislikedSignatures {
            for id in garmentIDsBySignature[signature] ?? liked[signature] ?? [] {
                counts[id, default: 0] += 1
            }
        }
        return counts
    }
}

struct StylingPreferences: Equatable {
    var styles: Set<StyleTag>
}
