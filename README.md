# OOTD

I have a lot of clothes, and I like pretty much all of them. Most of them live folded up in my closet, though, so when I'm getting dressed in a hurry I just grab whatever's on top. Some pieces I forget I even own. I end up wearing the same few things over and over while the rest just sit there.

So I'm building a closet app to fix that. It's a SwiftUI app with two pages.

**Closet.** I take a photo of each piece. The app cuts it out of the background and puts it in the right category, like zip hoodies, pants or skirts. Each category is a row I can swipe through, so I can see every pair of jeans I own at once instead of digging through a pile.

**Styling.** Every day it checks the weather and the kind of style I prefer, then looks through recent outfit bloggers, fashion photos and so on for ideas. It only picks looks I can actually put together from my closet, using the same pieces or something close. I get three outfits option per day, and each one shows a small picture of the look it was based on at the corner. If I like one, I tap like, and it learns from that so gradually future picks fit my taste better.

## Demo



## Running it

You need Xcode 16 or newer and iOS 17+. Open `OOTD.xcodeproj` and run the OOTD scheme.

## What works right now

- **Closet:** Take a photo and the app cuts the piece out of the background, then puts it in a row by category: short sleeve, long sleeve, pullover hoodie, zip hoodie, pants, shorts, skirt, dress and accessories. Each row scrolls sideways, and the pink + at the end adds a new piece.
- **Styling:** three outfits a day based on the weather and the styles I picked. Can like an outfit, or dislike it to swap in a new one.

## How it's built

- **iOS app:** Swift, SwiftUI, MVVM with `@Observable` view models, Swift Concurrency (async/await), protocol-based dependency injection
- **On-device computer vision (Apple Vision):** `VNGenerateForegroundInstanceMaskRequest` cuts the piece out of the photo, then `VNClassifyImageRequest` labels it and the labels get mapped to closet categories. Both steps run on the phone, so photos never leave the device.
- **Outfit recommendations:** pulls the day's forecast from the Open-Meteo REST API (CoreLocation for the location) and builds outfits from the closet with a weighted, rule-based recommender. Every like and dislike is logged with the pieces, the category combo and that day's weather, and the weights build up across days, so it keeps leaning toward combos I actually keep.
- **Testing:** XCTest unit tests for the outfit generator, weather parsing and preference filtering

## In progress

LLM re-ranking: the logged likes and dislikes go into the prompt, and the model re-ranks the day's candidate outfits instead of making up new ones, so every suggestion still comes from my real closet.
