/**
 * Humble moderation functions. Deployable once the project is on Blaze —
 * until then the client keeps photo docs PENDING and nobody else can see
 * them (Firestore rules gate reads on status == 'LIVE').
 *
 * moderatePhoto: Storage finalize → Vision SafeSearch → LIVE or REJECTED.
 * Rejected originals are deleted immediately; the doc keeps the verdict so
 * the owner sees why their photo never appeared.
 */
import { onObjectFinalized } from 'firebase-functions/v2/storage';
import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { ImageAnnotatorClient } from '@google-cloud/vision';

initializeApp();
const vision = new ImageAnnotatorClient();

const BLOCKING = new Set(['LIKELY', 'VERY_LIKELY']);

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
