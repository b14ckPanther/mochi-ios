# Mochi for iPhone and iPad

A native companion to [Mochi](https://mochi.darb.co.il): the same 3D Mochi, rendered with SceneKit, plus five practice cards a day, lessons with hints, streaks and a Home Screen widget. SwiftUI, Swift 6, iOS 26 and later. No third-party code.

## Build

Requirements: Xcode 27 and XcodeGen (`brew install xcodegen`).

```sh
xcodegen generate
open Mochi.xcodeproj
```

The project file is generated from `project.yml`. Edit that, not the `.xcodeproj`.

### Regenerating content from the web app

Mochi's meshes and lessons come straight from the web app's code (`../OA-Tutor`, which is only read):

```sh
node tools/export-mochi.mjs      # meshes, baked shading, morph targets → Mochi/Resources/mochi.bin
node tools/export-content.mjs    # lessons, hints, pattern cards, drills → content.json (fails on brand names)
python3 tools/practice.py        # practice cards, each answer checked by running Python → practice.json
python3 tools/build-site.py      # privacy and support pages → docs/site, policy → app bundle
```

App icon and art are real renders of the 3D model. To redo them, launch the app with `-renderAssets 1` in the simulator and copy the PNGs from its Documents folder.

## Run on your iPhone now (no capabilities)

Before the capabilities are registered, build a Device Preview. It has no Sign in with Apple, no iCloud and no App Groups; everything else works:

```sh
tools/device-preview.sh <your-device-udid>
xcrun devicectl device install app --device <udid> build/preview/Build/Products/Debug-iphoneos/Mochi.app
```

## TestFlight

One-time setup:

1. Xcode › Settings › Accounts: add the Apple Account for team KHQ29Z6A7S.
2. Open `Mochi.xcodeproj` and select the **Mochi** target › Signing & Capabilities:
   - team KHQ29Z6A7S, "Automatically manage signing";
   - Xcode registers `dev.zangeel.mochi` with Sign in with Apple, iCloud (CloudKit, container `iCloud.dev.zangeel.mochi`) and App Groups (`group.dev.zangeel.mochi`).
   - Do the same for the **MochiWidget** target (`dev.zangeel.mochi.widget`, App Groups).
   - If the bundle id is taken, change `dev.zangeel.mochi` in `project.yml` and the entitlements, and tell the web server (`APPLE_CLIENT_ID`).
3. In [App Store Connect](https://appstoreconnect.apple.com), go to My Apps › + › New App:
   - iOS, name "Mochi: Coding Practice";
   - bundle id `dev.zangeel.mochi`, SKU `mochi-ios`.

Each build:

1. Bump `CURRENT_PROJECT_VERSION` in `project.yml`, then run `xcodegen generate`.
2. In Xcode, choose **Any iOS Device (arm64)** as the destination, then **Product › Archive**.
3. In the Organizer, choose **Distribute App › App Store Connect › Upload**.
4. After processing (about 10–30 minutes), go to App Store Connect › TestFlight:
   - add yourself under Internal Testing;
   - install with the TestFlight app on the iPhone.

From the command line instead:

```sh
xcodebuild -project Mochi.xcodeproj -scheme Mochi -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/Mochi.xcarchive -allowProvisioningUpdates archive
xcodebuild -exportArchive -archivePath build/Mochi.xcarchive -exportPath build/export \
  -exportOptionsPlist tools/ExportOptions.plist -allowProvisioningUpdates
xcrun altool --upload-app -f build/export/Mochi.ipa -t ios --apiKey <KEY_ID> --apiIssuer <ISSUER_ID>
```

The export answers the encryption question automatically: `ITSAppUsesNonExemptEncryption` is `NO`.

## App Store submission checklist

- [ ] **App icon:** a single 1024 × 1024 PNG with no alpha (plus a dark variant) in `AppIcon.appiconset`. Xcode makes every smaller size.
- [ ] **Screenshots** (in `media/appstore/`, made by `tools/screenshots.sh`):
  - iPhone 6.9": 1320 × 2868, six images;
  - iPad 13": 2064 × 2752, six images.
- [ ] **Name, subtitle, keywords, description and promo text:** `docs/app-store-listing.md`.
- [ ] **Support URL and privacy policy URL:** host `docs/site/support.html` and `docs/site/privacy.html`. Fill in `CONTACT_EMAIL` first.
- [ ] **Category:** Education. **Price:** Free. **Age rating:** 4+ (answers in `docs/app-review-checklist.md`).
- [ ] **App Privacy:** "Data Not Collected"; tracking: no.
- [ ] **Export compliance:** No (already declared in Info.plist).
- [ ] **Notes for Review:** paste from `docs/app-review-checklist.md`.
- [ ] **Server side:** OA-Tutor PRs #48 (revoke) and #49 (app mode) are merged, and the `APPLE_*` variables are set in Vercel (`docs/apple-revoke-endpoint.md`).

## Layout

```
Mochi/Mochi3D   SceneKit Mochi: loader, materials and shaders, brain, particles, floor, renderer
Mochi/Content   lessons and practice cards
Mochi/Data      SwiftData log of answers, stats, Sign in with Apple, iCloud, deletion
Mochi/UI        Today, session, Practice, lesson, Progress, Settings, intro
Widget          Home Screen widget
tools           exporters, card checker, screenshots, device preview
docs            review checklist, listing, privacy, support, revoke endpoint
media           App Store screenshots and intro videos
```
