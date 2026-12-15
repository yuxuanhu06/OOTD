import UIKit

protocol InspirationSource {
    func image(for styles: [StyleTag]) -> UIImage?
}

/// Looks up bundled images named `Inspiration/<Style>_01` and so on.
/// A missing image is a nil, and the card draws a pink hanger instead.
struct LocalInspirationSource: InspirationSource {
    func image(for styles: [StyleTag]) -> UIImage? {
        for style in styles {
            let folder = style.rawValue.replacingOccurrences(of: " ", with: "")
            for index in 1...6 {
                let name = String(format: "Inspiration/%@_%02d", folder, index)
                if let image = UIImage(named: name) {
                    return image
                }
            }
        }
        return nil
    }
}
