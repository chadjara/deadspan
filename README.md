# Gunners

A native iPhone and iPad game. Your squad shoots on its own; you drag it left and right, pick the
right signs, and hold the bridge against droids that start as tin cans and end as something else.

*Gunners is a working title.*

![The menu, a level, the final boss and the report after a level](docs/screens.jpg)

- A 30-level campaign in six chapters, one for each generation of droids, then endless mode
- Ten bosses, one every third level, each with its own attack
- 15 guns with five marks each, three squad upgrades and 14 perks
- A report after every level: who is left, what you own, and what the AI sends next
- Light and dark mode. Dark mode also turns day into night on the bridge
- No account, no password, no ads, no purchases and no network use at all

## What is here

| Folder | What it holds |
| --- | --- |
| `Packages/GameCore` | The rules and the sounds, in plain Swift. Builds and tests on a Mac or on Linux |
| `App/Render` | The Metal renderer and the code that turns the world into things to draw |
| `App/Shaders` | Shaders. `Look.h` and `Rig.h` hold the surfaces, light and movement |
| `App/Game`, `App/Screens` | Saving, sound, vibration and the SwiftUI menus |
| `App/Resources` | Fonts, menu pictures and `models.bin` |
| `Tools/models` | The code that builds every 3D model. Run `node Tools/models/build.js` to rebuild `models.bin` |
| `UITests` | Opens every screen in both modes, checks that nothing overlaps, and plays the game |

Open `Gunners.xcodeproj` in Xcode 26 and press Run. There is nothing to download or install first.

## How it stays smooth

- The game runs at the screen's own rate, up to 120 frames a second on ProMotion iPhones and iPads.
- One step of the rules takes about 0.015 ms on a server, with up to 680 droids, and nothing is
  allocated while a level is running.
- Droids far away use simpler models, and copies of a model are drawn together.
- The renderer measures how long the graphics chip takes. If a phone falls behind, the picture is
  drawn slightly smaller and scaled up, so the frame rate holds.

Turn on **Settings > Show frame rate** to see it on your own phone.

## Tuning the difficulty

Guns, droids, bosses and perks are short tables in `Packages/GameCore/Sources/GameCore`. After a
change, let a bot play the campaign. It prints tries, time and squad size for every level.

```bash
cd Packages/GameCore
swift test
swift run -c release campaign 36 careful   # reacts at once
swift run -c release campaign 36 clumsy    # slow, and misses a third of boss attacks
```

`APP_STORE.md` lists the steps to TestFlight and the App Store. Third-party parts are in
`THIRD_PARTY_NOTICES.md`.
