# App Review checklist

Walks the App Store Review Guidelines section by section, as they stood in December 2026, plus the HIG essentials. ✅ means it applies and the app complies, with evidence. N/A means it doesn't apply, with the reason. 👉 means Nour has to do something in App Store Connect.

## Summary of the design

- **Free.** No purchases, subscriptions, ads, tips or prices, and no links to any of them.
- **No AI and no server calls** during use. Every card, hint and explanation ships in the app. The only network requests are:
  - the optional browser handoff to mochi.darb.co.il;
  - the Sign in with Apple revoke call when an account is deleted.
- **Account design:** optional Sign in with Apple, used only to turn on iCloud sync of progress.
  - No server-side account exists. Progress lives in the user's private CloudKit database, which only they can read.
  - Because the user signs in and an identifier is kept, we treat it as an account under 5.1.1(v). In-app deletion is provided and revokes the Apple token through `POST /api/apple/revoke`.
- **No permissions requested.** No camera, photos, location, contacts, notifications or tracking, so no purpose strings are needed.

## 1 Safety

| Guideline | Status | Evidence |
|---|---|---|
| 1.1 Objectionable content | ✅ | Coding lessons only. `Mochi/Resources/content.json` |
| 1.2 User-generated content | N/A | Users can't post, share or message. |
| 1.3 Kids category | N/A | Not in the Kids category. Students and adults; rated 4+. |
| 1.4 Physical harm | N/A | No health, medical or physical content. |
| 1.5 Developer information | ✅ 👉 | Support URL: host `docs/site/support.html`. Replace `CONTACT_EMAIL` in `docs/support.md`, then run `python3 tools/build-site.py`. |
| 1.6 Data security | ✅ | The Apple user id is in the Keychain (`Keychain` in `Account.swift`). Sync uses CloudKit's private database. Everything goes over HTTPS. |
| 1.7 Reporting criminal activity | N/A | |

## 2 Performance

| Guideline | Status | Evidence |
|---|---|---|
| 2.1 App completeness | ✅ | No placeholders, "coming soon", lorem ipsum or dead buttons. Every button was tested in the simulator (screenshots in `media/`). |
| 2.1 Crashes | ✅ | No force-unwraps on user data. Bundled files are checked at build time. Store failures fall back to an in-memory store (`Account.makeContainer`). |
| 2.1 Offline | ✅ | Fully offline except the optional web handoff, where Safari shows its own error. Deletion still erases locally with no network (`deleteAccount`). |
| 2.1 IPv6 | ✅ | Hostnames only, through `URLSession` and `SFSafariViewController`. No literal IPs. |
| 2.1 Review on iPad | ✅ | Universal app. Checked on the iPad Pro 13" simulator in portrait and landscape layouts, light and dark (`media/appstore/ipad-13`). |
| 2.1 Demo account | N/A | Nothing is gated. Sign-in is optional. |
| 2.2 Beta testing | ✅ | Beta builds go through TestFlight only. |
| 2.3 Accurate metadata | ✅ | Screenshots are real app screens from `tools/screenshots.sh`. The description matches the features. No other platforms or brands are named (`docs/app-store-listing.md`). |
| 2.3.7 Keywords | ✅ | No trademarks or competitor names. |
| 2.3.8 Age-appropriate icon and metadata | ✅ | The icon is a real render of Mochi. Nothing in it is an Apple or Anthropic mark. |
| 2.4.1 iPad | ✅ | `TARGETED_DEVICE_FAMILY = 1,2`. Every orientation on iPad. Split View and Stage Manager work (`UIApplicationSupportsMultipleScenes`, aspect-based layouts in `HomeView`). |
| 2.4.2 Power use | ✅ | The 3D view pauses when off screen (`MochiSCNView.didMoveToWindow`). No background modes. |
| 2.4.5 | N/A | Not a Mac app. |
| 2.5.1 Public APIs | ✅ | SwiftUI, SceneKit, SwiftData, CloudKit, AuthenticationServices, WidgetKit and SafariServices only. No private selectors. |
| 2.5.2 Self-contained, no downloaded code | ✅ | No code is downloaded or run. Python is never executed on device; the cards were checked at build time (`tools/practice.py`). |
| 2.5.4 Background modes | N/A | None. Push notifications were removed. |
| 2.5.6 Web browsing | ✅ | Uses `SFSafariViewController` (`SafariView`). |
| 2.5.11 / 2.5.13 | N/A | |
| 2.5.14 Recording | N/A | |
| 2.5.16 Widgets | ✅ | The widget shows the streak and Mochi (`Widget/MochiWidget.swift`). |
| 2.5.18 Ads | N/A | No ads. |

## 3 Business

| Guideline | Status | Evidence |
|---|---|---|
| 3.1.1 In-app purchase | N/A | Free, with nothing to unlock. |
| 3.1.1 Buttons or links to other purchase methods | ✅ | None in the app. The web handoff opens `/learn?app=ios`, and in that mode the site hides Plans, sign-up, own-key and install links (OA-Tutor PR #49). 👉 Merge PR #49 before submitting. |
| 3.1.3 Reader / other apps | N/A | |
| 3.1.4 / 3.1.5 / 3.1.7 | N/A | No hardware, crypto or ads. |
| 3.2.1 Acceptable | ✅ | Free and educational. |
| 3.2.2 Unacceptable | ✅ | No incentives for ratings, no paywalled basics, no forced sign-in. |

## 4 Design

| Guideline | Status | Evidence |
|---|---|---|
| 4.1 Copycats | ✅ | Original character and content, by the same author as the website. |
| 4.2 Minimum functionality | ✅ | A native app, not a wrapper: native 3D character, daily practice with 5 card types graded on device, 10 lessons with hints, progress and streak, widget. The web handoff is one optional button per lesson. |
| 4.2.3 Works on its own | ✅ | No other app or account needed. |
| 4.3 Spam | ✅ | One app. |
| 4.4 Extensions | ✅ | The widget only shows the app's own state. |
| 4.5 Apple sites and services | ✅ | No Apple trademarks in the icon or name. Standard Sign in with Apple button. |
| 4.7 Mini apps / HTML5 | N/A | |
| 4.8 Login services | ✅ | Sign in with Apple is the only login, and it is optional (`SettingsView`). |
| 4.9 Streaming games | N/A | |
| 4.10 Monetising built-in capabilities | N/A | |

## 5 Legal

| Guideline | Status | Evidence |
|---|---|---|
| 5.1.1(i) Privacy policy | ✅ 👉 | In the app: Settings › Privacy policy (bundled, works offline: `PrivacyView`). 👉 Host `docs/site/privacy.html` and enter its URL in App Store Connect. |
| 5.1.1(ii) Permission / consent | ✅ | No permissions requested. Nothing is asked at launch. |
| 5.1.1(iii) Data minimisation | ✅ | Only the name scope is requested; email is not. |
| 5.1.1(iv) Access without login | ✅ | Every feature works signed out. |
| 5.1.1(v) Account deletion | ✅ | Settings › Account › **Delete account**: one sheet lists what is erased, then confirms with Apple for a fresh code and calls the revoke endpoint. It then erases SwiftData (both stores), the CloudKit zone, the Keychain item, UserDefaults and the app-group defaults, and returns to first run. If revocation fails, deletion still completes and the app explains how to stop using Sign in with Apple in Settings (`Account.deleteAccount`, `DeleteAccountSheet`). Signed-out users get **Erase all data on this device**. |
| 5.1.1(ix) Regulated fields | N/A | |
| 5.1.2(i) Data sharing / AI | ✅ | No data is shared with anyone. **The app sends nothing to any AI service.** |
| 5.1.2 Tracking / ATT | N/A | No tracking. `NSPrivacyTracking = false` |
| 5.1.3 Health | N/A | |
| 5.1.4 Kids | N/A | Not a Kids category app. No data is collected. |
| 5.1.5 Location | N/A | Not used. |
| Privacy manifest | ✅ | `Mochi/Resources/PrivacyInfo.xcprivacy` and `Widget/PrivacyInfo.xcprivacy`. UserDefaults reasons CA92.1 and 1C8F.1; file timestamp reason C617.1. No collected data types. |
| 5.2.1 Third-party IP | ✅ | Lesson text has no company names or third-party site links. The content exporter fails the build if any come back (`tools/export-content.mjs`). There is no company logo rail. |
| 5.2.2 Third-party services | ✅ | None. |
| 5.2.5 Apple products | ✅ | No Apple device images or marks. |
| Fonts | ✅ | System fonts only (SF Pro, SF Mono). The web's Cabinet Grotesk and Ubuntu are not embedded. |
| 5.3 Gaming / contests | N/A | |
| 5.4 VPN | N/A | |
| 5.5 Push / MDM | N/A | No push. |
| 5.6 Developer conduct | ✅ | |

## HIG essentials

| Area | Status | Evidence |
|---|---|---|
| Launch screen | ✅ | Static `UILaunchScreen`: background colour plus glow image, light and dark, matching the intro's first frame. |
| Launch speed | ✅ | About 0.6 s from launch screen to Mochi in a Debug simulator build. Data loads in parallel. The later-launch hop never blocks input. |
| Intro and splash | ✅ | Animated intro only on first launch, as the start of onboarding. Tap anywhere to skip. |
| Dynamic Type | ✅ | Text styles everywhere. Code uses `@ScaledMetric`. |
| VoiceOver | ✅ | Mochi has Pet, Poke and Flick actions. Options and code lines have labels and values. Answers are announced. |
| Reduce Motion | ✅ | The brain damps motion to 22%. The intro becomes a crossfade (`media/intro-reduce-motion.mp4`). The Zzz animation pauses. |
| Contrast | ✅ | `Color.mochiText` keeps 4.5:1 or better in light and dark. Buttons use white on #B9593A (4.6:1). |
| Dark mode | ✅ | Every screen. Screenshots in both modes. |
| iPad pointer / keyboard | ✅ | Hover effects on buttons and options. Keyboard shortcuts: 1–9 answers, Return for next, Esc to close, ⌘S start, ⌘P practise, ⌘H hint, ⌘, settings. |
| Haptics | ✅ | Synced to Mochi's beats. Can be turned off in Settings. |

## Export compliance

✅ `ITSAppUsesNonExemptEncryption = NO` in `Info.plist`. The app uses only Apple's HTTPS. No encryption of its own.

## Age rating questionnaire

All answers are **None** or **No**:
- violence (cartoon, realistic, prolonged);
- sexual content and nudity;
- profanity;
- alcohol, tobacco and drugs;
- horror;
- mature themes;
- gambling (simulated or real);
- contests;
- medical information;
- user-generated content;
- messaging;
- advertising.

**Unrestricted web access: No.** The app opens only its own site in a Safari view without an address bar.

Result: **4+**. Category: Education. Kids category: **No**.

## App Privacy ("nutrition label") answers

- **Data collection: "No, we do not collect data from this app."**
  - Progress stays on the device or in the user's own iCloud private database, which Apple, not the developer, holds.
  - Sign in with Apple's identifier stays on the device.
  - The revoke call sends a one-time code that is used once and not stored.
  - None of this counts as "collection" under Apple's definitions, which mean data the developer can access.
- **Tracking:** No.

## Notes for Review (paste into App Store Connect)

> Mochi is a free practice app for coding interviews. No account is needed and nothing is locked.
>
> - Today tab: Mochi, the 3D character, sits on its stage. Stroke its head to pet it, tap its body to poke it, or flick the sprout. Tap Start for today's five practice cards; each is graded on the device with an explanation.
> - Practice tab: ten lessons, each with the problem, step-by-step hints, the idea, a pattern card and "Practise this pattern". "Open mochi.darb.co.il" is an optional link to the author's own website for writing full solutions. It opens in a Safari view and sells nothing.
> - Progress tab: streak, calendar, level and mastery. The gear opens Settings.
> - Settings: optional Sign in with Apple (syncs progress through the user's own iCloud), Delete account, Erase all data, Privacy policy.
>
> The app uses no AI services, has no ads and no purchases, and collects no data.

## Before you submit 👉

1. Sign Xcode in with the team account, register the capabilities and archive the full build (README).
2. Merge OA-Tutor PRs #48 (revoke) and #49 (app mode), and set the four `APPLE_*` variables in Vercel.
3. Host `docs/site/privacy.html` and `docs/site/support.html`, then enter their URLs. Fill in `CONTACT_EMAIL` first.
4. In App Store Connect:
   - upload the screenshots from `media/appstore/`;
   - fill in the age rating and privacy answers above;
   - paste the review notes.
