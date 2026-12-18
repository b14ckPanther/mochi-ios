<p align="center">
  <img src="media/readme/hero.png" alt="Mochi, a small orange 3D character, on three iPhone screens: today's practice, a predict-the-output card, and a progress streak" width="100%">
</p>

<p align="center">
  <a href="https://github.com/b14ckPanther/mochi-ios/actions/workflows/ci.yml"><img src="https://github.com/b14ckPanther/mochi-ios/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/iOS-26%2B-1A1A1A" alt="iOS 26+">
  <img src="https://img.shields.io/badge/Swift-6%20strict%20concurrency-D97757" alt="Swift 6">
  <img src="https://img.shields.io/badge/dependencies-0-1A1A1A" alt="No dependencies">
</p>

# Mochi for iPhone and iPad

Mochi is a small teacher for coding interviews. On the web ([mochi.darb.co.il](https://mochi.darb.co.il), [source](https://github.com/b14ckPanther/mochi)) it sits beside your editor and helps without handing out answers. This is the native app: the same 3D Mochi, rebuilt in SwiftUI and SceneKit, with five practice cards a day you can do on the bus.

<img src="media/readme/intro.gif" alt="Mochi drops in, lands with a squash, his sprout blooms, and he says hi" width="260" align="right">

**What you can do**

- **Five cards a day.** Predict what a function returns, tap the line with the bug, pick the time complexity, answer a quick check, and name the pattern a problem is hinting at. About two minutes.
- **Learn the ten core patterns.** Each lesson has the problem, hints from Mochi one step at a time, the idea, and its complexity.
- **Keep a streak.** A 15-week calendar, accuracy and levels. Mochi's sprout grows petals, then an ember, then a crown.
- **Play with Mochi.** Pet his head for hearts, poke him three times and he gets dizzy, drag him and he wobbles like jelly. His eyes follow your finger, and he falls asleep if you leave him alone.
- **Home Screen widget.** Mochi naps there until you finish the day's cards.

Works on iPad with a sidebar layout, pointer hover, Split View and Stage Manager. Light and dark mode, Dynamic Type, VoiceOver labels, and a calm version of every animation when Reduce Motion is on.

<br clear="right">

## Screens

<p align="center">
  <img src="media/appstore/iphone-6.9/01-today.png" width="19%" alt="Today: Mochi and today's card">
  <img src="media/appstore/iphone-6.9/02-predict.png" width="19%" alt="Predict the output card">
  <img src="media/appstore/iphone-6.9/03-bug.png" width="19%" alt="Spot the bug card">
  <img src="media/appstore/iphone-6.9/04-lesson.png" width="19%" alt="A lesson with hints">
  <img src="media/appstore/iphone-6.9/05-progress.png" width="19%" alt="Progress with a streak calendar">
</p>
<p align="center">
  <img src="media/appstore/ipad-13/01-today.png" width="49%" alt="Today on iPad">
  <img src="media/appstore/ipad-13/04-lesson.png" width="49%" alt="A lesson on iPad with the sidebar">
</p>

## How it's built

**One character, two renderers.** Mochi on the web is built in code with three.js: no model file, just geometry, morph targets for the eyes and mouth, and a custom shader. Instead of remodelling him for iOS, `tools/export-mochi.mjs` runs the web app's own geometry code under Node and writes every mesh, baked colour and morph target into a 703 KB binary. SceneKit loads that directly, so both apps draw the exact same shape, and a change on the web is one export away from the phone.

**His behaviour is a port, not an imitation.** The web's `sparkBrain.ts` (moods, spring physics, blinking, gaze, petting) is ported line by line to `MochiBrain.swift`, along with the particles and the floor glow. The body's grain shader is rewritten as a Metal surface modifier.

**Every answer is checked by running code.** `tools/practice.py` builds the cards from the web app's reference solutions. "Predict" answers come from actually running Python, and every planted bug is tested against 400 random inputs to prove it gives wrong answers. A card can't ship with a wrong answer key.

**Progress can't conflict.** Progress is an append-only log of answers in SwiftData, and the streak, levels and mastery are worked out from it. When iCloud sync is on, two devices only ever add rows, so there is nothing to merge.

**Small and quick.** No third-party code. The app is 5.4 MB, and Mochi is on screen about 0.6 s after launch. Data loads alongside the intro instead of after it.

```
Mochi/Mochi3D   SceneKit Mochi: loader, materials and shaders, brain, particles, floor
Mochi/Content   lessons and practice cards
Mochi/Data      SwiftData answer log, stats, Sign in with Apple, iCloud, account deletion
Mochi/UI        Today, session, Practice, lesson, Progress, Settings, intro
Widget          Home Screen widget
MochiTests      Swift Testing suite
tools           exporters, card checker, screenshots, device preview
docs            App Review checklist, store listing, privacy, support
```

## Privacy and App Store readiness

- Collects no data, has no tracking, and asks for no permissions. Privacy manifests in the app and the widget.
- Sign in with Apple is optional and only turns on sync to your own iCloud.
- **Delete account** is in Settings. It erases everything on the device and in iCloud, and revokes the Apple sign-in through the [web backend](https://github.com/b14ckPanther/mochi/pull/48).
- Every App Store Review Guideline is walked through in [`docs/app-review-checklist.md`](docs/app-review-checklist.md), marked done or not applicable, with evidence.

## Tests

Swift Testing covers the rules people would notice if they broke:
- how streaks start, survive the night and break;
- levels and mastery;
- that every lesson produces five answerable cards;
- that no company or platform names ship in the content.

CI runs the suite and a Release build on every pull request.

```sh
xcodegen generate
xcodebuild test -project Mochi.xcodeproj -scheme Mochi -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

## Run it

Needs Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`). The Xcode project is generated from `project.yml`.

```sh
xcodegen generate
open Mochi.xcodeproj
```

To regenerate Mochi and the content from the web app (checked out next to this repo as `../OA-Tutor`):

```sh
node tools/export-mochi.mjs      # meshes and morph targets → Mochi/Resources/mochi.bin
node tools/export-content.mjs    # lessons, hints, pattern cards → content.json
python3 tools/practice.py        # practice cards, each answer verified by running Python
```

<details>
<summary><b>Installing on a device and shipping to TestFlight</b></summary>

**On your own iPhone before the capabilities are registered:** `tools/device-preview.sh <device-udid>` builds without Sign in with Apple, iCloud and App Groups. Install it with:

```sh
xcrun devicectl device install app --device <udid> build/preview/Build/Products/Debug-iphoneos/Mochi.app
```

**TestFlight:**
1. In Xcode › Settings › Accounts, add the account for the paid developer team.
2. Select both targets and turn on automatic signing. This registers `dev.zangeel.mochi` with Sign in with Apple, iCloud (`iCloud.dev.zangeel.mochi`) and App Groups (`group.dev.zangeel.mochi`).
3. Create the app in App Store Connect with bundle id `dev.zangeel.mochi`.
4. Bump `CURRENT_PROJECT_VERSION` in `project.yml`, run `xcodegen generate`, then **Product › Archive** for Any iOS Device.
5. In the Organizer: **Distribute App › App Store Connect › Upload**.

The export already answers the encryption question (`ITSAppUsesNonExemptEncryption` is `NO`). The store listing, screenshots and review notes are in [`docs/`](docs) and [`media/appstore/`](media/appstore).

</details>

## Made by

**Nour Alden Mousa.** [Portfolio](https://zangeel.dev) · [GitHub](https://github.com/b14ckPanther) · [LinkedIn](https://www.linkedin.com/in/nouraldenmousa/)

Mochi, his design and every problem in the app are original. The MIT licence applies, the same as the web app.
