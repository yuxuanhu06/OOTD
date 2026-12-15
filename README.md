# OOTD

I have a lot of clothes, and I like pretty much all of them. Most of them live folded up in my closet, though, so when I'm getting dressed in a hurry I just grab whatever's on top. Some pieces I forget I even own. I end up wearing the same few things over and over while the rest just sit there.

So I'm building a closet app to fix that. It's a SwiftUI app with two pages.

**Closet.** I take a photo of each piece. The app cuts it out of the background and puts it in the right category, like zip hoodies, pants or skirts. Each category is a row I can swipe through, so I can see every pair of jeans I own at once instead of digging through a pile.

**Styling.** Every day it checks the weather and the kind of style I prefer, then looks through recent outfit bloggers, fashion photos and so on for ideas. It only picks looks I can actually put together from my closet, using the same pieces or something close. I get three outfits option per day, and each one shows a small picture of the look it was based on at the corner. If I like one, I tap like, and it learns from that so gradually future picks fit my taste better.

Right now this repo has: the design system, the custom tab bar, the Closet page, and I'm still working on the Styling page.

## Requirements

- Xcode 16 or newer (the project uses file-system synchronized groups, so files added under `OOTD/` are picked up without editing the project)
- iOS 17.0+ deployment target

## Getting started

Open `OOTD.xcodeproj` and run the `OOTD` scheme. The project file is checked in; if you would rather generate it, `project.yml` describes the same target for [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
xcodegen generate
```

The camera does not exist on the simulator, so the capture button falls back to the system photo picker there. On device it opens the camera and asks for permission using the usage strings declared as `INFOPLIST_KEY_*` build settings.

## Structure

```
OOTD/
  App/            OOTDApp entry point and RootView (tab shell)
  Navigation/     OOTDTab and the custom Instagram-style bottom bar
  DesignSystem/   Colors, metrics, heart wallpaper, dashed divider, line-art glyphs
  Models/         Garment and GarmentCategory
  Services/       Garment processing stub and the in-memory closet store
  Camera/         UIImagePickerController wrapper for capture
  Features/
    Wardrobe/     Page 1: the closet (view, view model, row views)
    Styling/      Page 2: blank placeholder
```

Views are thin, state lives in `@Observable` view models owned by `RootView`, and data access goes through the `GarmentStoring` protocol.

## Design system

| Token | Value | Used for |
| --- | --- | --- |
| `Theme.primary` | `#ED5A8B` | All line art, titles, dashed dividers |
| `Theme.highlight` | `#FDE8EE` | Selected tab capsule, camera button backing, heart wallpaper |
| `Theme.translucentPrimary` | `#ED5A8B` at 15% | Thumbnail borders |
| `Theme.background` | `#FFFFFF` | Base background |

Every icon is a hand-drawn `Path` authored on a shared 100x100 canvas (`UnitCanvasShape`) and stroked at render time, so line weight stays even at any size. There are no image assets in the repository; a garment without a photo falls back to its category glyph.

## Swapping in the real AI pipeline

`GarmentProcessing` is the seam:

```swift
protocol GarmentProcessing {
    func processGarmentImage(_ image: UIImage) async -> (cutoutImage: UIImage, category: GarmentCategory)
}
```

`MockGarmentProcessingService` fakes background removal by redrawing the photo onto a transparent, clipped canvas, and fakes recognition with an aspect-ratio heuristic. Replace it with a Vision-based implementation (`VNGenerateForegroundInstanceMaskRequest`) plus a classifier and inject it into `WardrobeViewModel(store:processor:)`; nothing in the views changes.

## Closet rows

Rows, top to bottom: Short Sleeve, Long Sleeve, Pullover Hoodie, Zip Hoodie, Pants, Shorts, Skirt, Dress, Accessories. The page scrolls vertically when the rows don't fit.

Each row shows its captured garments in capture order (1, 2, 3, ...) followed by a pink "+" block, all the same size. When a row has more blocks than fit on screen, it scrolls horizontally while the category column on the left stays fixed.

`InMemoryGarmentStore` starts empty, so a fresh launch shows only the "+" block in every row. A SwiftData or file-backed store can adopt `GarmentStoring` in its place.
