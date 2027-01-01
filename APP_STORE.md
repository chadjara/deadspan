# Getting to TestFlight and the App Store

Nothing here costs more than the Apple Developer Program membership.

## 1. Settle the name first

"Gunners" is a working title. Arsenal Football Club has registered GUNNERS as a trademark in the
United States, and several games use the word too. Pick a name you can keep, and check it in App
Store Connect, where names must be unique. To rename the app, change three things:

- `INFOPLIST_KEY_CFBundleDisplayName` and `PRODUCT_BUNDLE_IDENTIFIER` in the Xcode project
- the title in `App/Screens/MenuView.swift`

The bundle ID cannot change after the first upload, but players never see it. A neutral one lets you
test now and settle the name later.

## 2. Set up the app with Apple

1. In the developer portal, under Identifiers, register the bundle ID. It needs no extra
   capabilities.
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

Open the Actions tab, choose TestFlight, press Run workflow, and pick the `native` branch to try this
game without touching `main`. It runs only when started by hand, and only from those two branches.

## 5. Before review

- Link to `PRIVACY.md` as the privacy policy. The matching privacy label is "Data not collected".
- Answer the age rating questions for frequent cartoon or fantasy violence.
- Take screenshots, and play on a real iPhone: simulators have no vibration and top out at 60
  frames a second.
