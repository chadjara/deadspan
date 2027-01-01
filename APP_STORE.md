# Getting to TestFlight and the App Store

Nothing here costs more than the Apple Developer Program membership.

## 1. Settle the name first

Other projects already use the name Deadspan, including a zombie bridge game. App Store names must
be unique, so check yours in App Store Connect before anything else. To rename the app, change
`INFOPLIST_KEY_CFBundleDisplayName` and `PRODUCT_BUNDLE_IDENTIFIER` in the Xcode project, and the
title in `web/index.html`. The bundle ID cannot change after the first upload.

## 2. Set up the app with Apple

1. In the developer portal, under Identifiers, register `com.chadjara.deadspan` and turn on
   Game Center and iCloud (key-value storage).
2. In App Store Connect, create a new iOS app with that bundle ID.
3. Under Users and Access, Integrations, create an API key with the App Manager role. If signing
   fails, the key needs the Admin role.

## 3. Add four repository secrets

In this repository: Settings, Secrets and variables, Actions, New repository secret.

| Secret | What it is |
| --- | --- |
| `ASC_KEY_P8` | The whole text of the downloaded `.p8` file |
| `ASC_KEY_ID` | The key's ID |
| `ASC_ISSUER_ID` | The issuer ID shown above the list of keys |
| `APPLE_TEAM_ID` | The team ID, under Membership details in the developer portal |

Never put these in a file here: the repository is public.

## 4. Upload

Open the Actions tab, choose TestFlight, and press Run workflow. It runs only when started by hand.

## 5. Add the Game Center items

In App Store Connect, under Game Center, using these exact IDs. The game works without them.

| Leaderboard ID | Name | Score |
| --- | --- | --- |
| `deadspan.levels` | Highest level | Integer, high to low |
| `deadspan.zombies` | Zombies stopped | Integer, high to low |

| Achievement ID | Name | Earned by |
| --- | --- | --- |
| `deadspan.firstboss` | Toll paid | Beating a boss |
| `deadspan.fullcrew` | Full crew | Having 100 crew at once |
| `deadspan.hundredfeet` | Low clearance | Beating a boss 100 ft or taller |
| `deadspan.allguns` | Fully stocked | Unlocking all 15 guns |
| `deadspan.zombies10k` | Road cleared | Stopping 10,000 zombies |

## 6. Before review

- Read `PRIVACY.md`, then link to it as the privacy policy. The matching privacy label is
  "Data not collected".
- Answer the age rating questions for frequent cartoon or fantasy violence and mild horror.
- Take screenshots, and play on a real iPhone: simulators have no vibration.
