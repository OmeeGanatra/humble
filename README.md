# Humble

A standalone iOS dating app (Flutter + Firebase) with one inverted mechanic:
**a match fires on mutual rejection** — two left swipes, then you have
something to talk about.

## Where things live

- [STACK.md](STACK.md) — architecture, every deviation from the spec, and
  what moving to the Blaze plan unlocks. Read this first.
- [firestore.rules](firestore.rules) — the enforcement layer. There is no
  app server; the client is untrusted by construction.
- [rules-tests/](rules-tests/) — emulator tests proving the hard rules.
- [functions/](functions/) — photo moderation (Vision SafeSearch), deployable
  once the project is on Blaze.
- [lib/](lib/) — the Flutter app: deck, matches, chat, onboarding (phone
  OTP sign-in), safety, and the admin review desk.
- [design/](design/) — brand assets: the app icon master and the wordmark
  lockups, rendered from the app's own palette and typeface.
- [docs/PRIVACY.md](docs/PRIVACY.md) — the privacy policy (draft; written
  against the actual implementation). Legal contacts live in one place,
  [lib/core/legal.dart](lib/core/legal.dart).

## Brand assets

The mark is a Georgia lowercase `h` whose full stop is a burnt-orange heart. Both
the icon and the wordmark are generated, not hand-drawn — re-run these
after any palette change:

```bash
flutter test tool/brand_assets.dart && swift tool/apply_icon.swift design/icon-1024.png ios/Runner/Assets.xcassets/AppIcon.appiconset
```

## Run

```
flutter pub get
flutter run
```

## iOS dependencies — CocoaPods, deliberately

This project pins iOS plugins to **CocoaPods**, not Swift Package Manager
(`flutter config --no-enable-swift-package-manager`). Open
`ios/Runner.xcworkspace`, never `ios/Runner.xcodeproj`.

The reason is recorded in [STACK.md](STACK.md): under SwiftPM, every
`flutter pub get` rewrote the generated package manifest with Flutter's
hardcoded iOS 13.0 default, which then failed all four Firebase products
(they need iOS 15) on the next Xcode-driven build. CocoaPods takes the
deployment target from `ios/Podfile` (`platform :ios, '15.0'`), so there
is nothing to regenerate and nothing to repair.

After changing plugin dependencies:

```bash
cd ios && pod install
```

## Before submitting

```bash
sh tool/preflight.sh
```

Checks launch readiness against **live** state, not the working tree:
legal contacts filled, no unfilled placeholders or DRAFT banner in the
privacy policy, no test phone numbers left as auth bypasses, SMS region
locked, deployed rules byte-identical to `firestore.rules`, all seven
functions ACTIVE, indexes READY, push entitlement present, suites green.
Exits non-zero while anything is outstanding.

## Test

```
flutter test                 # Dart unit tests
cd rules-tests && npm test   # security rules (Firestore emulator, JDK 21+)
```
