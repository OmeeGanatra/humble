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
