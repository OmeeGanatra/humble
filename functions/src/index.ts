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
import { onDocumentCreated } from 'firebase-functions/v2/firestore';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { initializeApp } from 'firebase-admin/app';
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

    if (bad) {
      await getStorage().bucket(event.data.bucket).file(path).delete()
        .catch(() => undefined);
      await docRef.set(
        { status: 'REJECTED', verdictAt: new Date() },
        { merge: true },
      );
      return;
    }
    await docRef.set({ status: 'LIVE', verdictAt: new Date() }, { merge: true });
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
 * A rolling 24-hour swipe limit, enforced where the client cannot reach.
 *
 * The rules cap a per-day counter at 50, but a tampered client can simply
 * skip the counter write — rules can compare a document to itself, not
 * count documents in a window. This trigger does the counting: on every
 * swipe it looks back 24 hours and, past the cap, deletes the swipe it
 * just saw. The person is over their limit, so the swipe never happened.
 *
 * Deleting rather than flagging keeps the invariant the match rule relies
 * on: a swipe document existing means that swipe counted.
 */
export const enforceSwipeLimit = onDocumentCreated(
  { document: 'swipes/{uid}/out/{target}', region: REGION },
  async (event) => {
    const uid = event.params.uid;
    const since = new Date(Date.now() - 24 * 60 * 60 * 1000);
    const recent = await getFirestore()
      .collection(`swipes/${uid}/out`)
      .where('at', '>', since)
      .count()
      .get();

    if (recent.data().count > 50) {
      await event.data?.ref.delete();
    }
  },
);

/**
 * Close matches that expired without a first move.
 *
 * The message rule already refuses to deliver into them, so this changes
 * no permission — it exists so the record says what is true. An expired
 * match was previously OPEN forever, sitting in both people's lists as
 * something that might still happen.
 *
 * Runs hourly; the 24-hour window means an hour of lag is invisible.
 */
export const closeExpiredMatches = onSchedule(
  { schedule: 'every 60 minutes', region: REGION },
  async () => {
    const cutoff = new Date(Date.now() - 24 * 60 * 60 * 1000);
    const stale = await getFirestore()
      .collection('matches')
      .where('status', '==', 'OPEN')
      .where('createdAt', '<', cutoff)
      .limit(400)
      .get();

    const dead = stale.docs.filter((d) => !d.data().firstMoveAt);
    if (dead.length === 0) return;

    const batch = getFirestore().batch();
    for (const d of dead) {
      batch.update(d.ref, { status: 'CLOSED', closedBy: 'expiry' });
    }
    await batch.commit();
    console.log(`closed ${dead.length} expired matches`);
  },
);
