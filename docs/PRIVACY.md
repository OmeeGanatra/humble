# Humble — Privacy Policy

**Status: DRAFT.** Every `{{PLACEHOLDER}}` must be filled and the whole
document reviewed by a lawyer before it is published or submitted to App
Store Connect. It was written against what the code actually does (see
`STACK.md` and `firestore.rules`), so if you change how data is handled,
change this too.

**Effective date:** {{EFFECTIVE_DATE}}
**Consent version:** `humble-consent-2026-08-13.2`
**Operator (data fiduciary):** SkyKraft, {{OPERATOR_ADDRESS}}

---

## 1. The short version

Humble is a dating app with one inversion: a match is created when two
people both swipe left on each other. To do that we store the profile you
write, your photos, your swipes, your matches and messages, and a **coarse
location cell about 5 km across**.

Three things worth knowing up front:

- **We never store your exact location.** Your device turns your position
  into a ~5 km grid cell and only that cell is sent to us. There is nothing
  more precise in our database to leak, sell, or be compelled to hand over.
- **We never show your date of birth to anyone.** It is written once, can
  never be edited, and is used only to prove you are 18 or older.
- **A human reviews every profile and photo** before anyone else can see it.

## 2. Who we are

Humble is operated by SkyKraft ("we", "us"). We are the data
fiduciary for the personal data described here under India's Digital
Personal Data Protection Act, 2023 (DPDP).

Questions about this policy or how your data is processed:
grievance@skykraft.in.

## 3. Who can use Humble

Humble is for adults only. You must be **18 or older**. This is enforced on
our servers against the date of birth you provide, not merely asked. We do
not knowingly process the data of anyone under 18; if we learn that we
have, we delete the account.

## 4. What we collect, and why

We collect only what the product needs. There is no advertising SDK, no
analytics SDK, no tracking across other apps or websites, and we do not
sell personal data.

### 4.1 Account

| Data | Why |
|---|---|
| Phone number | The only way to sign in. Verified by a one-time SMS code. We do not use passwords. |
| Date of birth | To enforce the 18+ rule and to compute the age shown on your card. Stored privately, never displayed, and never editable after it is set. |
| Consent record | The version of this policy you accepted and the server timestamp when you accepted it, as DPDP requires. |

### 4.2 Your profile

Your first name, age, gender, who you want to be shown, your intention, an
optional bio, up to three prompt answers, up to eight interests, and
optional height, work, and education. All of it is written by you and shown
to other users once approved.

### 4.3 Photos

Photos you upload. They are stored privately and are **not visible to
anyone else until a reviewer approves them**. Rejected photos are deleted.
Where automated screening is enabled, photos are also checked by Google
Cloud Vision before a person sees them.

### 4.4 Location — the important part

When you save your profile, the app asks for your location. Your **device**
converts it into a single geohash cell roughly 4.9 km on a side, and only
that cell string is sent to us. Precise coordinates never leave your phone.

Distances shown on cards are computed from the centres of those cells and
shown only as coarse bands — "nearby", "5–15 km", or "15+ km". We cannot
compute anything finer, because we never had anything finer. You can hide
distance entirely in Settings.

### 4.5 Activity

| Data | Why | Who can see it |
|---|---|---|
| Swipes (left/right, per person, timestamped) | To create matches on mutual left swipes and to avoid showing you the same person twice | **Nobody but you.** Not even the person you swiped on. |
| Matches | To run the conversation, including the 24-hour first-message window | Both members |
| Messages (text only, ≤1000 characters) | To let matched people talk | Both members; reviewers only if reported |
| Blocks | To make contact impossible in both directions, permanently | You. The blocked person is never told. |
| Reports (reason, optional detail, and up to 10 recent messages for context) | To investigate safety complaints | Our reviewers only |
| A daily swipe counter | To enforce the 50-swipe daily limit | You |

### 4.6 Verification selfie (optional)

If you choose to get verified, we assign you a pose — chosen on our
servers after you ask, so it cannot be predicted — and you take one
selfie holding it. That selfie is seen by our reviewers only, is never
shown to any other user, is never added to your profile, and is
**deleted the moment the reviewer decides**. We keep the outcome (a
badge, or not), never the image, and we do not compute or store any
biometric template from it.

## 5. Human and automated review

Every profile and every photo is reviewed by a trained reviewer before it
becomes visible to other users. Reviewers can see submitted profiles and
photos — including pending ones — and can approve or decline them. They
cannot read your messages unless a report includes them, and they can never
read your swipes or your date of birth.

Automated screening (Google Cloud Vision SafeSearch) may reject a photo
before a human sees it. If a decision affects you, you can edit and
resubmit, or contact the Grievance Officer in section 10.

## 6. Legal basis

We process your data on the basis of the **consent** you give during
onboarding, which is recorded with its version and a server timestamp.
Safety data (blocks and reports) is also retained to protect our users and
to comply with law.

You can withdraw consent at any time in **Settings → Revoke consent &
delete everything**. Withdrawal removes you from every deck immediately and
starts the deletion described in section 8.

## 7. Who we share it with

We do not sell your data or share it for advertising. We use Google's
Firebase as our infrastructure processor:

- **Firebase Authentication** — phone sign-in and the SMS code
- **Cloud Firestore** — profiles, swipes, matches, messages, safety records
- **Cloud Storage** — photos
- **Cloud Functions and Cloud Vision** — automated photo screening

Data is stored in Google's **asia-south1 (Mumbai)** region. SMS delivery
involves your mobile operator. We may disclose data where the law compels
us to — and note that because of section 4.4, precise location is not
something we are able to disclose.

## 8. Deleting your account — including what survives

Deleting your account removes, permanently: your profile, your photos
(files and records), your verification record and any selfie still
awaiting review, your notification tokens, your swipes, your daily
counters, your date of birth and consent record, **the messages you
sent**, and your login itself.

Your name and photo are removed from your matches too: the conversation
record survives for the other person, because it is their record of their
own chat, but your first name and photo reference are stripped out of it
and you appear only as "Someone".

Be aware of what does **not** disappear, so this is not a surprise:

- **The match itself is closed rather than erased**, in the redacted form
  just described.
- **Messages the other person sent stay with them.** We delete your side of
  the conversation, not theirs. If they quoted something you wrote inside
  their own message, that text is part of their message and remains.
- **Blocks are permanent and are never deleted**, in either direction. They
  are what keeps a blocked person from reaching someone again, so removing
  them would defeat the safety promise.
- **Reports are retained** so that a pattern of abuse cannot be erased by
  the person responsible deleting their account.

## 9. Your rights

Under the DPDP Act you may: get a summary of the data we hold about you and
who we shared it with; have inaccurate data corrected; have your data
erased; nominate someone to exercise these rights if you die or become
incapacitated; and complain to the Data Protection Board of India.

Most of this is in the app: **Settings → Download my data** gives you a
file containing everything we hold about you, edit your profile to correct
it, and **Settings → Revoke consent & delete everything** erases it. For
anything else, write to grievance@skykraft.in.

Two things in that file are summarised rather than listed, because they
are as much other people's data as yours: swipes appear as counts, not as
a list of who you passed on, and conversations include only the messages
you sent.

## 10. Grievance Officer

As required by the Information Technology (Intermediary Guidelines and
Digital Media Ethics Code) Rules, 2021:

- **Name:** Omee Ganatra
- **Email:** grievance@skykraft.in
- **Address:** {{GRIEVANCE_ADDRESS}}

We acknowledge complaints within **24 hours** and resolve them within **15
days**. You can also report any profile or conversation from inside the app
— every screen that shows a person has a report control.

## 11. Security

Access is enforced on the server, not in the app: our security rules decide
what each account may read and write, and the app is treated as untrusted.
Your swipes, your date of birth, and reports about others are unreadable by
other users by construction. No system is perfectly secure, but the design
goal is that a breach exposes as little as possible — which is why precise
location is never collected.

## 12. Changes

If we change this policy in a way that affects how we use your data, we
will raise the consent version and ask you to accept it again. Continued
use after a material change requires fresh consent.

## 13. Contact

SkyKraft
{{OPERATOR_ADDRESS}}
grievance@skykraft.in
