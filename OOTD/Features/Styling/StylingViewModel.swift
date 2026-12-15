import Observation
import UIKit

@MainActor
@Observable
final class StylingViewModel {
    private let closet: ClosetStore
    let store: StylingStore
    private let weatherService: WeatherService
    private let inspiration: InspirationSource
    private var didFetchWeatherForDay: String?

    var selectedSlot: Int?
    var isDrawerOpen = false
    var showsPreferences = false
    var showsCreators = false

    init(
        closet: ClosetStore,
        store: StylingStore? = nil,
        weatherService: WeatherService? = nil,
        inspiration: InspirationSource? = nil
    ) {
        let store = store ?? StylingStore()
        self.closet = closet
        self.store = store
        self.weatherService = weatherService ?? WeatherService(config: store.config)
        self.inspiration = inspiration ?? LocalInspirationSource()
        self.creatorList = StylePresetLoader.loadBundled()
    }

    private let creatorList: [StyleCreator]

    var outfits: [Outfit] { store.outfits }

    var weatherLine: String {
        store.weather?.summary ?? "Weather unavailable"
    }

    var isEmpty: Bool {
        store.resolvedDayKey != nil && store.outfits.isEmpty
    }

    var currentOutfit: Outfit? {
        if let selectedSlot, let match = store.outfits.first(where: { $0.slotIndex == selectedSlot }) {
            return match
        }
        return store.outfits.first
    }

    var creators: [StyleCreator] { creatorList }

    func onAppear() async {
        let key = StylingStore.dayKey(.now)
        if didFetchWeatherForDay != key {
            didFetchWeatherForDay = key
            let weather = await weatherService.today()
            store.resolveIfNeeded(garments: closet.garments, weather: weather)
        } else {
            let weather = store.weather ?? .unavailable(fallbackTemperatureC: store.config.fallbackTemperatureC)
            store.resolveIfNeeded(garments: closet.garments, weather: weather)
        }
        if selectedSlot == nil || !store.outfits.contains(where: { $0.slotIndex == selectedSlot }) {
            selectedSlot = store.outfits.first?.slotIndex
        }
    }

    func garments(in outfit: Outfit) -> [Garment] {
        outfit.garmentIDs.compactMap { closet.garment(withID: $0) }
    }

    func inspirationImage(for outfit: Outfit) -> UIImage? {
        inspiration.image(for: outfit.styleTags)
    }

    func toggleLike() {
        guard let slot = currentOutfit?.slotIndex else { return }
        store.toggleLike(slotIndex: slot)
    }

    func dislike() {
        guard let slot = currentOutfit?.slotIndex else { return }
        store.dislike(slotIndex: slot, garments: closet.garments)
    }

    func openPreferences() {
        isDrawerOpen = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(280))
            showsPreferences = true
        }
    }

    func openCreators() {
        isDrawerOpen = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(280))
            showsCreators = true
        }
    }

    func saveStyles(_ styles: Set<StyleTag>) {
        store.saveStyles(styles)
        showsPreferences = false
    }
}
