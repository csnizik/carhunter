# Carhunter

Personal macOS menu bar app that searches used-car listings twice daily and sends one daily report notification. Built for CS. Native SwiftUI, no server, no Electron; all data stays on the Mac.

## What it does

- Lives in the menu bar (car icon) so you can see it is running. Icon changes while a search is in flight and on error.
- Searches the MarketCheck inventory API on a schedule (default 6:30 AM and 6:30 PM local) for every enabled watchlist vehicle at every enabled location.
- Tracks every listing it has seen in a local store, so it knows what is new, what dropped in price, and what disappeared.
- Sends one notification per day (default 8:00 AM) summarizing new listings, price drops, and the best deal. Clicking it opens the full report window.
- Deal scoring: each active listing is compared to the median price of the other active listings for the same watchlist entry; listings at or below median minus the threshold (default 8%) get a "below median" badge.
- Settings panel: add/remove vehicles (any year/make/model, optional trim substring, cylinders, mileage/price caps, one-owner and clean-title requirements), add/remove locations (ZIP + radius), change schedule times, manage the API key, toggle private-party searches, launch at login.
- Searches missed while the Mac was asleep or the app was closed run as soon as the app is back and awake. The app cannot search while the Mac is asleep or powered off; that is a macOS reality, not a bug.

## Seeded defaults

2018 Toyota Avalon and 2018 Toyota Highlander (6-cylinder), under 50,000 miles, under $22,500 asking, one owner, clean title, within 30 miles of Mandeville LA (70448), Gulfport MS (39501), and Mobile AL (36602). Change any of it in Settings.

## Setup

1. Get a free MarketCheck API key: https://developers.marketcheck.com/sign-up (free tier: 500 calls/month, 100-mile radius cap).
2. Build and install:

```
./build.sh
rm -rf /Applications/Carhunter.app && cp -R dist/Carhunter.app /Applications/
open /Applications/Carhunter.app
```

3. Allow notifications when macOS asks.
4. Menu bar car icon > Settings... > API tab > paste the key > Save Key. The key is stored in your macOS Keychain only.
5. Menu bar > Run Search Now to verify, then Show Report.
6. Settings > General > Launch at login (app must be in /Applications).

Requires macOS 13+, Xcode to build. Run the app from the built bundle; `swift run` produces a bare binary with no bundle identity, so notifications are disabled in that mode.

## API budget (free tier: 500 calls/month)

One call per enabled vehicle per enabled location per run (more only if a single search returns over 50 listings). Default config: 2 vehicles x 3 locations x 2 runs/day = 12 calls/day, roughly 370/month. The menu and the Settings API tab show the running monthly count.

Private-party (FSBO) searches are OFF by default for two reasons: MarketCheck bills that endpoint at a premium and it may reject free-tier keys, and turning it on doubles usage past the free cap at the default schedule. If the endpoint rejects the key, the app disables it automatically and says so in Settings.

## Honest limitations

- Coverage is MarketCheck's aggregated dealer inventory (most franchise and independent dealers). Craigslist and Facebook Marketplace are not included: neither offers an API and both prohibit scraping.
- "One owner" and "clean title" are Carfax-derived flags in MarketCheck data; treat them as a screen, not a guarantee. Always pull the actual history report before buying.
- "Competitively priced" is relative to the other current matches for the same vehicle spec; with only a handful of comparables the median is noisy.
- The free tier caps radius at 100 miles; the Settings stepper enforces that.

## Data locations

- Config and listing history: `~/Library/Application Support/Carhunter/` (config.json, state.json, listings.json)
- API key: macOS Keychain, service `com.csnizik.carhunter`

## Uninstall

Quit from the menu, delete /Applications/Carhunter.app, delete the Application Support folder, delete the Keychain item.
