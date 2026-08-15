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
  deleteField,
  doc,
  endAt,
  getDoc,
  getDocs,
  orderBy,
  query,
  serverTimestamp,
  setDoc,
  startAt,
  updateDoc,
  where,
  Timestamp,
} from 'firebase/firestore';

let env: RulesTestEnvironment;

const yearsAgo = (y: number) =>
  Timestamp.fromDate(new Date(Date.now() - y * 365.25 * 24 * 3600 * 1000));

// Anna and Ben are consenting adults with LIVE (review-approved) cards;
// Cara is an adult still in review; Kid is 17; Sam never consented.
const ANNA = 'anna';
const BEN = 'ben';
const CARA = 'cara';
const KID = 'kid';
const SAM = 'sam';
const ADMIN = 'admin1';
const PAIR = [ANNA, BEN].sort().join('_');

const db = (uid?: string) =>
  uid ? env.authenticatedContext(uid).firestore() : env.unauthenticatedContext().firestore();

async function seedAdult(uid: string, age = 30, status = 'LIVE') {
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
      status,
      updatedAt: Timestamp.now(),
    });
  });
}

async function seedAdmin(uid = ADMIN) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'admins', uid), { at: Timestamp.now() });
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

describe('admin accounts are staff, not dating users', () => {
  // SAM starts with no docs at all (unlike ANNA/BEN, seeded every test),
  // so these writes genuinely exercise the CREATE branch of each rule.
  test('an admin can never create a private doc or a profile', async () => {
    await seedAdmin(SAM);
    await assertFails(
      setDoc(doc(db(SAM), 'private', SAM), {
        birthDate: yearsAgo(30),
        consentVersion: 'humble-consent-1',
        consentAt: serverTimestamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db(SAM), 'profiles', SAM), {
        name: 'sam', age: 30, gender: 'W', seeking: ['M'], bio: '',
        prompts: [], interests: [], intention: 'CASUAL', cell: 'tek3p',
        radiusKm: 25, hideDistance: false, active: true, status: 'PENDING',
        updatedAt: serverTimestamp(),
      }),
    );
    // With no private doc, amEligible() is false, so every dating action
    // is refused too — not just the two writes above.
    await assertFails(
      setDoc(doc(db(SAM), 'swipes', SAM, 'out', ANNA), {
        dir: 'L',
        at: serverTimestamp(),
      }),
    );
  });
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
      hideDistance: false, active: true, status: 'PENDING',
      updatedAt: serverTimestamp(),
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
    hideDistance: false, active: true, status: 'PENDING',
    updatedAt: serverTimestamp(),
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

describe('profile review — nobody is visible unreviewed', () => {
  const fresh = () => ({
    name: 'cara', age: 30, gender: 'W', seeking: ['M'], bio: '', prompts: [],
    interests: [], intention: 'CASUAL', cell: 'tek3p', radiusKm: 25,
    hideDistance: false, active: true, status: 'PENDING',
    updatedAt: serverTimestamp(),
  });

  test('profiles are born PENDING; owners cannot self-approve', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'private', CARA), {
        birthDate: yearsAgo(30),
        consentVersion: 'humble-consent-1',
        consentAt: Timestamp.now(),
      });
    });
    await assertFails(
      setDoc(doc(db(CARA), 'profiles', CARA), { ...fresh(), status: 'LIVE' }),
    );
    await assertSucceeds(setDoc(doc(db(CARA), 'profiles', CARA), fresh()));
    await assertFails(
      updateDoc(doc(db(CARA), 'profiles', CARA), { status: 'LIVE' }),
    );
  });

  test('others read LIVE cards only; admins read the queue', async () => {
    await seedAdult(CARA, 30, 'PENDING');
    await assertFails(getDoc(doc(db(BEN), 'profiles', CARA)));
    await assertSucceeds(getDoc(doc(db(BEN), 'profiles', ANNA)));
    await seedAdmin();
    await assertSucceeds(getDoc(doc(db(ADMIN), 'profiles', CARA)));
  });

  test('admins flip the verdict and nothing else; clients never mint admins', async () => {
    await seedAdult(CARA, 30, 'PENDING');
    await seedAdmin();
    await assertFails(
      updateDoc(doc(db(ANNA), 'profiles', CARA), { status: 'LIVE' }),
    );
    await assertFails(updateDoc(doc(db(ADMIN), 'profiles', CARA), {
      status: 'LIVE',
      name: 'someone else',
    }));
    await assertFails(
      updateDoc(doc(db(ADMIN), 'profiles', CARA), { status: 'WEIRD' }),
    );
    await assertSucceeds(
      updateDoc(doc(db(ADMIN), 'profiles', CARA), { status: 'LIVE' }),
    );
    await assertFails(
      setDoc(doc(db(ANNA), 'admins', ANNA), { at: serverTimestamp() }),
    );
  });

  test('you can check your own reviewer status, and only your own', async () => {
    await seedAdmin(ANNA);
    // The app watches this doc to show the Review desk, so the read must
    // work for the owner — including when the doc does not exist.
    await assertSucceeds(getDoc(doc(db(ANNA), 'admins', ANNA)));
    await assertSucceeds(getDoc(doc(db(BEN), 'admins', BEN)));
    await assertFails(getDoc(doc(db(BEN), 'admins', ANNA)));
  });

  test('content edits re-enter review; discovery toggles do not', async () => {
    // anna is LIVE: a content edit that tries to stay LIVE is refused...
    await assertFails(updateDoc(doc(db(ANNA), 'profiles', ANNA), {
      bio: 'now with a new bio',
      updatedAt: serverTimestamp(),
    }));
    // ...and lands only when it resubmits as PENDING.
    await assertSucceeds(updateDoc(doc(db(ANNA), 'profiles', ANNA), {
      bio: 'now with a new bio',
      status: 'PENDING',
      updatedAt: serverTimestamp(),
    }));
    await env.withSecurityRulesDisabled(async (ctx) => {
      await updateDoc(doc(ctx.firestore(), 'profiles', ANNA), {
        status: 'LIVE',
      });
    });
    // Discovery toggles keep the verdict.
    await assertSucceeds(updateDoc(doc(db(ANNA), 'profiles', ANNA), {
      active: false,
      updatedAt: serverTimestamp(),
    }));
  });

  test('unreviewed profiles neither swipe nor get swiped', async () => {
    await seedAdult(CARA, 30, 'PENDING');
    await assertFails(setDoc(doc(db(CARA), 'swipes', CARA, 'out', ANNA), {
      dir: 'L',
      at: serverTimestamp(),
    }));
    await assertFails(setDoc(doc(db(ANNA), 'swipes', ANNA, 'out', CARA), {
      dir: 'L',
      at: serverTimestamp(),
    }));
  });

  test('collection queries obey the review gate', async () => {
    await seedAdult(CARA, 30, 'PENDING');
    // The deck query (LIVE-filtered prefix scan) is provably safe for any
    // eligible user...
    await assertSucceeds(getDocs(query(
      collection(db(BEN), 'profiles'),
      where('active', '==', true),
      where('status', '==', 'LIVE'),
      orderBy('cell'),
      startAt('tek3'),
      endAt('tek3'),
    )));
    // ...the PENDING queue is not provable for a non-admin...
    await assertFails(getDocs(query(
      collection(db(BEN), 'profiles'),
      where('status', '==', 'PENDING'),
    )));
    // ...and is exactly the admin's job.
    await seedAdmin();
    await assertSucceeds(getDocs(query(
      collection(db(ADMIN), 'profiles'),
      where('status', '==', 'PENDING'),
      orderBy('updatedAt'),
    )));
  });

  test('admins flip photo verdicts; owners still cannot', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'photos', ANNA, 'items', 'p9'), {
        path: `photos/${ANNA}/p9`,
        status: 'PENDING',
        order: 0,
        at: Timestamp.now(),
      });
    });
    await seedAdmin();
    await assertSucceeds(getDoc(doc(db(ADMIN), 'photos', ANNA, 'items', 'p9')));
    await assertFails(
      updateDoc(doc(db(ANNA), 'photos', ANNA, 'items', 'p9'), { status: 'LIVE' }),
    );
    await assertSucceeds(
      updateDoc(doc(db(ADMIN), 'photos', ANNA, 'items', 'p9'), { status: 'LIVE' }),
    );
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

  test('closed chats: own messages stay yours, theirs stay sealed', async () => {
    await seedOpenMatch();
    let mineId = '';
    let theirsId = '';
    await env.withSecurityRulesDisabled(async (ctx) => {
      const mineRef = doc(collection(ctx.firestore(), 'matches', PAIR, 'messages'));
      mineId = mineRef.id;
      await setDoc(mineRef, { senderId: ANNA, text: 'hi', at: Timestamp.now() });
      const theirsRef = doc(collection(ctx.firestore(), 'matches', PAIR, 'messages'));
      theirsId = theirsRef.id;
      await setDoc(theirsRef, { senderId: BEN, text: 'hello', at: Timestamp.now() });
      await updateDoc(doc(ctx.firestore(), 'matches', PAIR), {
        status: 'CLOSED',
        closedBy: BEN,
      });
    });
    const mine = doc(db(ANNA), 'matches', PAIR, 'messages', mineId);
    const theirs = doc(db(ANNA), 'matches', PAIR, 'messages', theirsId);
    // Your own sent messages remain readable after close — the DPDP
    // export depends on the senderId == me() query being provable...
    await assertSucceeds(getDoc(mine));
    await assertSucceeds(getDocs(query(
      collection(db(ANNA), 'matches', PAIR, 'messages'),
      where('senderId', '==', ANNA),
    )));
    // ...but the other person's messages seal when the match closes, and
    // nothing is deletable before revocation.
    await assertFails(getDoc(theirs));
    await assertFails(deleteDoc(mine));
    await updateDoc(doc(db(ANNA), 'private', ANNA), {
      revokedAt: serverTimestamp(),
    });
    // The purge path: enumerate own messages, then delete them.
    await assertSucceeds(getDoc(mine));
    await assertSucceeds(deleteDoc(mine));
  });
});

describe('erasure — redacting yourself from a shared match', () => {
  const seedIdentified = () =>
    seedOpenMatch({
      names: { [ANNA]: 'anna', [BEN]: 'ben' },
      photos: { [ANNA]: `photos/${ANNA}/p1`, [BEN]: `photos/${BEN}/p1` },
    });
  const revokeAnna = () =>
    updateDoc(doc(db(ANNA), 'private', ANNA), { revokedAt: serverTimestamp() });

  test('frozen until consent is revoked, then strips my own keys', async () => {
    await seedIdentified();
    const match = doc(db(ANNA), 'matches', PAIR);
    await assertFails(updateDoc(match, { [`names.${ANNA}`]: deleteField() }));
    await revokeAnna();
    await assertSucceeds(
      updateDoc(match, {
        [`names.${ANNA}`]: deleteField(),
        [`photos.${ANNA}`]: deleteField(),
      }),
    );
    // The match itself survives — it is Ben's record of his own chat.
    let after: Record<string, unknown> | undefined;
    await env.withSecurityRulesDisabled(async (ctx) => {
      after = (await getDoc(doc(ctx.firestore(), 'matches', PAIR))).data();
    });
    expect(after?.users).toEqual([ANNA, BEN].sort());
    expect(after?.names).toEqual({ [BEN]: 'ben' });
    expect(after?.photos).toEqual({ [BEN]: `photos/${BEN}/p1` });
  });

  test("the counterpart's identity stays untouchable", async () => {
    await seedIdentified();
    await revokeAnna();
    const match = doc(db(ANNA), 'matches', PAIR);
    // Cannot erase Ben, cannot rewrite Ben, cannot ride other fields in.
    await assertFails(updateDoc(match, { [`names.${BEN}`]: deleteField() }));
    await assertFails(updateDoc(match, { [`names.${BEN}`]: 'not ben' }));
    await assertFails(
      updateDoc(match, {
        [`names.${ANNA}`]: deleteField(),
        status: 'CLOSED',
      }),
    );
    await assertFails(
      updateDoc(match, {
        [`names.${ANNA}`]: deleteField(),
        [`photos.${BEN}`]: `photos/${ANNA}/p1`,
      }),
    );
  });

  test('an outsider cannot redact anyone', async () => {
    await seedIdentified();
    await seedAdult(SAM);
    await updateDoc(doc(db(SAM), 'private', SAM), {
      revokedAt: serverTimestamp(),
    });
    await assertFails(
      updateDoc(doc(db(SAM), 'matches', PAIR), {
        [`names.${ANNA}`]: deleteField(),
      }),
    );
  });
});

describe('identity verification', () => {
  const check = (over = {}) => ({
    pose: 'Hold up three fingers next to your face',
    path: `verify/${ANNA}/shot1`,
    status: 'PENDING',
    at: serverTimestamp(),
    ...over,
  });

  test('a badge cannot be self-issued', async () => {
    // The whole point: `verified` is a claim other people rely on.
    await assertFails(
      updateDoc(doc(db(ANNA), 'profiles', ANNA), { verified: true }),
    );
    // Nor smuggled in alongside a legitimate content edit.
    await assertFails(
      updateDoc(doc(db(ANNA), 'profiles', ANNA), {
        bio: 'hello',
        verified: true,
        status: 'PENDING',
        updatedAt: serverTimestamp(),
      }),
    );
    await seedAdmin();
    await assertSucceeds(
      updateDoc(doc(db(ADMIN), 'profiles', ANNA), { verified: true }),
    );
    // And an admin cannot ride other fields in on the identity branch.
    await assertFails(
      updateDoc(doc(db(ADMIN), 'profiles', ANNA), {
        verified: false,
        name: 'someone else',
      }),
    );
  });

  test('the pose can never come from the client', async () => {
    // Asking is all a client may do — a request carrying a pose (or a
    // pre-cooked POSED/PENDING state) is refused outright.
    await assertFails(
      setDoc(doc(db(ANNA), 'verifications', ANNA), {
        ...check(),
        status: 'REQUESTED',
      }),
    );
    await assertFails(setDoc(doc(db(ANNA), 'verifications', ANNA), check()));
    await assertSucceeds(
      setDoc(doc(db(ANNA), 'verifications', ANNA), {
        status: 'REQUESTED',
        at: serverTimestamp(),
      }),
    );
    // Nor can the owner promote their own request or invent a pose.
    await assertFails(
      updateDoc(doc(db(ANNA), 'verifications', ANNA), {
        status: 'POSED',
        pose: 'Rest your chin on your hand',
      }),
    );
    // The Function assigns the pose (admin SDK, simulated here)...
    await env.withSecurityRulesDisabled(async (ctx) => {
      await updateDoc(doc(ctx.firestore(), 'verifications', ANNA), {
        status: 'POSED',
        pose: 'Hold up three fingers next to your face',
      });
    });
    // ...and attaching the selfie may touch ONLY path/status/at.
    await assertFails(
      updateDoc(doc(db(ANNA), 'verifications', ANNA), {
        status: 'PENDING',
        path: `verify/${ANNA}/shot1`,
        pose: 'Give a thumbs down (sorry)',
        at: serverTimestamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(db(ANNA), 'verifications', ANNA), {
        status: 'PENDING',
        path: `verify/${ANNA}/shot1`,
        at: serverTimestamp(),
      }),
    );
  });

  test('submissions are reviewer-read, never public; paths stay home', async () => {
    await setDoc(doc(db(ANNA), 'verifications', ANNA), {
      status: 'REQUESTED',
      at: serverTimestamp(),
    });
    await assertFails(getDoc(doc(db(BEN), 'verifications', ANNA)));
    await assertSucceeds(getDoc(doc(db(ANNA), 'verifications', ANNA)));
    await seedAdmin();
    await assertSucceeds(getDoc(doc(db(ADMIN), 'verifications', ANNA)));
    // Nobody requests on someone else's behalf.
    await assertFails(
      setDoc(doc(db(BEN), 'verifications', ANNA), {
        status: 'REQUESTED',
        at: serverTimestamp(),
      }),
    );
    // A selfie path outside the submitter's namespace is refused.
    await env.withSecurityRulesDisabled(async (ctx) => {
      await updateDoc(doc(ctx.firestore(), 'verifications', ANNA), {
        status: 'POSED',
        pose: 'Rest your chin on your hand',
      });
    });
    await assertFails(
      updateDoc(doc(db(ANNA), 'verifications', ANNA), {
        status: 'PENDING',
        path: `verify/${BEN}/shot1`,
        at: serverTimestamp(),
      }),
    );
  });

  test('verdicts: reviewer-only, live submissions only, resets allowed', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'verifications', ANNA), {
        status: 'PENDING',
        pose: 'Rest your chin on your hand',
        path: `verify/${ANNA}/shot1`,
        at: Timestamp.now(),
      });
    });
    await assertFails(
      updateDoc(doc(db(ANNA), 'verifications', ANNA), { status: 'APPROVED' }),
    );
    await seedAdmin();
    await assertFails(
      updateDoc(doc(db(ADMIN), 'verifications', ANNA), {
        status: 'APPROVED',
        decidedBy: ANNA,
      }),
    );
    await assertSucceeds(
      updateDoc(doc(db(ADMIN), 'verifications', ANNA), {
        status: 'DECLINED',
        path: '',
        decidedBy: ADMIN,
        decidedAt: serverTimestamp(),
      }),
    );
    // A stale second verdict cannot land — the submission is no longer
    // PENDING...
    await assertFails(
      updateDoc(doc(db(ADMIN), 'verifications', ANNA), {
        status: 'APPROVED',
        decidedBy: ADMIN,
        decidedAt: serverTimestamp(),
      }),
    );
    // ...and the owner may ask again, which sheds pose, path and verdict.
    await assertSucceeds(
      setDoc(doc(db(ANNA), 'verifications', ANNA), {
        status: 'REQUESTED',
        at: serverTimestamp(),
      }),
    );
  });
});

describe('push tokens — owner-only in both directions', () => {
  const token = 'fcm-token-abc123';

  test('you register your own devices, and only your own', async () => {
    await assertSucceeds(
      setDoc(doc(db(ANNA), 'push', ANNA, 'tokens', token), {
        at: serverTimestamp(),
      }),
    );
    // Planting a token on someone else's account would redirect their
    // match and message alerts to your device.
    await assertFails(
      setDoc(doc(db(BEN), 'push', ANNA, 'tokens', 'ben-device'), {
        at: serverTimestamp(),
      }),
    );
    // Tokens identify devices, so they are not readable by anyone else.
    await assertFails(getDoc(doc(db(BEN), 'push', ANNA, 'tokens', token)));
    await assertSucceeds(getDoc(doc(db(ANNA), 'push', ANNA, 'tokens', token)));
  });

  test('nothing but the timestamp may be stored, and owners can unregister', async () => {
    await assertFails(
      setDoc(doc(db(ANNA), 'push', ANNA, 'tokens', token), {
        at: serverTimestamp(),
        uid: BEN,
      }),
    );
    await assertSucceeds(
      setDoc(doc(db(ANNA), 'push', ANNA, 'tokens', token), {
        at: serverTimestamp(),
      }),
    );
    await assertFails(deleteDoc(doc(db(BEN), 'push', ANNA, 'tokens', token)));
    await assertSucceeds(deleteDoc(doc(db(ANNA), 'push', ANNA, 'tokens', token)));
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

  test('reviewers work the report queue; nobody else can see it', async () => {
    const ref = doc(collection(db(ANNA), 'reports'));
    await assertSucceeds(
      setDoc(ref, {
        reporterId: ANNA,
        reportedId: BEN,
        reason: 'harassment',
        detail: '',
        context: [],
        status: 'OPEN',
        createdAt: serverTimestamp(),
      }),
    );
    // The reporter cannot read it back, and neither can the reported.
    await assertFails(getDoc(ref));
    await assertFails(getDoc(doc(db(BEN), 'reports', ref.id)));

    await seedAdmin();
    const adminRef = doc(db(ADMIN), 'reports', ref.id);
    await assertSucceeds(getDoc(adminRef));
    // The clock may move; the complaint itself may not be rewritten.
    await assertFails(updateDoc(adminRef, { reason: 'nothing to see' }));
    await assertFails(updateDoc(adminRef, { status: 'OPEN' }));
    await assertFails(
      updateDoc(adminRef, {
        status: 'ACKED',
        handledBy: ANNA,
        handledAt: serverTimestamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(adminRef, {
        status: 'ACKED',
        handledBy: ADMIN,
        handledAt: serverTimestamp(),
      }),
    );
    // A report is the record that a complaint was made — never deletable.
    await assertFails(deleteDoc(adminRef));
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
