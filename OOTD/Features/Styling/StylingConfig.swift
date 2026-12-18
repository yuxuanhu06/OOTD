import Foundation

struct StylingConfig: Decodable, Equatable {
    var fallbackTemperatureC: Double
    var precipitationOuterwearThreshold: Double
    /// Daily high at or below this, in °C, is cold enough for a base layer plus a hoodie.
    var layeringTemperatureMaxC: Double
    var weights: Weights
    var temperatureBands: [TemperatureBand]
    var outerwearCategories: [String]
    var stylePreferences: [String: [String]]
    var weatherCodes: [String: String]

    struct Weights: Decodable, Equatable {
        var likedGarmentBonus: Double
        var likedOutfitBonus: Double
        var dislikedGarmentPenalty: Double
        var sameDayReusePenalty: Double
        var styleCategoryBoost: Double
    }

    struct TemperatureBand: Decodable, Equatable {
        var id: String
        var maxExclusive: Double?
        var minInclusive: Double?
        var maxInclusive: Double?
        var minExclusive: Double?
        var requiredSlots: [[String]]
        var onePieceCategories: [String]?
    }

    static func load(from data: Data) throws -> StylingConfig {
        try JSONDecoder().decode(StylingConfig.self, from: data)
    }

    static func loadBundled() -> StylingConfig {
        guard let url = Bundle.main.url(forResource: "styling_config", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let config = try? load(from: data) else {
            return .fallback
        }
        return config
    }

    func band(forMaximum temperature: Double) -> TemperatureBand? {
        guard !temperatureBands.isEmpty else { return nil }
        if let cold = temperatureBands.first(where: { $0.id == "cold" }),
           let limit = cold.maxExclusive, temperature < limit {
            return cold
        }
        if let cool = temperatureBands.first(where: { $0.id == "cool" }),
           let min = cool.minInclusive, let max = cool.maxInclusive,
           temperature >= min, temperature <= max {
            return cool
        }
        if let mild = temperatureBands.first(where: { $0.id == "mild" }),
           let min = mild.minExclusive, let max = mild.maxInclusive,
           temperature > min, temperature <= max {
            return mild
        }
        if let hot = temperatureBands.first(where: { $0.id == "hot" }),
           let min = hot.minExclusive, temperature > min {
            return hot
        }
        return nil
    }

    func weatherLabel(for code: Int) -> String {
        weatherCodes[String(code)] ?? "Cloudy"
    }

    func boostedCategories(for styles: Set<StyleTag>) -> Set<String> {
        var names: Set<String> = []
        for style in styles {
            for name in stylePreferences[style.rawValue] ?? [] {
                names.insert(name)
            }
        }
        return names
    }

    static let fallback = StylingConfig(
        fallbackTemperatureC: 18,
        precipitationOuterwearThreshold: 60,
        layeringTemperatureMaxC: 20,
        weights: Weights(
            likedGarmentBonus: 3,
            likedOutfitBonus: 5,
            dislikedGarmentPenalty: 0.5,
            sameDayReusePenalty: 2,
            styleCategoryBoost: 1.5
        ),
        temperatureBands: [],
        outerwearCategories: ["zipHoodie", "pulloverHoodie"],
        stylePreferences: [:],
        weatherCodes: ["0": "Clear", "3": "Cloudy", "61": "Rain", "71": "Snow", "95": "Thunderstorm"]
    )
}

struct StyleCreator: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let handle: String?
    let styles: [StyleTag]
}

struct StylePresetFile: Decodable {
    struct Metadata: Decodable {
        var description: String?
    }

    struct RawCreator: Decodable {
        var name: String
        var handle: String?
        var styles: [String]
    }

    var _metadata: Metadata?
    var creators: [RawCreator]

    func parsedCreators() -> [StyleCreator] {
        creators.compactMap { raw in
            let tags = raw.styles.compactMap { StyleTag(rawValue: $0) }
            guard !raw.name.isEmpty, !tags.isEmpty else { return nil }
            return StyleCreator(name: raw.name, handle: raw.handle, styles: tags)
        }
    }
}

enum StylePresetLoader {
    static func load(from data: Data) throws -> [StyleCreator] {
        try JSONDecoder().decode(StylePresetFile.self, from: data).parsedCreators()
    }

    static func loadBundled() -> [StyleCreator] {
        guard
            let url = Bundle.main.url(forResource: "style_presets", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let creators = try? load(from: data)
        else { return [] }
        return creators
    }
}

enum CreatorCatalog {
    enum PageState: Equatable {
        case needsStyles
        case list
    }

    static func pageState(savedStyles: Set<StyleTag>) -> PageState {
        savedStyles.isEmpty ? .needsStyles : .list
    }

    /// Filter, drop duplicates, and rank people who match more saved styles first.
    static func ranked(
        creators: [StyleCreator],
        savedStyles: Set<StyleTag>,
        filter: StyleTag?
    ) -> [StyleCreator] {
        guard !savedStyles.isEmpty else { return [] }
        var seen: Set<String> = []
        var rows: [(creator: StyleCreator, matches: Int)] = []
        for creator in creators {
            guard seen.insert(creator.name).inserted else { continue }
            let overlap = creator.styles.filter { savedStyles.contains($0) }
            guard !overlap.isEmpty else { continue }
            if let filter, !creator.styles.contains(filter) { continue }
            rows.append((creator, overlap.count))
        }
        rows.sort { lhs, rhs in
            if lhs.matches != rhs.matches { return lhs.matches > rhs.matches }
            return lhs.creator.name < rhs.creator.name
        }
        return rows.map(\.creator)
    }
}
