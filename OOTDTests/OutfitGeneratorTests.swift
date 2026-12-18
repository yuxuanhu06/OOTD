import XCTest
@testable import OOTD

final class OutfitGeneratorTests: XCTestCase {
    private var config: StylingConfig!
    private var calendar: Calendar!
    private let day = Date(timeIntervalSince1970: 1_781_510_400) // 2026-06-15 12:00 UTC

    override func setUpWithError() throws {
        config = try Self.loadConfig()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        self.calendar = calendar
    }

    func testSameDayIsDeterministic() {
        let garments = variety
        let first = generate(garments, high: 30)
        let second = generate(garments, high: 30)
        XCTAssertEqual(first.outfits.map(\.signature), second.outfits.map(\.signature))
        XCTAssertEqual(first.outfits.map(\.slotIndex), [1, 2, 3])
        XCTAssertTrue(first.outfits.allSatisfy { $0.styleTags.isEmpty })
    }

    func testSelectedStylesAreStoredAndEmptySelectionStaysEmpty() {
        let styled = OutfitGenerator.generateDailyOutfits(
            garments: variety,
            weather: forecast(30),
            preferences: StylingPreferences(styles: [.korean, .casual]),
            history: .empty,
            date: day,
            config: config,
            calendar: calendar
        )
        XCTAssertEqual(styled.outfits[0].styleTags, [.casual, .korean])
    }

    func testDislikeReplacesOnlyThatSlotAndBansTheCombo() async {
        await MainActor.run {
            let store = StylingStore(config: config)
            store.resolveIfNeeded(garments: variety, weather: forecast(30), date: day, calendar: calendar)
            let before = store.outfits
            let banned = before[1].signature
            let replaced = store.dislike(slotIndex: 2, garments: variety, date: day, calendar: calendar)
            XCTAssertTrue(replaced)
            XCTAssertEqual(store.outfits[0].id, before[0].id)
            XCTAssertEqual(store.outfits[2].id, before[2].id)
            XCTAssertNotEqual(store.outfits[1].signature, banned)
            XCTAssertTrue(store.dislikedSignatures.contains(banned))
            let again = generate(variety, high: 30, history: store.history)
            XCTAssertFalse(again.outfits.map(\.signature).contains(banned))
        }
    }

    func testDislikeKeepsTheCardWhenNothingElseFits() async {
        await MainActor.run {
            let only = [piece(.shortSleeve, 1), piece(.shorts, 2)]
            let store = StylingStore(config: config)
            store.resolveIfNeeded(garments: only, weather: forecast(30), date: day, calendar: calendar)
            XCTAssertEqual(store.outfits.count, 1)
            let signature = store.outfits[0].signature
            let replaced = store.dislike(slotIndex: 1, garments: only, date: day, calendar: calendar)
            XCTAssertFalse(replaced)
            XCTAssertEqual(store.outfits[0].signature, signature)
            XCTAssertTrue(store.outfits[0].isDislikedHold)
            XCTAssertTrue(store.dislikedSignatures.contains(signature))
        }
    }

    func testTemperatureBandsPickTheConfiguredGroups() {
        let closet = [
            piece(.shortSleeve, 1),
            piece(.longSleeve, 2),
            piece(.pulloverHoodie, 3),
            piece(.zipHoodie, 4),
            piece(.pants, 5),
            piece(.shorts, 6),
            piece(.skirt, 7),
            piece(.dress, 8)
        ]
        assertLayered(
            generate(closet, high: 4),
            closet: closet,
            allowed: ["zipHoodie", "pulloverHoodie", "longSleeve", "pants"],
            count: 2
        )
        assertLayered(
            generate(closet, high: 15),
            closet: closet,
            allowed: ["pulloverHoodie", "longSleeve", "zipHoodie", "pants", "skirt"],
            count: 3
        )
        assertCategories(generate(closet, high: 24), allowed: ["shortSleeve", "longSleeve", "pants", "shorts", "skirt"])
        assertCategories(generate(closet, high: 32), allowed: ["shortSleeve", "shorts", "skirt", "dress"])
    }

    func testColdWeatherWithoutAHoodieStaysOneLayer() {
        let closet = [piece(.longSleeve, 2), piece(.pants, 5)]
        let result = generate(closet, high: 4)
        XCTAssertEqual(result.outfits.count, 1)
        XCTAssertEqual(categories(of: result.outfits[0], in: closet), ["longSleeve", "pants"])
    }

    func testBandBoundariesFollowTheDailyHigh() {
        XCTAssertEqual(config.band(forMaximum: 9.9)?.id, "cold")
        XCTAssertEqual(config.band(forMaximum: 10)?.id, "cool")
        XCTAssertEqual(config.band(forMaximum: 20)?.id, "cool")
        XCTAssertEqual(config.band(forMaximum: 20.1)?.id, "mild")
        XCTAssertEqual(config.band(forMaximum: 27)?.id, "mild")
        XCTAssertEqual(config.band(forMaximum: 27.1)?.id, "hot")
    }

    func testRainPrefersOuterwearWhenSomeExists() {
        let closet = [piece(.shortSleeve, 1), piece(.shorts, 2), piece(.zipHoodie, 3)]
        let rainy = generate(closet, high: 24, precip: 80)
        for outfit in rainy.outfits {
            let categories = categories(of: outfit, in: closet)
            XCTAssertTrue(categories.contains("zipHoodie"))
        }
        let dry = generate(closet, high: 24, precip: 10)
        for outfit in dry.outfits {
            XCTAssertFalse(categories(of: outfit, in: closet).contains("zipHoodie"))
        }
    }

    func testEmptyWardrobeAndSingleComboReuse() {
        XCTAssertTrue(generate([], high: 18).isEmptyWardrobe)
        XCTAssertTrue(generate([piece(.accessories, 1)], high: 18).isEmptyWardrobe)
        let dress = generate([piece(.dress, 1)], high: 32)
        XCTAssertEqual(dress.outfits.count, 1)
        XCTAssertFalse(dress.isEmptyWardrobe)
        let single = generate([piece(.shortSleeve, 1), piece(.shorts, 2)], high: 32)
        XCTAssertEqual(single.outfits.count, 1)
        XCTAssertEqual(single.outfits[0].slotIndex, 1)
    }

    func testWeights() {
        let id = piece(.pants, 1).id
        let plain = OutfitGenerator.weight(
            for: [id],
            categories: ["pants"],
            signature: "plain",
            history: .empty,
            usedCounts: [:],
            boostedCategories: [],
            config: config
        )
        var liked = OutfitHistory.empty
        liked.liked["plain"] = [id]
        liked.garmentIDsBySignature["plain"] = [id]
        let likedScore = OutfitGenerator.weight(
            for: [id],
            categories: ["pants"],
            signature: "plain",
            history: liked,
            usedCounts: [:],
            boostedCategories: [],
            config: config
        )
        var disliked = OutfitHistory.empty
        disliked.dislikedSignatures = ["nope"]
        disliked.garmentIDsBySignature["nope"] = [id]
        let dislikedScore = OutfitGenerator.weight(
            for: [id],
            categories: ["pants"],
            signature: "other",
            history: disliked,
            usedCounts: [:],
            boostedCategories: [],
            config: config
        )
        let reused = OutfitGenerator.weight(
            for: [id],
            categories: ["pants"],
            signature: "plain",
            history: .empty,
            usedCounts: [id: 1],
            boostedCategories: [],
            config: config
        )
        XCTAssertEqual(plain, 1, accuracy: 0.001)
        XCTAssertEqual(likedScore, 1 + 3 + 5, accuracy: 0.001)
        XCTAssertEqual(dislikedScore, 0.5, accuracy: 0.001)
        XCTAssertEqual(reused, 1.0 / 3.0, accuracy: 0.001)
    }

    func testCancellingALikeDropsItsWeightImmediately() async {
        await MainActor.run {
            let store = StylingStore(config: config)
            store.resolveIfNeeded(garments: variety, weather: forecast(30), date: day, calendar: calendar)
            store.toggleLike(slotIndex: 1)
            let id = store.outfits[0].garmentIDs[0]
            XCTAssertEqual(store.history.likedGarmentCounts()[id], 1)
            store.toggleLike(slotIndex: 1)
            XCTAssertNil(store.history.likedGarmentCounts()[id])
        }
    }

    func testStyleSaveDoesNotReshuffleUntilTheNextDay() async {
        await MainActor.run {
            let store = StylingStore(config: config)
            store.resolveIfNeeded(garments: variety, weather: forecast(30), date: day, calendar: calendar)
            let ids = store.outfits.map(\.id)
            store.saveStyles([.korean])
            store.resolveIfNeeded(garments: variety, weather: forecast(30), date: day, calendar: calendar)
            XCTAssertEqual(store.outfits.map(\.id), ids)
            XCTAssertTrue(store.outfits.allSatisfy { $0.styleTags.isEmpty })
            let tomorrow = day.addingTimeInterval(86_400)
            store.resolveIfNeeded(garments: variety, weather: forecast(30), date: tomorrow, calendar: calendar)
            XCTAssertNotEqual(store.outfits.map(\.id), ids)
            XCTAssertEqual(store.outfits[0].styleTags, [.korean])
        }
    }

    func testWeatherCodesAndOpenMeteoDecode() throws {
        XCTAssertEqual(config.weatherLabel(for: 0), "Clear")
        XCTAssertEqual(config.weatherLabel(for: 3), "Cloudy")
        XCTAssertEqual(config.weatherLabel(for: 61), "Rain")
        XCTAssertEqual(config.weatherLabel(for: 71), "Snow")
        XCTAssertEqual(config.weatherLabel(for: 95), "Thunderstorm")
        XCTAssertEqual(config.weatherLabel(for: 999), "Cloudy")

        let json = """
        {"daily":{"time":["2026-06-15"],"temperature_2m_max":[22],"temperature_2m_min":[14],"precipitation_probability_max":[70],"weather_code":[61]}}
        """.data(using: .utf8)!
        let weather = try OpenMeteoDecoder.weather(from: json, config: config)
        XCTAssertEqual(weather.highC, 22, accuracy: 0.001)
        XCTAssertEqual(weather.lowC, 14, accuracy: 0.001)
        XCTAssertEqual(weather.precipitationProbability, 70, accuracy: 0.001)
        XCTAssertEqual(weather.weatherCode, 61)
        XCTAssertEqual(weather.label, "Rain")
        XCTAssertTrue(weather.isAvailable)
        XCTAssertEqual(weather.summary, "22° / 14° · Rain")
        XCTAssertEqual(DailyWeather.unavailable(fallbackTemperatureC: 18).summary, "Weather unavailable")
    }

    func testCreatorFilterSortAndDedupe() throws {
        let creators = [
            StyleCreator(name: "A", handle: nil, styles: [.casual]),
            StyleCreator(name: "Both", handle: nil, styles: [.casual, .korean]),
            StyleCreator(name: "Both", handle: "dup", styles: [.korean]),
            StyleCreator(name: "K", handle: nil, styles: [.korean]),
            StyleCreator(name: "Other", handle: nil, styles: [.boho])
        ]
        XCTAssertEqual(CreatorCatalog.pageState(savedStyles: []), .needsStyles)
        XCTAssertTrue(CreatorCatalog.ranked(creators: creators, savedStyles: [], filter: nil).isEmpty)
        let ranked = CreatorCatalog.ranked(creators: creators, savedStyles: [.casual, .korean], filter: nil)
        XCTAssertEqual(ranked.map(\.name), ["Both", "A", "K"])
        let korean = CreatorCatalog.ranked(creators: creators, savedStyles: [.casual, .korean], filter: .korean)
        XCTAssertEqual(korean.map(\.name), ["Both", "K"])

        let file = try StylePresetLoader.load(from: Data(contentsOf: Self.resourceURL("style_presets")))
        for style in StyleTag.allCases {
            let count = file.filter { $0.styles.contains(style) }.count
            XCTAssertGreaterThanOrEqual(count, 4, style.rawValue)
            XCTAssertLessThanOrEqual(count, 6, style.rawValue)
        }
    }

    private var variety: [Garment] {
        [
            piece(.shortSleeve, 11), piece(.shortSleeve, 12), piece(.shortSleeve, 13),
            piece(.shorts, 21), piece(.shorts, 22), piece(.shorts, 23)
        ]
    }

    private func generate(
        _ garments: [Garment],
        high: Double,
        precip: Double = 0,
        history: OutfitHistory = .empty
    ) -> OutfitDayResult {
        OutfitGenerator.generateDailyOutfits(
            garments: garments,
            weather: forecast(high, precip: precip),
            preferences: StylingPreferences(styles: []),
            history: history,
            date: day,
            config: config,
            calendar: calendar
        )
    }

    private func forecast(_ high: Double, precip: Double = 0) -> DailyWeather {
        DailyWeather(
            highC: high,
            lowC: high - 6,
            precipitationProbability: precip,
            weatherCode: 0,
            label: "Clear",
            isAvailable: true
        )
    }

    private func piece(_ category: GarmentCategory, _ n: Int) -> Garment {
        Garment(
            id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))!,
            category: category
        )
    }

    private func categories(of outfit: Outfit, in garments: [Garment]) -> Set<String> {
        Set(outfit.garmentIDs.compactMap { id in
            garments.first { $0.id == id }?.category.rawValue
        })
    }

    private func assertLayered(
        _ result: OutfitDayResult,
        closet: [Garment],
        allowed: Set<String>,
        count: Int
    ) {
        XCTAssertEqual(result.outfits.count, count)
        for outfit in result.outfits {
            let names = categories(of: outfit, in: closet)
            XCTAssertTrue(names.isSubset(of: allowed), "\(names) is outside \(allowed)")
            XCTAssertTrue(names.contains("longSleeve"))
            XCTAssertTrue(names.contains("zipHoodie") || names.contains("pulloverHoodie"))
            XCTAssertEqual(names.count, 3)
        }
    }

    private func assertCategories(_ result: OutfitDayResult, allowed: Set<String>) {
        let closet = [
            piece(.shortSleeve, 1),
            piece(.longSleeve, 2),
            piece(.pulloverHoodie, 3),
            piece(.zipHoodie, 4),
            piece(.pants, 5),
            piece(.shorts, 6),
            piece(.skirt, 7),
            piece(.dress, 8)
        ]
        XCTAssertEqual(result.outfits.count, 3)
        for outfit in result.outfits {
            let names = categories(of: outfit, in: closet)
            XCTAssertTrue(names.isSubset(of: allowed), "\(names) is outside \(allowed)")
            if names.contains("dress") {
                XCTAssertEqual(names, ["dress"])
            }
        }
    }

    private static func resourceURL(_ name: String) throws -> URL {
        let bundles = [Bundle.main, Bundle(for: OutfitGeneratorTests.self)]
        for bundle in bundles {
            if let url = bundle.url(forResource: name, withExtension: "json") {
                return url
            }
        }
        throw NSError(
            domain: "OOTDTests",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Missing \(name).json in \(bundles.map(\.bundlePath))"]
        )
    }

    private static func loadConfig() throws -> StylingConfig {
        try StylingConfig.load(from: Data(contentsOf: resourceURL("styling_config")))
    }
}
