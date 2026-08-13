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

The mark is a Georgia lowercase `h` whose full stop is a wine heart. Both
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

## Building in Xcode

Building from Flutter (`flutter run`, `flutter build ios`) always works.
Building from **inside Xcode** can fail the first time after a
`flutter pub get` with:

> The package product 'firebase-core' requires minimum platform version
> 15.0 for the iOS platform, but this target supports 13.0

That is not a misconfiguration — the project targets iOS 15 everywhere.
`flutter pub get` regenerates `ios/Flutter/ephemeral/.../Package.swift`
with Flutter's hardcoded 13.0 default, and only `flutter build`/`flutter
run` patch it up to the project's target. A scheme pre-action repairs it,
but Xcode reads the package graph before pre-actions take effect, so the
build that discovers the problem still fails and the next one succeeds.

To fix it without a wasted build, run this after any `flutter pub get`:

```bash
sh tool/xcode_spm_platform.sh
```

## Test

```
flutter test                 # Dart unit tests
cd rules-tests && npm test   # security rules (Firestore emulator, JDK 21+)
```
