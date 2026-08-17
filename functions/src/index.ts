/**
 * Humble's server side.
 *
 * moderatePhoto: Storage finalize → Vision SafeSearch → LIVE or REJECTED.
 * Rejected originals are deleted immediately; the doc keeps the verdict so
 * the owner sees why their photo never appeared.
 *
 * onMatch / onMessage: the only two notifications Humble sends. Nothing
 * promotional, nothing designed to pull people back — the spec bans
 * rewards that escalate contact volume, and that applies to pushes too.
 * They exist because the 24-hour first-move window is otherwise unfair:
 * a match can expire before either person knows it happened.
 */
import { onObjectFinalized } from 'firebase-functions/v2/storage';
import {
  onDocumentCreated,
  onDocumentWritten,
} from 'firebase-functions/v2/firestore';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';
import { getStorage } from 'firebase-admin/storage';
import { ImageAnnotatorClient } from '@google-cloud/vision';

initializeApp();
const vision = new ImageAnnotatorClient();

const BLOCKING = new Set(['LIKELY', 'VERY_LIKELY']);
const REGION = 'asia-south1';

/**
 * Deliver to every device a user has registered, and prune the tokens FCM
 * reports as dead so the list cannot grow stale forever.
 */
async function notify(
  uid: string,
  notification: { title: string; body: string },
  data: Record<string, string>,
): Promise<void> {
  const db = getFirestore();
  const tokensSnap = await db.collection(`push/${uid}/tokens`).get();
  const tokens = tokensSnap.docs.map((d) => d.id);
  if (tokens.length === 0) return;

  const res = await getMessaging().sendEachForMulticast({
    tokens,
    notification,
    data,
    // No badge count: nothing in the app clears one, and a badge that
    // never clears is worse than no badge at all.
    apns: {
      payload: { aps: { sound: 'default' } },
    },
  });

  await Promise.all(
    res.responses.flatMap((r, i) => {
      const code = r.error?.code ?? '';
      const dead =
        code.includes('registration-token-not-registered') ||
        code.includes('invalid-argument');
      return dead ? [db.doc(`push/${uid}/tokens/${tokens[i]}`).delete()] : [];
    }),
  );
}

export const moderatePhoto = onObjectFinalized(
  { region: 'asia-south1', memory: '512MiB' },
  async (event) => {
    const path = event.data.name ?? '';
    const m = path.match(/^photos\/([^/]+)\/([^/]+)$/);
    if (!m) return;
    const [, uid, photoId] = m;

    const docRef = getFirestore().doc(`photos/${uid}/items/${photoId}`);
    const [result] = await vision.safeSearchDetection(
      `gs://${event.data.bucket}/${path}`,
    );
    const safe = result.safeSearchAnnotation;
    const bad =
      !safe ||
      BLOCKING.has(String(safe.adult)) ||
      BLOCKING.has(String(safe.violence)) ||
      BLOCKING.has(String(safe.racy));

    // The verdict is an UPDATE, never a merge-create: a merge racing the
    // client's registration write used to mint a pathless LIVE doc the
    // client could then never create over. The client now registers the
    // doc before uploading; the wait covers clock skew on that ordering.
    let registered = (await docRef.get()).exists;
    if (!registered) {
      await new Promise((r) => setTimeout(r, 5000));
      registered = (await docRef.get()).exists;
    }

    if (bad) {
      await getStorage().bucket(event.data.bucket).file(path).delete()
        .catch(() => undefined);
      if (registered) {
        await docRef.update({ status: 'REJECTED', verdictAt: new Date() });
      }
      return;
    }
    if (!registered) {
      console.warn(`photo ${path} has no Firestore doc; leaving unmoderated`);
      return;
    }
    await docRef.update({ status: 'LIVE', verdictAt: new Date() });
  },
);

/**
 * A match was born from two left swipes. Tell both people, using the names
 * already frozen into the match document — never re-reading their profiles,
 * which would leak nothing extra but would cost two reads for no reason.
 */
export const onMatch = onDocumentCreated(
  { document: 'matches/{pair}', region: REGION },
  async (event) => {
    const m = event.data?.data();
    if (!m || m.status !== 'OPEN') return;
    const users: string[] = m.users ?? [];
    const names: Record<string, string> = m.names ?? {};

    await Promise.all(
      users.map((uid) => {
        const other = users.find((u) => u !== uid);
        const name = (other && names[other]) || 'Someone';
        return notify(
          uid,
          {
            title: 'You both said no',
            body: `${name} passed on you too. You have 24 hours to say something.`,
          },
          { type: 'match', matchId: event.params.pair },
        );
      }),
    );
  },
);

/**
 * A message arrived. The sender's name goes in the notification; the text
 * does not. Message contents stay inside the app, off the lock screen and
 * out of APNs — the same instinct as never storing a precise location.
 */
export const onMessage = onDocumentCreated(
  { document: 'matches/{pair}/messages/{messageId}', region: REGION },
  async (event) => {
    const msg = event.data?.data();
    if (!msg) return;
    const senderId: string = msg.senderId;

    // Hard rate limit, checked BEFORE anything else in this trigger.
    // The client throttles sends to one per 2 s, but that is a courtesy a
    // tampered client can skip, and rules can validate a message without
    // being able to count how many arrived in a window. 30 a minute
    // across every conversation is far above human texting and well
    // below scripted flooding.
    //
    // Deliberately folded into onMessage rather than added as its own
    // trigger: a separate trigger would race this one, and a flood could
    // ring the recipient's phone before the message was retracted. Here,
    // an over-limit message is deleted and never notified.
    const since = new Date(Date.now() - 60 * 1000);
    const burst = await getFirestore()
      .collectionGroup('messages')
      .where('senderId', '==', senderId)
      .where('at', '>', since)
      .count()
      .get();
    if (burst.data().count > 30) {
      await event.data?.ref.delete();
      console.warn(`rate-limited ${senderId}: ${burst.data().count}/min`);
      return;
    }

    const matchSnap = await getFirestore()
      .doc(`matches/${event.params.pair}`)
      .get();
    const match = matchSnap.data();
    if (!match || match.status !== 'OPEN') return;

    const recipient = (match.users ?? []).find((u: string) => u !== senderId);
    if (!recipient) return;

    // A block can land between the send and this trigger; rules stop the
    // message, but re-check here so a race cannot ring someone's phone.
    const [a, b] = await Promise.all([
      getFirestore().doc(`blocks/${recipient}/list/${senderId}`).get(),
      getFirestore().doc(`blocks/${senderId}/list/${recipient}`).get(),
    ]);
    if (a.exists || b.exists) return;

    const name = (match.names ?? {})[senderId] || 'Someone';
    await notify(
      recipient,
      { title: name, body: 'sent you a message' },
      { type: 'message', matchId: event.params.pair },
    );
  },
);

/**
 * The 50-a-day swipe limit, enforced where a tampered client cannot
 * reach — and in the SAME window the rules and the honest client use:
 * the UTC calendar day. An earlier version counted a rolling 24 hours,
 * which silently deleted honest users' morning swipes after a full
 * evening (the day counter had reset; the rolling window had not) —
 * and a deleted LEFT swipe would have made that pair unmatchable
 * forever. Aligned windows mean an honest client can never trip this:
 * its own capped counter transaction refuses the 51st same-day swipe
 * first. Only a client that skipped the counter can arrive here.
 *
 * The trigger runs after the write, so an over-cap swipe can race its
 * way into a match before being deleted. Deleting the swipe alone would
 * leave a match whose fuel no longer exists, so the raced match is
 * retracted in the same pass.
 */
export const enforceSwipeLimit = onDocumentCreated(
  { document: 'swipes/{uid}/out/{target}', region: REGION },
  async (event) => {
    const { uid, target } = event.params;
    const now = new Date();
    const utcDayStart = new Date(
      Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()),
    );
    const today = await getFirestore()
      .collection(`swipes/${uid}/out`)
      .where('at', '>=', utcDayStart)
      .count()
      .get();
    if (today.data().count <= 50) return;

    await event.data?.ref.delete();

    // If the doomed swipe already produced a match, retract that too —
    // the invariant is that an OPEN match is backed by two live swipes.
    const pair = [uid, target].sort().join('_');
    const matchRef = getFirestore().doc(`matches/${pair}`);
    const match = await matchRef.get();
    if (match.exists && match.data()?.status === 'OPEN') {
      await matchRef.update({ status: 'CLOSED', closedBy: 'limit' });
      console.log(`retracted over-limit match ${pair}`);
    }
  },
);

/**
 * Close matches that expired without a first move.
 *
 * The message rule already refuses to deliver into them, so this changes
 * no permission — it exists so the record says what is true.
 *
 * The scan keeps a forward-only cursor (system/expiryCursor). Once a
 * match is older than 24 h it can never gain a firstMoveAt (the rules
 * only accept one inside the window), so every match needs examining
 * exactly once: dead ones are closed, conversations are passed over
 * forever. Without the cursor, long-lived conversations would
 * eventually fill any fixed-size query window and starve the scan.
 */
export const closeExpiredMatches = onSchedule(
  { schedule: 'every 60 minutes', region: REGION },
  async () => {
    const db = getFirestore();
    const cutoff = new Date(Date.now() - 24 * 60 * 60 * 1000);
    const cursorRef = db.doc('system/expiryCursor');
    let after = (await cursorRef.get()).data()?.createdAt ?? null;
    let closed = 0;

    for (let page = 0; page < 20; page++) {
      let q = db
        .collection('matches')
        .where('status', '==', 'OPEN')
        .where('createdAt', '<', cutoff)
        .orderBy('createdAt')
        .limit(400);
      if (after) q = q.startAfter(after);
      const snap = await q.get();
      if (snap.empty) break;

      const dead = snap.docs.filter((d) => !d.data().firstMoveAt);
      if (dead.length > 0) {
        const batch = db.batch();
        for (const d of dead) {
          batch.update(d.ref, { status: 'CLOSED', closedBy: 'expiry' });
        }
        await batch.commit();
        closed += dead.length;
      }
      after = snap.docs[snap.docs.length - 1].data().createdAt;
      if (snap.size < 400) break;
    }

    if (after) await cursorRef.set({ createdAt: after });
    if (closed > 0) console.log(`closed ${closed} expired matches`);
  },
);

/**
 * Assign the verification pose, server-side.
 *
 * The pose is the entire mechanism — a photo lifted from someone else's
 * account can show a face, but not that face holding the gesture that
 * was assigned AFTER the request. So the client may only ever ask
 * (status REQUESTED); the pose is chosen here, where a tampered client
 * cannot reach, and the rules refuse any client write that touches it.
 */
const POSES = [
  'Hold up three fingers next to your face',
  'Rest your chin on your hand',
  'Touch your left ear with your right hand',
  'Give a thumbs down (sorry)',
  'Hold up a peace sign below your chin',
  'Place your palm flat on your forehead',
];

export const assignVerificationPose = onDocumentWritten(
  { document: 'verifications/{uid}', region: REGION },
  async (event) => {
    const afterDoc = event.data?.after;
    if (!afterDoc?.exists) return;
    if (afterDoc.data()?.status !== 'REQUESTED') return;
    const pose = POSES[Math.floor(Math.random() * POSES.length)];
    await afterDoc.ref.update({ pose, status: 'POSED' });
  },
);

/**
 * Delete the caller's Auth account.
 *
 * The client-side delete() demands a recent sign-in, and the purge flow
 * cannot satisfy that: by the time it fails, the person's data is gone
 * and the screens that could re-authenticate them are unreachable. The
 * Admin SDK has no recency requirement, and knowing who is asking is
 * exactly what the callable's verified ID token provides.
 */
export const deleteAccount = onCall({ region: REGION }, async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError('unauthenticated', 'Sign in first.');
  }
  await getAuth().deleteUser(uid);
});
