/**
 * Security-rules tests — the executable form of docs/HUMBLE.md's hard
 * rules. Runs offline against the Firestore emulator:
 *
 *   cd humble/rules-tests && npm test
 */
import { readFileSync } from 'node:fs';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  type RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  serverTimestamp,
  setDoc,
  updateDoc,
  Timestamp,
} from 'firebase/firestore';

let env: RulesTestEnvironment;

const yearsAgo = (y: number) =>
  Timestamp.fromDate(new Date(Date.now() - y * 365.25 * 24 * 3600 * 1000));

// Anna and Ben are consenting adults; Kid is 17; Sam never consented.
const ANNA = 'anna';
const BEN = 'ben';
const KID = 'kid';
const SAM = 'sam';
const PAIR = [ANNA, BEN].sort().join('_');

const db = (uid?: string) =>
  uid ? env.authenticatedContext(uid).firestore() : env.unauthenticatedContext().firestore();

async function seedAdult(uid: string, age = 30) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'private', uid), {
      birthDate: yearsAgo(age),
      consentVersion: 'humble-consent-1',
      consentAt: Timestamp.now(),
    });
    await setDoc(doc(ctx.firestore(), 'profiles', uid), {
      name: uid,
      age,
      gender: 'NB',
      seeking: ['W', 'M', 'NB'],
      bio: '',
      prompts: [],
      interests: [],
      intention: 'FIGURING_OUT',
      cell: 'tek3p',
      radiusKm: 25,
      hideDistance: false,
      active: true,
      updatedAt: Timestamp.now(),
    });
  });
}

async function seedSwipe(actor: string, target: string, dir: 'L' | 'R') {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'swipes', actor, 'out', target), {
      dir,
      at: Timestamp.now(),
    });
  });
}

async function seedOpenMatch(over = {}) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'matches', PAIR), {
      users: [ANNA, BEN].sort(),
      status: 'OPEN',
      createdAt: Timestamp.now(),
      ...over,
    });
  });
}

const matchPayload = () => ({
  users: [ANNA, BEN].sort(),
  status: 'OPEN',
  createdAt: serverTimestamp(),
  names: { [ANNA]: 'anna', [BEN]: 'ben' },
  photos: {},
});

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'humble-app-bedca',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8') },
  });
});
afterAll(() => env.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  await seedAdult(ANNA);
  await seedAdult(BEN);
});

describe('age gate', () => {
  test('under-18 cannot create the private doc', async () => {
    await assertFails(
      setDoc(doc(db(KID), 'private', KID), {
        birthDate: yearsAgo(17),
        consentVersion: 'humble-consent-1',
        consentAt: serverTimestamp(),
      }),
    );
  });

  test('adult can; DOB is immutable afterwards', async () => {
    await assertSucceeds(
      setDoc(doc(db(SAM), 'private', SAM), {
        birthDate: yearsAgo(21),
        consentVersion: 'humble-consent-1',
        consentAt: serverTimestamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(db(SAM), 'private', SAM), { birthDate: yearsAgo(35) }),
    );
  });

  test('a 17-year-old with a forged private doc still cannot act', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'private', KID), {
        birthDate: yearsAgo(17),
        consentVersion: 'humble-consent-1',
        consentAt: Timestamp.now(),
      });
    });
    await assertFails(
      setDoc(doc(db(KID), 'swipes', KID, 'out', ANNA), {
        dir: 'L',
        at: serverTimestamp(),
      }),
    );
  });

  test('public age cannot stray from the verified DOB', async () => {
    const profile = (age: number) => ({
      name: 'anna', age, gender: 'W', seeking: ['M'], bio: '', prompts: [],
      interests: [], intention: 'CASUAL', cell: 'tek3p', radiusKm: 25,
      hideDistance: false, active: true, updatedAt: serverTimestamp(),
    });
    await assertSucceeds(setDoc(doc(db(ANNA), 'profiles', ANNA), profile(30)));
    await assertFails(setDoc(doc(db(ANNA), 'profiles', ANNA), profile(45)));
    await assertFails(setDoc(doc(db(ANNA), 'profiles', ANNA), profile(21)));
  });
});

describe('profile field hardening', () => {
  // Everything in this document renders on strangers' screens; malformed
  // or unbounded fields must die at the write.
  const base = () => ({
    name: 'anna', age: 30, gender: 'W', seeking: ['M'], bio: '', prompts: [],
    interests: [], intention: 'CASUAL', cell: 'tek3p', radiusKm: 25,
    hideDistance: false, active: true, updatedAt: serverTimestamp(),
  });
  const anna = () => doc(db(ANNA), 'profiles', ANNA);

  test('malformed prompt elements cannot be published', async () => {
    await assertFails(setDoc(anna(), { ...base(), prompts: [{}] }));
    await assertFails(setDoc(anna(), { ...base(), prompts: [7] }));
    await assertFails(
      setDoc(anna(), { ...base(), prompts: [{ q: 'hill', a: 'x'.repeat(161) }] }),
    );
    await assertSucceeds(
      setDoc(anna(), { ...base(), prompts: [{ q: 'A hill I will die on', a: 'chai > coffee' }] }),
    );
  });

  test('junk in list elements and optional fields is refused', async () => {
    await assertFails(setDoc(anna(), { ...base(), interests: [42] }));
    await assertFails(setDoc(anna(), { ...base(), seeking: ['X'] }));
    await assertFails(setDoc(anna(), { ...base(), work: 'x'.repeat(61) }));
    await assertFails(setDoc(anna(), { ...base(), heightCm: 'tall' }));
    await assertFails(setDoc(anna(), { ...base(), cell: 'a' }));
    await assertFails(
      setDoc(anna(), { ...base(), primaryPhoto: `photos/${BEN}/pic1` }),
    );
    await assertSucceeds(setDoc(anna(), {
      ...base(),
      interests: ['Chai'],
      work: 'Chaiwala',
      education: 'IIT',
      heightCm: 170,
      primaryPhoto: `photos/${ANNA}/abc123`,
    }));
  });
});

describe('swipes', () => {
  test('write-once, owner-only, unreadable by the target', async () => {
    await assertSucceeds(
      setDoc(doc(db(ANNA), 'swipes', ANNA, 'out', BEN), {
        dir: 'L',
        at: serverTimestamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db(ANNA), 'swipes', ANNA, 'out', BEN), {
        dir: 'R',
        at: serverTimestamp(),
      }),
    );
    await assertFails(getDoc(doc(db(BEN), 'swipes', ANNA, 'out', BEN)));
  });

  test('non-consented user cannot swipe', async () => {
    await assertFails(
      setDoc(doc(db(SAM), 'swipes', SAM, 'out', ANNA), {
        dir: 'L',
        at: serverTimestamp(),
      }),
    );
  });
});

describe('match creation — the core mechanic', () => {
  test('mutual LEFT creates the match', async () => {
    await seedSwipe(ANNA, BEN, 'L');
    await seedSwipe(BEN, ANNA, 'L');
    await assertSucceeds(setDoc(doc(db(ANNA), 'matches', PAIR), matchPayload()));
  });

  test('mutual RIGHT stays silent', async () => {
    await seedSwipe(ANNA, BEN, 'R');
    await seedSwipe(BEN, ANNA, 'R');
    await assertFails(setDoc(doc(db(ANNA), 'matches', PAIR), matchPayload()));
  });

  test('mixed pair stays silent', async () => {
    await seedSwipe(ANNA, BEN, 'L');
    await seedSwipe(BEN, ANNA, 'R');
    await assertFails(setDoc(doc(db(ANNA), 'matches', PAIR), matchPayload()));
  });

  test('one-sided LEFT stays silent', async () => {
    await seedSwipe(ANNA, BEN, 'L');
    await assertFails(setDoc(doc(db(ANNA), 'matches', PAIR), matchPayload()));
  });

  test('simultaneous swipes cannot double-create (deterministic id)', async () => {
    await seedSwipe(ANNA, BEN, 'L');
    await seedSwipe(BEN, ANNA, 'L');
    await assertSucceeds(setDoc(doc(db(ANNA), 'matches', PAIR), matchPayload()));
    // The loser of the race hits an existing doc; create-only rules make
    // the second attempt a rules failure, not a duplicate.
    await assertFails(setDoc(doc(db(BEN), 'matches', PAIR), matchPayload()));
  });

  test('an outsider cannot forge a match for two other users', async () => {
    await seedSwipe(ANNA, BEN, 'L');
    await seedSwipe(BEN, ANNA, 'L');
    await seedAdult(SAM);
    await assertFails(setDoc(doc(db(SAM), 'matches', PAIR), matchPayload()));
  });

  test('a block in either direction prevents the match', async () => {
    await seedSwipe(ANNA, BEN, 'L');
    await seedSwipe(BEN, ANNA, 'L');
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'blocks', BEN, 'list', ANNA), {
        at: Timestamp.now(),
      });
    });
    await assertFails(setDoc(doc(db(ANNA), 'matches', PAIR), matchPayload()));
  });

  test('denormalized names and photos must be sane', async () => {
    await seedSwipe(ANNA, BEN, 'L');
    await seedSwipe(BEN, ANNA, 'L');
    // Oversized name — the profile's 40-char cap cannot be bypassed here.
    await assertFails(setDoc(doc(db(ANNA), 'matches', PAIR), {
      ...matchPayload(),
      names: { [ANNA]: 'x'.repeat(41), [BEN]: 'ben' },
    }));
    // A member's name missing entirely.
    await assertFails(setDoc(doc(db(ANNA), 'matches', PAIR), {
      ...matchPayload(),
      names: { [ANNA]: 'anna' },
    }));
    // A photo path outside the pictured member's own Storage namespace.
    await assertFails(setDoc(doc(db(ANNA), 'matches', PAIR), {
      ...matchPayload(),
      photos: { [ANNA]: `photos/${SAM}/stolen1` },
    }));
    await assertSucceeds(setDoc(doc(db(ANNA), 'matches', PAIR), {
      ...matchPayload(),
      photos: { [ANNA]: `photos/${ANNA}/pic1` },
    }));
  });

  test('names and photos are frozen after creation', async () => {
    await seedOpenMatch({
      names: { [ANNA]: 'anna', [BEN]: 'ben' },
      photos: {},
    });
    await assertFails(updateDoc(doc(db(BEN), 'matches', PAIR), {
      status: 'CLOSED',
      closedBy: BEN,
      names: { [ANNA]: 'anna', [BEN]: 'someone else' },
    }));
  });
});

describe('chat', () => {
  const msg = (uid: string) => ({
    senderId: uid,
    text: 'hey, so we both said no',
    at: serverTimestamp(),
  });

  test('members chat while OPEN; outsiders never', async () => {
    await seedOpenMatch();
    const msgs = (uid: string) =>
      doc(collection(db(uid), 'matches', PAIR, 'messages'));
    await assertSucceeds(setDoc(msgs(ANNA), msg(ANNA)));
    await seedAdult(SAM);
    await assertFails(setDoc(msgs(SAM), msg(SAM)));
    await assertFails(getDoc(doc(db(SAM), 'matches', PAIR)));
  });

  test('sender identity cannot be forged', async () => {
    await seedOpenMatch();
    await assertFails(
      setDoc(doc(collection(db(ANNA), 'matches', PAIR, 'messages')), msg(BEN)),
    );
  });

  test('closing is member-only, terminal, and silences the chat', async () => {
    await seedOpenMatch();
    await seedAdult(SAM);
    await assertFails(
      updateDoc(doc(db(SAM), 'matches', PAIR), { status: 'CLOSED', closedBy: SAM }),
    );
    await assertSucceeds(
      updateDoc(doc(db(BEN), 'matches', PAIR), { status: 'CLOSED', closedBy: BEN }),
    );
    await assertFails(
      setDoc(doc(collection(db(ANNA), 'matches', PAIR, 'messages')), msg(ANNA)),
    );
    await assertFails(
      updateDoc(doc(db(ANNA), 'matches', PAIR), { status: 'OPEN' }),
    );
  });

  test('a block after matching kills the conversation', async () => {
    await seedOpenMatch();
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'blocks', ANNA, 'list', BEN), {
        at: Timestamp.now(),
      });
    });
    await assertFails(
      setDoc(doc(collection(db(BEN), 'matches', PAIR, 'messages')), msg(BEN)),
    );
  });

  test('expired match with no first move refuses messages', async () => {
    await seedOpenMatch({
      createdAt: Timestamp.fromMillis(Date.now() - 25 * 3600 * 1000),
    });
    await assertFails(
      setDoc(doc(collection(db(ANNA), 'matches', PAIR, 'messages')), msg(ANNA)),
    );
  });

  test('a first move before expiry keeps the match alive after it', async () => {
    await seedOpenMatch();
    await assertSucceeds(
      updateDoc(doc(db(ANNA), 'matches', PAIR), { firstMoveAt: serverTimestamp() }),
    );
    await assertFails(
      updateDoc(doc(db(BEN), 'matches', PAIR), { firstMoveAt: serverTimestamp() }),
    );
  });

  test('closed chats stay sealed; revocation opens them only for purge', async () => {
    await seedOpenMatch();
    let msgId = '';
    await env.withSecurityRulesDisabled(async (ctx) => {
      const ref = doc(collection(ctx.firestore(), 'matches', PAIR, 'messages'));
      msgId = ref.id;
      await setDoc(ref, { senderId: ANNA, text: 'hi', at: Timestamp.now() });
      await updateDoc(doc(ctx.firestore(), 'matches', PAIR), {
        status: 'CLOSED',
        closedBy: BEN,
      });
    });
    const mine = doc(db(ANNA), 'matches', PAIR, 'messages', msgId);
    await assertFails(getDoc(mine));
    await assertFails(deleteDoc(mine));
    await updateDoc(doc(db(ANNA), 'private', ANNA), {
      revokedAt: serverTimestamp(),
    });
    // The purge path: enumerate own messages, then delete them.
    await assertSucceeds(getDoc(mine));
    await assertSucceeds(deleteDoc(mine));
  });
});

describe('photos — moderation before visibility', () => {
  test('owner creates PENDING only; LIVE is unforgeable', async () => {
    const item = doc(db(ANNA), 'photos', ANNA, 'items', 'p1');
    await assertFails(
      setDoc(item, { path: `photos/${ANNA}/p1`, status: 'LIVE', order: 0, at: serverTimestamp() }),
    );
    await assertSucceeds(
      setDoc(item, { path: `photos/${ANNA}/p1`, status: 'PENDING', order: 0, at: serverTimestamp() }),
    );
    await assertFails(updateDoc(item, { status: 'LIVE' }));
  });

  test('others see LIVE photos only', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'photos', ANNA, 'items', 'pending1'), {
        path: `photos/${ANNA}/pending1`, status: 'PENDING', order: 0, at: Timestamp.now(),
      });
      await setDoc(doc(ctx.firestore(), 'photos', ANNA, 'items', 'live1'), {
        path: `photos/${ANNA}/live1`, status: 'LIVE', order: 1, at: Timestamp.now(),
      });
    });
    await assertFails(getDoc(doc(db(BEN), 'photos', ANNA, 'items', 'pending1')));
    await assertSucceeds(getDoc(doc(db(BEN), 'photos', ANNA, 'items', 'live1')));
  });
});

describe('limits, reports, purge', () => {
  test('daily counter increments by exactly one, capped at 50', async () => {
    const day = doc(db(ANNA), 'limits', ANNA, 'days', '20260813');
    await assertSucceeds(setDoc(day, { count: 1 }));
    await assertSucceeds(updateDoc(day, { count: 2 }));
    await assertFails(updateDoc(day, { count: 4 }));
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'limits', ANNA, 'days', '20260813'), {
        count: 50,
      });
    });
    await assertFails(updateDoc(day, { count: 51 }));
  });

  test('reports: valid ones land, forged reporters and reads never', async () => {
    const report = (over = {}) => ({
      reporterId: ANNA,
      reportedId: BEN,
      reason: 'harassment',
      detail: '',
      context: [],
      status: 'OPEN',
      createdAt: serverTimestamp(),
      ...over,
    });
    const ref = doc(collection(db(ANNA), 'reports'));
    await assertSucceeds(setDoc(ref, report()));
    await assertFails(getDoc(ref));
    await assertFails(
      setDoc(doc(collection(db(ANNA), 'reports')), report({ reporterId: BEN })),
    );
    await assertFails(
      setDoc(doc(collection(db(ANNA), 'reports')), report({ reportedId: ANNA })),
    );
  });

  test('purge is gated on revocation', async () => {
    await assertFails(deleteDoc(doc(db(ANNA), 'profiles', ANNA)));
    await assertSucceeds(
      updateDoc(doc(db(ANNA), 'private', ANNA), { revokedAt: serverTimestamp() }),
    );
    await assertSucceeds(deleteDoc(doc(db(ANNA), 'profiles', ANNA)));
    await assertSucceeds(deleteDoc(doc(db(ANNA), 'private', ANNA)));
  });

  test('revoked consent ends eligibility immediately', async () => {
    await updateDoc(doc(db(ANNA), 'private', ANNA), { revokedAt: serverTimestamp() });
    await assertFails(
      setDoc(doc(db(ANNA), 'swipes', ANNA, 'out', BEN), {
        dir: 'L',
        at: serverTimestamp(),
      }),
    );
    await assertFails(getDoc(doc(db(ANNA), 'profiles', BEN)));
  });

  test('blocks are permanent — even the blocker cannot delete', async () => {
    await assertSucceeds(
      setDoc(doc(db(ANNA), 'blocks', ANNA, 'list', BEN), { at: serverTimestamp() }),
    );
    await assertFails(deleteDoc(doc(db(ANNA), 'blocks', ANNA, 'list', BEN)));
  });
});
