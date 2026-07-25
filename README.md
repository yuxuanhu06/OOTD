# OOTD

A native SwiftUI closet app in a pink-and-white theme. This repository holds the app's foundation: the design system, the custom bottom tab bar, the closet page, and a placeholder styling page.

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

Likewise, `InMemoryGarmentStore` seeds a sample closet so the layout renders before the first capture. A SwiftData or file-backed store can adopt `GarmentStoring` in its place.
