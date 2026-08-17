# Humble standalone — stack decisions

The spec (`../docs/HUMBLE.md`) was written for a dating layer *inside* beep.
The user's directive turned it into a standalone iOS app on **Flutter +
Firebase**; this file records how each spec demand maps onto that stack and
every deviation the stack forced. The mechanic is unchanged: **a match
fires on mutual rejection** — two left swipes.

## Architecture

- **Firebase project `humble-app-bedca`** (asia-south1, Blaze). Auth
  (phone OTP — the only sign-in method; no passwords anywhere), Firestore,
  Storage, and Cloud Functions, all deployed — see "Deployed" below.
- **No app server.** Enforcement lives in `firestore.rules` — the client is
  untrusted by construction. 50 emulator tests (`rules-tests/`) prove the
  hard rules; they run offline in CI (needs JDK 21+ for the emulator).
- **Review-before-visibility, for people too.** Every profile is born
  `PENDING`; only an admin — an `admins/{uid}` doc granted from the
  console or `tool/grant_admin.sh`, with no client write path — can flip
  it `LIVE` or `REJECTED`. Reads by others, swipes in either direction,
  and match creation all demand LIVE on both sides. Content edits
  re-enter review; discovery toggles (snooze, radius, distance
  visibility, primary photo) don't.
- **Admin is staff, not a dating user.** `private/{uid}` and
  `profiles/{uid}` refuse `create` for any admin uid (`!isAdmin()` on
  both rules), so an admin account structurally can never consent to
  dating processing or hold a profile — not a UI convention, a write the
  database itself refuses. With no private doc, `amEligible()` is false
  forever, which locks the account out of every deck/swipe/match rule
  downstream for free. The router mirrors this: sign in as admin and the
  redirect sends you straight to `/admin`, skipping consent, profile
  setup, and the deck entirely, and pulls you back to `/admin` from any
  other route including `/chat/:id` — the app has exactly one screen for
  staff. The Review desk (Profiles / Reports / Identity tabs) covers
  photos too, so moderation works on Spark before the Vision function
  deploys, and carries its own sign-out since Settings — part of the
  dating flow — is unreachable from an admin account.
- **Match evaluation** — spec says "server-side and idempotent." Here the
  *rules* are the server: a match document can only be created when both
  swipe docs exist and both say LEFT (validated by system `get()`s, which
  callers cannot read), the doc id is the sorted uid pair, and create-only
  semantics make simultaneous swipes produce exactly one row. The client
  "attempts" the create after every left swipe; denial is the ordinary
  case, success IS the match event. RIGHT-RIGHT cannot create anything.
- **18+** — birthdate written once into `private/{uid}` (owner-readable
  only, immutable, deletable only after revocation); rules do timestamp
  math (6575 days) on every dating action, and the public card age is
  bounds-checked against the same birthdate so nobody lies more than a
  hair.
- **Location** — precise coordinates never leave the device. The profile
  stores one geohash5 cell (~4.9 km). Distance buckets (`nearby / 5–15 km /
  15+ km`) are computed from *cell centers* and frozen into the deck card.
  There is nothing finer in the database to leak, recompute, or subpoena.
- **Photos** — Storage uploads land as `PENDING` docs; only a reviewer (the
  in-app Review desk) or, on Blaze, the moderation Function can flip
  `LIVE`. Other users read `LIVE` only; reviewers also see pending
  originals. Moderation-before-visibility is structural, not procedural.
- **Chat** — Firestore subcollection, live via snapshots. Text only,
  1000-char cap, members only, OPEN matches only, silenced by blocks and
  by expiry (24 h to the first move, derived from `createdAt`).
- **Blocks** — permanent documents with no delete rule at all. Kill deck,
  match creation, and messaging in both directions.
- **Reports** — write-only queue; the IT Rules SLA clock (ack 24 h /
  resolve 15 d) derives from the server-stamped `createdAt`. Nobody can
  read reports from the client; review happens in the console.
- **DPDP** — consent version + server timestamp logged at grant;
  revocation (a) snoozes the profile out of every deck before the flag
  even lands (afterwards the profile can only be deleted, not edited),
  (b) strips eligibility instantly (every rule checks it), and (c)
  unlocks the purge path: own messages, matches closed *and self-redacted*
  (the counterpart keeps their conversation, but the leaver's name and
  photo are stripped from it — a third rules branch lets a revoked member
  remove only their own keys from `names`/`photos`, never the other
  person's), swipes, photos, counters, profile, private doc, then the Auth
  account itself.

## Deviations from the spec (what Spark forced — half since closed)

1. ~~Swipe limit is client-trusted~~ — **closed.** `enforceSwipeLimit`
   counts the swiper's UTC calendar day — the SAME window the rules and
   client use; an earlier rolling-24h version silently deleted honest
   users' morning swipes after a full evening — and deletes any swipe
   past 50. An honest client can never trip it (its own capped counter
   refuses first); only counter-skipping clients arrive here. Because the
   trigger runs post-write, an over-cap swipe can race into a match, so
   the function retracts that match (closedBy: 'limit') in the same pass,
   preserving the invariant that an OPEN match is backed by two live
   swipes.
2. ~~Chat rate limiting is client-side~~ — **closed.** The client still
   throttles to one send per 2 s as the humane pace, but that is a
   courtesy a tampered client can skip, and rules can validate a message
   without counting how many arrived in a window. `onMessage` now counts
   the sender's last 60 s across *every* conversation (a collection-group
   query) and deletes anything past 30 — far above human texting, well
   below scripted flooding. Folded into `onMessage` rather than added as
   its own trigger on purpose: two triggers would race, and a flood could
   ring the recipient's phone before the message was retracted. Here an
   over-limit message is deleted and never notified.
3. **Distance buckets are `<5 / 5–15 / 15+ km`** — the spec's `<2 / 2–5`
   split is unreachable from ~5 km cells, and that coarseness is the
   feature: the app cannot leak what it does not know.
4. **Deck building is client-side** (geohash-prefix queries + local
   filtering). A user who reverse-engineers the app could read eligible
   profiles outside their radius — the same class of data the deck already
   shows them, never anything finer than name/card/cell. Reverse-block
   pre-filtering also isn't possible client-side (you can't read who
   blocked you) — rules still make all contact impossible; blocked users
   may merely *see* a card that can never be swiped into anything, and
   when the rules refuse that swipe the client hides the card for the
   session and moves on.
5. **Text moderation is client-side length/shape caps + report/block.**
   Full server text screening joins the Functions phase.
6. ~~Expired matches stay OPEN forever~~ — **closed.** `closeExpiredMatches`
   runs hourly and closes matches past 24 h with no first move, scanning
   forward from a persisted cursor (`system/expiryCursor`). The cursor
   matters: a match older than 24 h can never gain a firstMoveAt (rules
   only accept one inside the window), so each match needs examining
   exactly once — and without the cursor, long-lived conversations would
   eventually fill any fixed query window and starve the scan.

## Why CocoaPods and not SwiftPM

Firebase needs iOS 15 and the project targets 15.0 in every
configuration, but under Flutter's SwiftPM integration that was not
enough. Flutter generates `ios/Flutter/ephemeral/.../Package.swift` with
its own hardcoded 13.0 minimum and only raises it to the project's target
inside `flutter build` / `flutter run`
(`SwiftPackageManager.updateMinimumDeployment`, called from
`ios/mac.dart` — never from `flutter pub get`). So every bare `pub get`
left 13.0 behind and the next **Xcode-driven** build failed on all four
Firebase products, while Flutter-driven builds kept working and hid it.
A scheme pre-action could not fix the build that discovered the problem
either, because Xcode loads the package graph before pre-actions run.

So iOS plugins use **CocoaPods** (`flutter config
--no-enable-swift-package-manager`, SwiftPM references stripped from
`project.pbxproj`). The deployment target comes from `ios/Podfile`
(`platform :ios, '15.0'`); nothing regenerates it, so nothing can undo
it. Verified by running the poisoning `flutter pub get` and then an
Xcode-equivalent Release device build, which now passes first time.

One caveat to revisit: Firebase has **deprecated CocoaPods** and will
stop publishing new versions there after **October 2026** (existing
versions keep working). Moving back to SwiftPM later means re-adding the
package reference and handling the 13.0 regeneration above — by then
Flutter may have closed that gap.

## Identity verification

A posed selfie, judged by a person. The flow is a strict state machine —
REQUESTED → POSED → PENDING → verdict — because the pose is the whole
mechanism and must be unforgeable: the client may only ASK, the
`assignVerificationPose` Function chooses the pose server-side, and the
rules refuse any client write that touches it. (The first version let
the client send its own pose, which would have let a catfish pick one to
fit a stolen photo; the release review caught it.) A decline also
revokes any badge already held.

Deliberately **not** automated. Cloud Vision does face *detection*, not
face *matching*, so automated comparison would need a different service —
and computing a face template would make this biometric data, a heavier
category under DPDP, for a badge a human can award by looking. No
template is computed or stored.

- The selfie is readable by the submitter and reviewers only, never by
  other users at any status, and is **deleted when the verdict lands**:
  `path` is cleared in the same write, so the record keeps the answer,
  not the face.
- `profiles.verified` is a claim other people rely on, so owners can
  never write it — `verifiedUntouched()` pins it across every owner
  write, and a separate admin branch limited to that one key sets it.

## Notifications

Humble sends exactly two: **you matched**, and **you have a message**.
Nothing promotional, nothing timed to pull people back — the spec's ban on
rewards that escalate contact volume covers pushes too. They exist because
the 24-hour first-move window is otherwise unfair: without them a match
can expire before either person learns it happened.

- **Message notifications carry the sender's name, never the text.** The
  same instinct as never storing a precise location: what stays off the
  lock screen and out of APNs cannot leak from there.
- `onMessage` re-checks blocks in both directions before sending. Rules
  already stop the message, but a block landing mid-flight must not still
  ring someone's phone.
- Tokens live in `push/{uid}/tokens/{token}`, owner-only in **both**
  directions — nobody can read another person's devices, and nobody can
  plant a token on someone else's account to receive their alerts. Dead
  tokens are pruned from FCM's response; sign-out and the DPDP purge both
  delete them.
- **Delivery requires the APNs key** to be uploaded to Firebase (user-side
  step 3). Everything else is deployed; without that key the functions run
  and send nothing.

## Deployed (Blaze)

Live on `humble-app-bedca`: Firestore rules and indexes, Storage rules,
and seven functions in asia-south1 — `moderatePhoto` (Storage finalize →
Vision SafeSearch → verdict, written as an update so a verdict can never
mint a pathless doc), `onMatch`, `onMessage`, `enforceSwipeLimit`,
hourly `closeExpiredMatches`, `assignVerificationPose`, and the
`deleteAccount` callable (Admin-SDK deletion has no recent-login
requirement, so the purge cannot strand people half-deleted). The default bucket `humble-app-bedca.firebasestorage.app`
is asia-south1, matching Firestore and the trigger region — a Gen2
storage trigger requires the function and bucket to share a location.
Verified end to end: an uploaded object was stamped `LIVE` within ten
seconds.

Deploying `functions` first failed with `iam.serviceAccounts.ActAs
denied` even though the deployer is project Owner. Gen2 storage triggers
need grants the CLI does not create:

```bash
gcloud iam service-accounts add-iam-policy-binding \
  703022210574-compute@developer.gserviceaccount.com \
  --member="user:<you>" --role="roles/iam.serviceAccountUser"
gcloud projects add-iam-policy-binding humble-app-bedca \
  --member="serviceAccount:703022210574-compute@developer.gserviceaccount.com" \
  --role="roles/eventarc.eventReceiver"   # and roles/run.invoker
gcloud projects add-iam-policy-binding humble-app-bedca \
  --member="serviceAccount:service-703022210574@gs-project-accounts.iam.gserviceaccount.com" \
  --role="roles/pubsub.publisher"
```

A one-day cleanup policy is set on the `gcf-artifacts` repository;
without it every deploy leaves build images that bill monthly.

## Explicitly not built (spec hard lines)

- Paid boosts, SuperSwipe/Spotlight equivalents — "any purchase that
  affects another user's experience" is banned, and stays banned.
- Video chat, payments — spec: later phases.
- Any reward that escalates contact volume.

## User-side steps

1. **Enable Phone sign-in** — Firebase console → Authentication → Sign-in
   method → Phone → Enable. Live SMS delivery requires billing (Blaze);
   test numbers added in the console work without it.
2. **Allow the SMS region** — Authentication → Settings → SMS region
   policy. New projects reject regions that are not explicitly allowed
   (`OPERATION_NOT_ALLOWED: SMS unable to be sent until this region
   enabled`), which is what silently blocked every +91 code. Keep it an
   allow-list, not "allow all": open policies are how SMS-pumping fraud
   bills you.
3. **Upload an APNs auth key** — Apple developer portal → Keys → new key
   with APNs enabled → download the `.p8` (offered once) → Firebase
   console → Project settings → Cloud Messaging → APNs authentication
   key, with the key ID and team ID (`MTASJM27KG`). The app carries the
   Push Notifications entitlement (`ios/Runner/Runner.entitlements`)
   solely so Firebase Auth can verify it with a silent push; without the
   key, sign-in still works but falls back to a reCAPTCHA web view.
4. **Appoint reviewers** — `sh tool/grant_admin.sh +91XXXXXXXXXX` (add
   `--revoke` to remove). It resolves the phone to its uid and writes
   `admins/{uid}`, after which the Review desk appears in that person's
   Settings. The account must have signed in once, or no uid exists yet.
   Admin is deliberately not a number baked into the app: rules check the
   document, and clients have no write path to that collection at all.
5. **Watch the bill.** A ₹1,000/month budget scoped to this project alerts
   billing admins at 50/90/100% of actual spend and at 100% forecast.
   Raise it when real traffic arrives — but note a budget only *notifies*,
   it never caps spending, so the SMS region allow-list stays the real
   defence against SMS-pumping fraud.
6. **Grievance officer + privacy policy** — fill the constants in
   `lib/core/legal.dart` (officer name, email, postal address, operator
   legal name, policy URL). Until they are set, Settings honestly says the
   officer is being appointed rather than printing a placeholder. The
   policy itself is drafted at `docs/PRIVACY.md` and needs its
   `{{PLACEHOLDER}}`s filled, a lawyer's review, and a public URL — App
   Store review will not proceed without one.
7. **Naming rights** — "Humble" and the mutual-rejection premise come from
   another performer's stand-up bit. Confirm rights or rename before any
   public listing. (Bundle id `com.skykraft.humble` and all copy carry the
   working title.)
