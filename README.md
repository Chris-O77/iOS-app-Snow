# Powder HQ for iPhone

Snowboard conditions for the Magic Pass areas: powder alert, 14-day snow line, best bets, a day-by-day ride planner, a snow map, all areas, and full detail per area (forecast, models, ensemble range, avalanche danger, bergfex report, lifts, travel).

It is the iPhone version of the Magic Pass Powder HQ web tool and uses the same data and the same scores.

## Where the data comes from

The app reads two files from this repository:

- `data/data.json`: conditions, refreshed three times a day (06:07, 11:07 and 17:07 Amsterdam time)
- `data/resorts.json`: the list of areas

The scheduled "Magic Pass Powder HQ – data refresh" routine collects the data and commits a new `data/data.json` here. The app keeps the last download, so it also works offline. Pull down on any screen to load the newest version.

## Build and install on your iPhone

You need a Mac with Xcode 16 or newer and an iPhone running iOS 17 or newer.

1. Clone the repository and open `PowderHQ.xcodeproj` in Xcode.
2. Select the **PowderHQ** target, open **Signing & Capabilities**, and pick your Apple ID under **Team**. If Xcode says the bundle identifier is taken, change `com.chriso77.powderhq` to something unique.
3. Connect your iPhone with a cable and select it as the run destination.
4. Press **Run** (⌘R).
5. The first time, on the iPhone go to **Settings → General → VPN & Device Management**, trust your developer certificate, and turn on **Developer Mode** if asked.

With a free Apple ID the app stays installed for 7 days; run it again from Xcode to renew. A paid Apple Developer Program membership removes that limit and allows TestFlight.

## Project layout

```
PowderHQ/
  PowderHQApp.swift      app entry and tabs
  Model/Models.swift     parsing of data.json and resorts.json
  Model/Score.swift      powder score, ride score, travel times (same formulas as the web tool)
  Model/Store.swift      download, offline cache, favourites, filters, home location
  Views/                 Overview, Planner, Map, Areas, Detail, Info, shared components
```
