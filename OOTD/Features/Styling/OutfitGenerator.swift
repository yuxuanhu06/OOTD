import Foundation

/// Deterministic outfit picker. Same inputs always return the same outfits.
enum OutfitGenerator {
    static func generateDailyOutfits(
        garments: [Garment],
        weather: DailyWeather,
        preferences: StylingPreferences,
        history: OutfitHistory,
        date: Date,
        config: StylingConfig,
        calendar: Calendar = .current
    ) -> OutfitDayResult {
        let pool = candidatePool(garments: garments, weather: weather, config: config)
        guard !pool.isEmpty else { return .empty }

        var chosen: [Outfit] = []
        var used: [UUID: Int] = [:]
        for slot in 1...3 {
            // A closet that can only make one combo stays one combo.
            // Empty later slots are filled by the page, not by a copy.
            guard let outfit = pick(
                slotIndex: slot,
                pool: pool,
                preferences: preferences,
                history: history,
                usedCounts: used,
                blockedSignatures: history.dislikedSignatures.union(chosen.map(\.signature)),
                allowReuse: false,
                date: date,
                config: config,
                calendar: calendar
            ) else { break }
            chosen.append(outfit)
            for id in outfit.garmentIDs {
                used[id, default: 0] += 1
            }
        }
        guard !chosen.isEmpty else { return .empty }
        return OutfitDayResult(outfits: chosen, isEmptyWardrobe: false)
    }

    /// A replacement for one slot. Returns nil when every remaining combo is banned.
    /// Does not modify `existingOutfits`.
    static func regenerateOutfit(
        slotIndex: Int,
        garments: [Garment],
        weather: DailyWeather,
        preferences: StylingPreferences,
        history: OutfitHistory,
        existingOutfits: [Outfit],
        date: Date,
        config: StylingConfig,
        calendar: Calendar = .current
    ) -> Outfit? {
        let pool = candidatePool(garments: garments, weather: weather, config: config)
        guard !pool.isEmpty else { return nil }
        let others = existingOutfits.filter { $0.slotIndex != slotIndex }
        var used: [UUID: Int] = [:]
        for outfit in others {
            for id in outfit.garmentIDs {
                used[id, default: 0] += 1
            }
        }
        let otherSignatures = Set(others.map(\.signature))
        return pick(
            slotIndex: slotIndex,
            pool: pool,
            preferences: preferences,
            history: history,
            usedCounts: used,
            blockedSignatures: history.dislikedSignatures.union(otherSignatures),
            allowReuse: false,
            date: date,
            config: config,
            calendar: calendar
        )
    }

    static func weight(
        for garmentIDs: [UUID],
        categories: [String],
        signature: String,
        history: OutfitHistory,
        usedCounts: [UUID: Int],
        boostedCategories: Set<String>,
        config: StylingConfig
    ) -> Double {
        let likedCounts = history.likedGarmentCounts()
        let dislikedCounts = history.dislikedGarmentCounts()
        var score = 1.0
        for (id, category) in zip(garmentIDs, categories) {
            let likes = likedCounts[id] ?? 0
            if likes > 0 {
                score += config.weights.likedGarmentBonus * Double(likes)
            }
            if (dislikedCounts[id] ?? 0) > 0 {
                score *= config.weights.dislikedGarmentPenalty
            }
            let reuse = usedCounts[id] ?? 0
            if reuse > 0 {
                score /= 1 + config.weights.sameDayReusePenalty * Double(reuse)
            }
            if boostedCategories.contains(category) {
                score += config.weights.styleCategoryBoost
            }
        }
        if history.liked[signature] != nil {
            score += config.weights.likedOutfitBonus
        }
        return max(score, 0.0001)
    }

    // MARK: - Picking

    private struct Candidate {
        var garments: [Garment]
        var signature: String
        var weight: Double
    }

    private static func pick(
        slotIndex: Int,
        pool: [[Garment]],
        preferences: StylingPreferences,
        history: OutfitHistory,
        usedCounts: [UUID: Int],
        blockedSignatures: Set<String>,
        allowReuse: Bool,
        date: Date,
        config: StylingConfig,
        calendar: Calendar
    ) -> Outfit? {
        let boosted = config.boostedCategories(for: preferences.styles)
        let tags = preferences.styles.sorted { $0.rawValue < $1.rawValue }
        var candidates: [Candidate] = []
        var seen: Set<String> = []
        for combo in pool {
            let ids = combo.map(\.id)
            let signature = OutfitSignature.make(ids)
            guard seen.insert(signature).inserted else { continue }
            guard !blockedSignatures.contains(signature) else { continue }
            let score = weight(
                for: ids,
                categories: combo.map(\.category.rawValue),
                signature: signature,
                history: history,
                usedCounts: usedCounts,
                boostedCategories: boosted,
                config: config
            )
            candidates.append(Candidate(garments: combo, signature: signature, weight: score))
        }
        guard !candidates.isEmpty else { return nil }
        candidates.sort { $0.signature < $1.signature }

        let salt: UInt64 = allowReuse ? 0 : 1
        var rng = SeededGenerator(seed: seed(date: date, slot: slotIndex, salt: salt, calendar: calendar))
        guard let chosen = weightedPick(candidates, using: &rng) else { return nil }
        let liked = history.liked[chosen.signature] != nil
        return Outfit(
            slotIndex: slotIndex,
            garmentIDs: chosen.garments.map(\.id),
            styleTags: tags,
            isLiked: liked
        )
    }

    private static func weightedPick(_ candidates: [Candidate], using rng: inout SeededGenerator) -> Candidate? {
        let total = candidates.reduce(0) { $0 + $1.weight }
        guard total > 0 else { return nil }
        var draw = rng.unit() * total
        for candidate in candidates {
            draw -= candidate.weight
            if draw <= 0 { return candidate }
        }
        return candidates.last
    }

    static func seed(date: Date, slot: Int, salt: UInt64 = 0, calendar: Calendar = .current) -> UInt64 {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        var hash: UInt64 = 14_695_981_039_346_656_037
        for value in [parts.year ?? 0, parts.month ?? 0, parts.day ?? 0, slot] {
            hash ^= UInt64(value)
            hash &*= 1_099_511_628_211
        }
        hash ^= salt &* 0x9E37_79B9_7F4A_7C15
        return hash == 0 ? 0xA5A5_A5A5_A5A5_A5A5 : hash
    }

    // MARK: - Candidates

    private static func candidatePool(
        garments: [Garment],
        weather: DailyWeather,
        config: StylingConfig
    ) -> [[Garment]] {
        let bandCombos = weatherBandCombos(garments: garments, weather: weather, config: config)
        let base = bandCombos.isEmpty ? structuralCombos(garments) : bandCombos
        guard !base.isEmpty else { return [] }
        guard shouldLayer(weather, config: config) else { return base }
        let layered = layeredCombos(garments: garments, weather: weather, config: config)
        return layered.isEmpty ? base : layered
    }

    /// Rain, or a daily high at or below the layering line, can take a base layer and a hoodie.
    private static func shouldLayer(_ weather: DailyWeather, config: StylingConfig) -> Bool {
        weather.precipitationProbability > config.precipitationOuterwearThreshold
            || weather.highC <= config.layeringTemperatureMaxC
    }

    private static func weatherBandCombos(
        garments: [Garment],
        weather: DailyWeather,
        config: StylingConfig
    ) -> [[Garment]] {
        guard let band = config.band(forMaximum: weather.highC) else { return [] }
        var combos = cartesian(band.requiredSlots.map { pool($0, in: garments) })
        if let names = band.onePieceCategories {
            for piece in pool(names, in: garments) {
                combos.append([piece])
            }
        }
        return combos
    }

    /// Any top or outerwear with a bottom, or a dress. Used when the weather
    /// band's categories are missing, and to decide the empty state.
    private static func structuralCombos(_ garments: [Garment]) -> [[Garment]] {
        let uppers = garments.filter {
            $0.category.outfitGroup == .top || $0.category.outfitGroup == .outerwear
        }
        let bottoms = garments.filter { $0.category.outfitGroup == .bottom }
        var combos: [[Garment]] = []
        for upper in uppers {
            for bottom in bottoms {
                combos.append([upper, bottom])
            }
        }
        for dress in garments where dress.category == .dress {
            combos.append([dress])
        }
        return combos
    }

    /// Inner top + hoodie + bottom. Dresses stay a single piece.
    /// Empty when the closet cannot make that pair, so the caller keeps the one-layer combos.
    private static func layeredCombos(
        garments: [Garment],
        weather: DailyWeather,
        config: StylingConfig
    ) -> [[Garment]] {
        let innerNames = ["shortSleeve", "longSleeve"]
        let band = config.band(forMaximum: weather.highC)
        let inners: [Garment]
        let outers: [Garment]
        let bottoms: [Garment]
        if let band, let upper = band.requiredSlots.first {
            let fromBand = pool(upper.filter { innerNames.contains($0) }, in: garments)
            inners = fromBand.isEmpty ? pool(innerNames, in: garments) : fromBand
            let bandOuters = pool(upper.filter { config.outerwearCategories.contains($0) }, in: garments)
            let raining = weather.precipitationProbability > config.precipitationOuterwearThreshold
            if bandOuters.isEmpty || raining {
                let anyOuter = pool(config.outerwearCategories, in: garments)
                outers = anyOuter.isEmpty ? bandOuters : anyOuter
            } else {
                outers = bandOuters
            }
            let bottomNames = band.requiredSlots.dropFirst().first ?? []
            bottoms = pool(Array(bottomNames), in: garments)
        } else {
            inners = pool(innerNames, in: garments)
            outers = pool(config.outerwearCategories, in: garments)
            bottoms = garments.filter { CollageSlotKind.isBottom($0.category) }
        }

        guard !inners.isEmpty, !outers.isEmpty, !bottoms.isEmpty else { return [] }
        var combos: [[Garment]] = []
        for inner in inners {
            for outer in outers where outer.id != inner.id {
                for bottom in bottoms {
                    combos.append([inner, outer, bottom])
                }
            }
        }
        guard !combos.isEmpty else { return [] }
        if let names = band?.onePieceCategories {
            for piece in pool(names, in: garments) {
                combos.append([piece])
            }
        }
        return combos
    }

    private static func pool(_ names: [String], in garments: [Garment]) -> [Garment] {
        let allowed = Set(names)
        return garments
            .filter { allowed.contains($0.category.rawValue) }
            .sorted { $0.id.uuidString < $1.id.uuidString }
    }

    private static func cartesian(_ slots: [[Garment]]) -> [[Garment]] {
        guard !slots.isEmpty, slots.allSatisfy({ !$0.isEmpty }) else { return [] }
        var result: [[Garment]] = [[]]
        for slot in slots {
            result = result.flatMap { partial in
                slot.map { partial + [$0] }
            }
        }
        return result
    }
}

/// SplitMix64. Same seed, same sequence, on every device.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func unit() -> Double {
        Double(next() >> 11) / Double(1 << 53)
    }
}
