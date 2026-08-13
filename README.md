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

## Test

```
flutter test                 # Dart unit tests
cd rules-tests && npm test   # security rules (Firestore emulator, JDK 21+)
```
