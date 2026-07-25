import Observation

/// Page 2 is intentionally empty for now. The view model exists so the screen
/// has a place to grow into without reshaping the navigation.
@MainActor
@Observable
final class StylingViewModel {
    let title = "Styling"
    let subtitle = "Outfit building lands here."
}
