import Foundation
import Observation

/// In-memory styling state for the current launch. Nothing is written to disk.
@MainActor
@Observable
final class StylingStore {
    let config: StylingConfig

    var selectedStyles: Set<StyleTag> = []
    var favoriteCreatorNames: Set<String> = []
    private(set) var liked: [String: [UUID]] = [:]
    private(set) var dislikedSignatures: Set<String> = []
    /// Garment ids behind a signature, so a cancelled like drops its weight at once.
    private var garmentIDsBySignature: [String: [UUID]] = [:]

    private(set) var resolvedDayKey: String?
    private(set) var resolvedClosetCount = -1
    private(set) var outfits: [Outfit] = []
    var weather: DailyWeather?

    init(config: StylingConfig = .loadBundled()) {
        self.config = config
    }

    var history: OutfitHistory {
        OutfitHistory(
            liked: liked,
            dislikedSignatures: dislikedSignatures,
            garmentIDsBySignature: garmentIDsBySignature
        )
    }

    func resolveIfNeeded(
        garments: [Garment],
        weather: DailyWeather,
        date: Date = .now,
        calendar: Calendar = .current
    ) {
        let key = Self.dayKey(date, calendar: calendar)
        if resolvedDayKey == key {
            if outfits.isEmpty, garments.count != resolvedClosetCount {
                fill(garments: garments, weather: weather, date: date, key: key, calendar: calendar)
            } else if weather.isAvailable, self.weather?.isAvailable != true {
                self.weather = weather
            }
            return
        }
        fill(garments: garments, weather: weather, date: date, key: key, calendar: calendar)
    }

    func saveStyles(_ styles: Set<StyleTag>) {
        selectedStyles = styles
    }

    func toggleFavorite(named name: String) {
        if favoriteCreatorNames.contains(name) {
            favoriteCreatorNames.remove(name)
        } else {
            favoriteCreatorNames.insert(name)
        }
    }

    func toggleLike(slotIndex: Int) {
        guard let index = outfits.firstIndex(where: { $0.slotIndex == slotIndex }) else { return }
        let signature = outfits[index].signature
        if liked[signature] != nil {
            liked.removeValue(forKey: signature)
            outfits[index].isLiked = false
        } else {
            let ids = outfits[index].garmentIDs
            liked[signature] = ids
            garmentIDsBySignature[signature] = ids
            dislikedSignatures.remove(signature)
            outfits[index].isLiked = true
            outfits[index].isDislikedHold = false
        }
    }

    /// Dislike the slot. A replacement keeps the other slots. No replacement keeps the card.
    @discardableResult
    func dislike(
        slotIndex: Int,
        garments: [Garment],
        date: Date = .now,
        calendar: Calendar = .current
    ) -> Bool {
        guard let index = outfits.firstIndex(where: { $0.slotIndex == slotIndex }) else { return false }
        let current = outfits[index]
        dislikedSignatures.insert(current.signature)
        garmentIDsBySignature[current.signature] = current.garmentIDs
        liked.removeValue(forKey: current.signature)

        let weather = self.weather ?? .unavailable(fallbackTemperatureC: config.fallbackTemperatureC)
        let replacement = OutfitGenerator.regenerateOutfit(
            slotIndex: slotIndex,
            garments: garments,
            weather: weather,
            preferences: StylingPreferences(styles: selectedStyles),
            history: history,
            existingOutfits: outfits,
            date: date,
            config: config,
            calendar: calendar
        )
        if let replacement {
            outfits[index] = replacement
            return true
        }
        outfits[index].isLiked = false
        outfits[index].isDislikedHold = true
        return false
    }

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private func fill(
        garments: [Garment],
        weather: DailyWeather,
        date: Date,
        key: String,
        calendar: Calendar
    ) {
        let result = OutfitGenerator.generateDailyOutfits(
            garments: garments,
            weather: weather,
            preferences: StylingPreferences(styles: selectedStyles),
            history: history,
            date: date,
            config: config,
            calendar: calendar
        )
        outfits = result.outfits.map { outfit in
            var copy = outfit
            copy.isLiked = liked[outfit.signature] != nil
            return copy
        }
        self.weather = weather
        resolvedDayKey = key
        resolvedClosetCount = garments.count
    }
}
