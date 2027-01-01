# Deadspan

A 3D zombie lane shooter. Your hard-hat bridge crew shoots on its own; you drag it left and
right, shoot the road signs to raise their numbers, and hold the bridge.

![Home screen, a run, a perk choice and a boss](docs/screens.jpg)

- 15 guns to unlock, each with five upgrade levels
- Bigger hordes as you go: runners, shield carriers, exploding zombies, brutes and giants
- A boss every third level, from 12 ft to 140 ft and beyond, each with its own attack
- Two perk choices in each run, from a set of 14
- No ads, no purchases, no account

## What is here

| Folder | What it holds |
| --- | --- |
| `web/` | The whole game: one HTML file, plus three.js and the font |
| `App/` | The iPhone and iPad app: SwiftUI around the same `web/` files |
| `UITests/` | Opens the app in a simulator and plays it |
| `tests/` | A bot that plays the campaign, for tuning difficulty |

To play on a computer, open `web/index.html` in a browser. There is no build step.

## The iPhone app

The app runs `web/` offline and adds vibration, saving on the device and in iCloud, and Game
Center. The page sends messages to `App/GameController.swift`; on the web those calls do nothing.

GitHub builds the app and plays it on every push, so a Mac with Xcode is not needed. This runs
only while the repository is public, because Mac builds in private repositories can cost money.
To run it yourself, open `Deadspan.xcodeproj` in Xcode 16 or later.

`APP_STORE.md` lists the steps to TestFlight and the App Store.

## Tuning the difficulty

Guns, zombies, bosses and perks are tables near the top of the script in `web/index.html`.
After a change, let the bot play the campaign:

```bash
pip install playwright && playwright install chromium
python3 tests/campaign.py --levels 36            # a careful player
python3 tests/campaign.py --levels 36 --clumsy   # slow to react, misses a third of boss attacks
```

Third-party parts are listed in `THIRD_PARTY_NOTICES.md`.
