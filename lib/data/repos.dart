import 'dart:io';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/geo.dart';
import '../core/push.dart';

/// Bump when the consent copy changes; the version a user accepted is
/// logged with a server timestamp (DPDP). .2 added the human-review
/// disclosure.
const consentVersion = 'humble-consent-2026-08-13.2';

final _db = FirebaseFirestore.instance;
final _auth = FirebaseAuth.instance;

String get myUid => _auth.currentUser!.uid;

// ---------------------------------------------------------------------------
// models

class DatingProfile {
  const DatingProfile({
    required this.uid,
    required this.name,
    required this.age,
    required this.gender,
    required this.seeking,
    required this.bio,
    required this.prompts,
    required this.interests,
    required this.intention,
    required this.cell,
    required this.radiusKm,
    required this.hideDistance,
    required this.active,
    required this.status,
    this.verified = false,
    this.heightCm,
    this.work,
    this.education,
    this.primaryPhoto,
  });

  final String uid;
  final String name;
  final int age;
  final String gender; // W | M | NB
  final List<String> seeking;
  final String bio;
  final List<Map<String, String>> prompts;
  final List<String> interests;
  final String intention;
  final String cell;
  final int radiusKm;
  final bool hideDistance;
  final bool active;

  /// PENDING | LIVE | REJECTED — the human review verdict. Only LIVE
  /// profiles appear in decks or can swipe; only admins flip this.
  final String status;

  final int? heightCm;
  final String? work;
  final String? education;
  final String? primaryPhoto;

  /// Set only by a reviewer who compared a posed selfie against the
  /// gallery; rules refuse it from the owner.
  final bool verified;

  bool get live => status == 'LIVE';

  /// Narrow on purpose: only the discovery toggles the settings screen
  /// flips without re-entering review.
  DatingProfile copyWith({
    bool? hideDistance,
    bool? active,
    String? primaryPhoto,
  }) => DatingProfile(
    uid: uid,
    name: name,
    age: age,
    gender: gender,
    seeking: seeking,
    bio: bio,
    prompts: prompts,
    interests: interests,
    intention: intention,
    cell: cell,
    radiusKm: radiusKm,
    hideDistance: hideDistance ?? this.hideDistance,
    active: active ?? this.active,
    status: status,
    verified: verified,
    heightCm: heightCm,
    work: work,
    education: education,
    primaryPhoto: primaryPhoto ?? this.primaryPhoto,
  );

  static DatingProfile fromDoc(String uid, Map<String, dynamic> d) =>
      DatingProfile(
        uid: uid,
        name: d['name'] as String,
        age: d['age'] as int,
        gender: d['gender'] as String,
        seeking: [...(d['seeking'] as List).cast<String>()],
        bio: d['bio'] as String? ?? '',
        prompts: [
          for (final p in d['prompts'] as List? ?? [])
            {'q': (p as Map)['q'] as String, 'a': p['a'] as String},
        ],
        interests: [...(d['interests'] as List? ?? []).cast<String>()],
        intention: d['intention'] as String,
        cell: d['cell'] as String,
        radiusKm: d['radiusKm'] as int,
        hideDistance: d['hideDistance'] as bool,
        active: d['active'] as bool,
        status: d['status'] as String? ?? 'PENDING',
        verified: d['verified'] as bool? ?? false,
        heightCm: d['heightCm'] as int?,
        work: d['work'] as String?,
        education: d['education'] as String?,
        primaryPhoto: d['primaryPhoto'] as String?,
      );

  Map<String, dynamic> toDoc() => {
    'name': name,
    'age': age,
    'gender': gender,
    'seeking': seeking,
    'bio': bio,
    'prompts': prompts,
    'interests': interests,
    'intention': intention,
    'cell': cell,
    'radiusKm': radiusKm,
    'hideDistance': hideDistance,
    'active': active,
    'status': status,
    if (verified) 'verified': true,
    if (heightCm != null) 'heightCm': heightCm,
    if (work != null && work!.isNotEmpty) 'work': work,
    if (education != null && education!.isNotEmpty) 'education': education,
    if (primaryPhoto != null) 'primaryPhoto': primaryPhoto,
    'updatedAt': FieldValue.serverTimestamp(),
  };

  static const intentions = {
    'RELATIONSHIP': 'A relationship',
    'CASUAL': 'Something casual',
    'FRIENDS': 'New friends',
    'FIGURING_OUT': 'Figuring it out',
  };
}

class DeckCard {
  const DeckCard({required this.profile, required this.bucket});
  final DatingProfile profile;

  /// Frozen at deck build from coarse cells — never recomputed live.
  final String bucket;
}

class HumbleMatch {
  const HumbleMatch({
    required this.id,
    required this.users,
    required this.status,
    required this.createdAt,
    required this.names,
    required this.photos,
    this.firstMoveAt,
    this.closedBy,
  });

  final String id;
  final List<String> users;
  final String status;
  final DateTime createdAt;
  final Map<String, String> names;
  final Map<String, String> photos;
  final DateTime? firstMoveAt;
  final String? closedBy;

  String get otherUid => users.firstWhere((u) => u != myUid);
  String get otherName => names[otherUid] ?? 'Someone';
  String? get otherPhoto => photos[otherUid];
  bool get open => status == 'OPEN';
  DateTime get expiresAt => createdAt.add(const Duration(hours: 24));
  bool get expired => firstMoveAt == null && DateTime.now().isAfter(expiresAt);

  static HumbleMatch fromDoc(String id, Map<String, dynamic> d) => HumbleMatch(
    id: id,
    users: [...(d['users'] as List).cast<String>()],
    status: d['status'] as String,
    createdAt: (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    names: {...?(d['names'] as Map?)?.cast<String, String>()},
    photos: {...?(d['photos'] as Map?)?.cast<String, String>()},
    firstMoveAt: (d['firstMoveAt'] as Timestamp?)?.toDate(),
    closedBy: d['closedBy'] as String?,
  );
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    required this.at,
  });
  final String id;
  final String senderId;
  final String text;
  final DateTime at;
}

class PhotoItem {
  const PhotoItem({
    required this.id,
    required this.path,
    required this.status,
    required this.order,
  });
  final String id;
  final String path;
  final String status; // PENDING | LIVE | REJECTED
  final int order;
}

// ---------------------------------------------------------------------------
// auth + eligibility state

final authStateProvider = StreamProvider<User?>(
  (ref) => _auth.authStateChanges(),
);

/// null while loading. (consented, hasProfile) drives routing.
final gateProvider = FutureProvider<({bool consented, bool hasProfile})>((
  ref,
) async {
  ref.watch(authStateProvider);
  if (_auth.currentUser == null) {
    return (consented: false, hasProfile: false);
  }
  final results = await Future.wait([
    _db.doc('private/$myUid').get(),
    _db.doc('profiles/$myUid').get(),
  ]);
  final private = results[0].data();
  final consented = private != null && !private.containsKey('revokedAt');
  // Self-heal profiles written before the review model existed: a
  // status-less doc matches neither the deck query nor the review queue,
  // so resubmit it as PENDING the first time we see it.
  final profile = results[1].data();
  if (profile != null && !profile.containsKey('status')) {
    await _db
        .doc('profiles/$myUid')
        .update({
          'status': 'PENDING',
          'updatedAt': FieldValue.serverTimestamp(),
        })
        .catchError((_) {});
  }
  return (consented: consented, hasProfile: results[1].exists);
});

// ---------------------------------------------------------------------------
// consent + private doc

abstract final class ConsentRepo {
  /// One write records DOB + the exact consent version accepted, stamped
  /// with server time. Rules refuse under-18 birthdates outright.
  static Future<void> grant(DateTime birthDate) =>
      _db.doc('private/$myUid').set({
        'birthDate': Timestamp.fromDate(birthDate),
        'consentVersion': consentVersion,
        'consentAt': FieldValue.serverTimestamp(),
      });

  /// Revocation must remove the card from every deck IMMEDIATELY, not
  /// merely when the purge finishes. Snooze first — after revokedAt lands,
  /// eligibility is gone and the profile can only be deleted, not edited —
  /// so even an interrupted purge leaves nothing discoverable.
  static Future<void> revoke() async {
    await _db
        .doc('profiles/$myUid')
        .update({'active': false, 'updatedAt': FieldValue.serverTimestamp()})
        .catchError((_) {});
    await _db.doc('private/$myUid').update({
      'revokedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Read-only view of the immutable DOB, for computing the display age.
  static Future<DateTime?> birthDate() async {
    final snap = await _db.doc('private/$myUid').get();
    return (snap.data()?['birthDate'] as Timestamp?)?.toDate();
  }

  /// DPDP purge: everything of mine — own messages first, while the
  /// post-revocation read window is open — then the private doc, then the
  /// account itself. Blocks stay (safety), matches close rather than
  /// vanish for the counterpart.
  static Future<void> purgeAndDelete() async {
    final uid = myUid;
    // Push tokens first: they are device identifiers, and nothing should
    // be able to reach this person once erasure has begun.
    await PushRepo.deleteAll(uid).catchError((_) {});
    // The verification record — and, if a submission is still awaiting a
    // verdict, the selfie itself. The policy calls that image the most
    // sensitive thing we hold; it must not be the one thing purge misses.
    final verifySnap = await _db.doc('verifications/$uid').get();
    final selfiePath = verifySnap.data()?['path'] as String?;
    if (selfiePath != null && selfiePath.isNotEmpty) {
      await FirebaseStorage.instance
          .ref(selfiePath)
          .delete()
          .catchError((_) {});
    }
    if (verifySnap.exists) {
      await _db.doc('verifications/$uid').delete().catchError((_) {});
    }
    final matches = await _db
        .collection('matches')
        .where('users', arrayContains: uid)
        .get();
    // Own messages, from every match — open or closed. Must precede the
    // private-doc delete: revokedAt is what authorizes these reads/deletes.
    for (final m in matches.docs) {
      final mine = await _db
          .collection('matches/${m.id}/messages')
          .where('senderId', isEqualTo: uid)
          .get();
      await Future.wait([for (final d in mine.docs) d.reference.delete()]);
    }
    await Future.wait([
      for (final m in matches.docs)
        if (m.data()['status'] == 'OPEN')
          m.reference.update({'status': 'CLOSED', 'closedBy': uid}),
    ]);
    // Then strip my identity out of the shared records. The match doc has
    // to survive — it is the other person's record of their own
    // conversation — but my name and photo reference leave with me, so
    // afterwards I show up only as "Someone".
    await Future.wait([
      for (final m in matches.docs)
        m.reference
            .update({
              'names.$uid': FieldValue.delete(),
              'photos.$uid': FieldValue.delete(),
            })
            .catchError((_) {}),
    ]);
    for (final s in (await _db.collection('swipes/$uid/out').get()).docs) {
      await s.reference.delete();
    }
    for (final p in (await _db.collection('photos/$uid/items').get()).docs) {
      await FirebaseStorage.instance
          .ref((p.data()['path'] as String))
          .delete()
          .catchError((_) {});
      await p.reference.delete();
    }
    for (final l in (await _db.collection('limits/$uid/days').get()).docs) {
      await l.reference.delete();
    }
    await _db.doc('profiles/$uid').delete().catchError((_) {});
    await _db.doc('private/$uid').delete();
    // Server-side account deletion: the client-side delete() demands a
    // recent sign-in, which this flow cannot guarantee — and by the time
    // it failed, the data above was already gone and the person was
    // stranded half-deleted. The callable verifies the ID token instead.
    await FirebaseFunctions.instanceFor(
      region: 'asia-south1',
    ).httpsCallable('deleteAccount').call<void>();
    await _auth.signOut();
  }
}

// ---------------------------------------------------------------------------
// profile

final myProfileProvider = StreamProvider<DatingProfile?>((ref) {
  ref.watch(authStateProvider);
  if (_auth.currentUser == null) return const Stream.empty();
  return _db
      .doc('profiles/$myUid')
      .snapshots()
      .map((s) => s.exists ? DatingProfile.fromDoc(s.id, s.data()!) : null);
});

abstract final class ProfileRepo {
  static Future<void> save(DatingProfile p) =>
      _db.doc('profiles/${p.uid}').set(p.toDoc());
}

// ---------------------------------------------------------------------------
// photos

final myPhotosProvider = StreamProvider<List<PhotoItem>>((ref) {
  ref.watch(authStateProvider);
  if (_auth.currentUser == null) return const Stream.empty();
  return _db
      .collection('photos/$myUid/items')
      .snapshots()
      .map(
        (s) => [
          for (final d in s.docs)
            PhotoItem(
              id: d.id,
              path: d.data()['path'] as String,
              status: d.data()['status'] as String,
              order: d.data()['order'] as int? ?? 0,
            ),
        ]..sort((a, b) => a.order.compareTo(b.order)),
      );
});

abstract final class PhotoRepo {
  /// Upload then register PENDING — invisible to everyone else until a
  /// reviewer (or, on Blaze, the Vision function) stamps it LIVE.
  static Future<void> upload(File file, int order) async {
    final id = _db.collection('x').doc().id;
    final path = 'photos/$myUid/$id';
    // Doc first, bytes second: the moderation trigger fires on the bytes
    // and must find the doc to write its verdict into — the old order
    // could mint a pathless verdict doc the client then couldn't create.
    await _db.doc('photos/$myUid/items/$id').set({
      'path': path,
      'status': 'PENDING',
      'order': order,
      'at': FieldValue.serverTimestamp(),
    });
    try {
      await FirebaseStorage.instance.ref(path).putFile(file);
    } catch (_) {
      await _db.doc('photos/$myUid/items/$id').delete().catchError((_) {});
      rethrow;
    }
  }

  static Future<void> remove(PhotoItem item) async {
    await FirebaseStorage.instance.ref(item.path).delete().catchError((_) {});
    await _db.doc('photos/$myUid/items/${item.id}').delete();
  }

  static Future<List<PhotoItem>> liveOf(String uid) async {
    final snap = await _db
        .collection('photos/$uid/items')
        .where('status', isEqualTo: 'LIVE')
        .get();
    return [
      for (final d in snap.docs)
        PhotoItem(
          id: d.id,
          path: d.data()['path'] as String,
          status: 'LIVE',
          order: d.data()['order'] as int? ?? 0,
        ),
    ]..sort((a, b) => a.order.compareTo(b.order));
  }

  static Future<String> url(String path) =>
      FirebaseStorage.instance.ref(path).getDownloadURL();
}

// ---------------------------------------------------------------------------
// deck

/// Local-only discovery filters (never synced; the deck is client-built).
final deckFiltersProvider = StateProvider<({int ageMin, int ageMax})>(
  (_) => (ageMin: 18, ageMax: 99),
);

/// Uids whose swipe the rules refused this session — usually someone who
/// blocked me, which the deck cannot see coming (you can't read who blocked
/// you). Hidden locally so the same unswipeable card doesn't resurface on
/// every rebuild. Resets on auth change.
final deckHiddenProvider = StateProvider<Set<String>>((ref) {
  ref.watch(authStateProvider);
  return {};
});

final deckProvider = FutureProvider.autoDispose<List<DeckCard>>((ref) async {
  final mine = ref.watch(myProfileProvider).valueOrNull;
  // No deck until the owner's own card is review-approved: rules would
  // refuse every swipe anyway, and the deck screen explains the wait.
  if (mine == null || !mine.active || !mine.live) return [];
  final filters = ref.watch(deckFiltersProvider);
  final hidden = ref.watch(deckHiddenProvider);

  // Search space: enough precision-4 cells (0.17578° tall ≈ 19.6 km,
  // 0.35156° wide ≈ 39 km · cos lat) around mine that my radius (+ slack)
  // is covered in every direction from anywhere inside my cell. Stepping
  // by exact cell sizes in degrees means no row or column is ever skipped
  // at any latitude; the column clamp only caps fan-out near the poles.
  // Distance filtering below uses coarse cell centers only.
  final center = geohashCenter(mine.cell);
  const cellLatDeg = 180 / 1024;
  const cellLngDeg = 360 / 1024;
  final reachKm = mine.radiusKm + 3.5; // slack: half a cell diagonal
  final rows = (reachKm / (cellLatDeg * 111.32)).ceil();
  final cols = math.min(
    5,
    (reachKm / (cellLngDeg * 111.32 * math.cos(center.lat * math.pi / 180)))
        .ceil(),
  );
  final prefixes = <String>{};
  for (var dy = -rows; dy <= rows; dy++) {
    for (var dx = -cols; dx <= cols; dx++) {
      prefixes.add(
        geohashEncode(
          (center.lat + dy * cellLatDeg).clamp(-90.0, 90.0),
          (center.lng + dx * cellLngDeg + 540.0) % 360.0 - 180.0,
          precision: 4,
        ),
      );
    }
  }

  final swiped = {
    for (final d in (await _db.collection('swipes/$myUid/out').get()).docs)
      d.id,
  };
  final blocked = {
    for (final d in (await _db.collection('blocks/$myUid/list').get()).docs)
      d.id,
  };

  final cards = <DeckCard>[];
  for (final prefix in prefixes) {
    final snap = await _db
        .collection('profiles')
        .where('active', isEqualTo: true)
        .where('status', isEqualTo: 'LIVE')
        .orderBy('cell')
        .startAt([prefix])
        .endAt(['$prefix\uf8ff'])
        .get();
    for (final d in snap.docs) {
      if (d.id == myUid ||
          swiped.contains(d.id) ||
          blocked.contains(d.id) ||
          hidden.contains(d.id)) {
        continue;
      }
      final DatingProfile p;
      try {
        p = DatingProfile.fromDoc(d.id, d.data());
      } catch (_) {
        // Rules validate profile shape, but one malformed document —
        // legacy or otherwise — must never take the whole deck down.
        continue;
      }
      final mutualSeek =
          mine.seeking.contains(p.gender) && p.seeking.contains(mine.gender);
      if (!mutualSeek) continue;
      if (p.age < filters.ageMin || p.age > filters.ageMax) continue;
      final km = cellDistanceKm(mine.cell, p.cell);
      final radius = math.min(mine.radiusKm, p.radiusKm).toDouble();
      if (km > radius + 3.5) continue;
      cards.add(
        DeckCard(profile: p, bucket: distanceBucket(mine.cell, p.cell)),
      );
    }
  }
  cards.shuffle(math.Random());
  return cards;
});

// ---------------------------------------------------------------------------
// swipes + the mutual-left attempt

const swipeDailyLimit = 50;

/// Today's honest-client counter (UTC day). The hard cap is enforced
/// server-side on a rolling window; this exists so the deck can warn
/// before the wall instead of at it.
final swipesTodayProvider = FutureProvider.autoDispose<int>((ref) async {
  final day = DateTime.now().toUtc().toIso8601String().substring(0, 10);
  final snap = await _db.doc('limits/$myUid/days/$day').get();
  return (snap.data()?['count'] as int?) ?? 0;
});

sealed class SwipeOutcome {
  const SwipeOutcome();
}

class SwipeDone extends SwipeOutcome {
  const SwipeDone();
}

class SwipeLimited extends SwipeOutcome {
  const SwipeLimited();
}

/// The rules refused the swipe outright — they blocked me, purged their
/// account since the deck was built, or my own eligibility lapsed. The
/// card should be dropped for the session; nothing was written.
class SwipeDenied extends SwipeOutcome {
  const SwipeDenied();
}

class SwipeMatched extends SwipeOutcome {
  const SwipeMatched(this.match);
  final HumbleMatch match;
}

abstract final class SwipeRepo {
  /// Swipe, then — LEFT only — attempt the match create. The attempt is
  /// the protocol: rules allow it only when the other LEFT already exists,
  /// so success IS the mutual-rejection event. Denial tells us nothing we
  /// didn't already legitimately know.
  static Future<SwipeOutcome> swipe(
    DatingProfile mine,
    DeckCard card, {
    required bool left,
  }) async {
    final day = DateTime.now().toUtc().toIso8601String().substring(0, 10);
    final counter = _db.doc('limits/$myUid/days/$day');
    try {
      await _db.runTransaction((tx) async {
        final snap = await tx.get(counter);
        final count = (snap.data()?['count'] as int?) ?? 0;
        if (count >= swipeDailyLimit) {
          throw const _LimitReached();
        }
        if (snap.exists) {
          tx.update(counter, {'count': count + 1});
        } else {
          tx.set(counter, {'count': 1});
        }
        tx.set(_db.doc('swipes/$myUid/out/${card.profile.uid}'), {
          'dir': left ? 'L' : 'R',
          'at': FieldValue.serverTimestamp(),
        });
      });
    } on _LimitReached {
      return const SwipeLimited();
    } on FirebaseException catch (e) {
      // A rules denial is an expected state (they blocked me, or the target
      // vanished) and must never brick the deck; anything else — network,
      // unavailable — propagates for the UI to surface.
      if (e.code == 'permission-denied') return const SwipeDenied();
      rethrow;
    }
    if (!left) return const SwipeDone();

    final ids = [myUid, card.profile.uid]..sort();
    final pair = ids.join('_');
    final doc = _db.doc('matches/$pair');
    final payload = {
      'users': ids,
      'status': 'OPEN',
      'createdAt': FieldValue.serverTimestamp(),
      'names': {myUid: mine.name, card.profile.uid: card.profile.name},
      'photos': {
        if (mine.primaryPhoto != null) myUid: mine.primaryPhoto!,
        if (card.profile.primaryPhoto != null)
          card.profile.uid: card.profile.primaryPhoto!,
      },
    };
    try {
      await doc.set(payload);
    } on FirebaseException {
      // Not mutual (yet), or we lost the create race. If the doc is
      // readable, we're in it — the race loser still gets the celebration.
      try {
        final existing = await doc.get();
        if (!existing.exists) return const SwipeDone();
        return SwipeMatched(HumbleMatch.fromDoc(pair, existing.data()!));
      } on FirebaseException {
        return const SwipeDone();
      }
    }
    final created = await doc.get();
    return SwipeMatched(HumbleMatch.fromDoc(pair, created.data()!));
  }
}

class _LimitReached implements Exception {
  const _LimitReached();
}

// ---------------------------------------------------------------------------
// matches + chat

final matchesProvider = StreamProvider<List<HumbleMatch>>((ref) {
  ref.watch(authStateProvider);
  if (_auth.currentUser == null) return const Stream.empty();
  return _db
      .collection('matches')
      .where('users', arrayContains: myUid)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) {
        final out = <HumbleMatch>[];
        for (final d in s.docs) {
          try {
            out.add(HumbleMatch.fromDoc(d.id, d.data()));
          } catch (_) {
            // One malformed match doc must never blank the whole list.
          }
        }
        return out;
      });
});

final messagesProvider = StreamProvider.autoDispose
    .family<List<ChatMessage>, String>(
      (ref, matchId) => _db
          .collection('matches/$matchId/messages')
          .orderBy('at', descending: true)
          .limit(200)
          .snapshots()
          .map(
            (s) => [
              for (final d in s.docs)
                ChatMessage(
                  id: d.id,
                  senderId: d.data()['senderId'] as String,
                  text: d.data()['text'] as String,
                  at:
                      (d.data()['at'] as Timestamp?)?.toDate() ??
                      DateTime.now(),
                ),
            ],
          ),
    );

abstract final class MatchRepo {
  static Future<void> send(HumbleMatch match, String text) async {
    if (match.firstMoveAt == null) {
      // Stamp the first move so the 24h clock stops; rules accept it once.
      await _db
          .doc('matches/${match.id}')
          .update({'firstMoveAt': FieldValue.serverTimestamp()})
          .catchError((_) {});
    }
    await _db.collection('matches/${match.id}/messages').add({
      'senderId': myUid,
      'text': text.trim(),
      'at': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> close(HumbleMatch match) => _db
      .doc('matches/${match.id}')
      .update({'status': 'CLOSED', 'closedBy': myUid});
}

// ---------------------------------------------------------------------------
// blocks + reports

abstract final class SafetyRepo {
  /// Block = permanent both-ways removal. Any open match closes with it.
  static Future<void> block(String uid) async {
    await _db.doc('blocks/$myUid/list/$uid').set({
      'at': FieldValue.serverTimestamp(),
    });
    final ids = [myUid, uid]..sort();
    final match = await _db.doc('matches/${ids.join('_')}').get();
    if (match.exists && match.data()!['status'] == 'OPEN') {
      await MatchRepo.close(HumbleMatch.fromDoc(match.id, match.data()!));
    }
  }

  /// Report with the last few messages as context; block applies with it.
  /// The IT Rules SLA clock derives from the server-stamped createdAt.
  static Future<void> report({
    required String uid,
    required String reason,
    String detail = '',
    List<String> context = const [],
  }) async {
    await _db.collection('reports').add({
      'reporterId': myUid,
      'reportedId': uid,
      'reason': reason,
      'detail': detail,
      'context': context.take(10).toList(),
      'status': 'OPEN',
      'createdAt': FieldValue.serverTimestamp(),
    });
    await block(uid);
  }
}

// ---------------------------------------------------------------------------
// review desk (admin)

/// Whether the signed-in user is on the reviewer roster. Membership is an
/// admins/{uid} doc created in the Firebase console — clients can only
/// check their own.
/// A stream, not a one-shot read: reviewer access is granted out of band
/// (console or tool/grant_admin.sh) while the app is already running, and
/// a cached `false` would hide the Review desk until a full relaunch.
final amAdminProvider = StreamProvider<bool>((ref) {
  ref.watch(authStateProvider);
  if (_auth.currentUser == null) return Stream.value(false);
  return _db.doc('admins/$myUid').snapshots().map((d) => d.exists);
});

/// The review queue: every profile awaiting a verdict, oldest edit first.
final reviewQueueProvider = StreamProvider.autoDispose<List<DatingProfile>>((
  ref,
) {
  ref.watch(authStateProvider);
  if (_auth.currentUser == null) return const Stream.empty();
  return _db
      .collection('profiles')
      .where('status', isEqualTo: 'PENDING')
      .orderBy('updatedAt')
      .snapshots()
      .map((s) {
        final out = <DatingProfile>[];
        for (final d in s.docs) {
          try {
            out.add(DatingProfile.fromDoc(d.id, d.data()));
          } catch (_) {
            // A malformed doc must not stall the whole queue.
          }
        }
        return out;
      });
});

class Verification {
  const Verification({
    required this.uid,
    required this.pose,
    required this.path,
    required this.status,
  });

  final String uid;
  final String pose;

  /// Cleared by the reviewer when the selfie is deleted — the record keeps
  /// the verdict, not the face.
  final String path;
  final String status; // PENDING | APPROVED | DECLINED

  bool get pending => status == 'PENDING';

  static Verification fromDoc(String uid, Map<String, dynamic> d) =>
      Verification(
        uid: uid,
        pose: d['pose'] as String? ?? '',
        path: d['path'] as String? ?? '',
        status: d['status'] as String? ?? 'PENDING',
      );
}

abstract final class VerifyRepo {
  /// Ask to be verified. The pose is assigned SERVER-side (a Cloud
  /// Function moves REQUESTED → POSED) precisely so nobody can pick a
  /// pose to fit a photo they stole. A plain set() is also the re-request
  /// after a decline: it sheds the old pose, path and verdict, and the
  /// rules allow exactly that transition.
  static Future<void> request() => _db.doc('verifications/$myUid').set({
    'status': 'REQUESTED',
    'at': FieldValue.serverTimestamp(),
  });

  /// Attach the selfie to whatever pose was assigned.
  static Future<void> submit(File file) async {
    final id = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    final path = 'verify/$myUid/$id';
    await FirebaseStorage.instance.ref(path).putFile(file);
    await _db.doc('verifications/$myUid').update({
      'path': path,
      'status': 'PENDING',
      'at': FieldValue.serverTimestamp(),
    });
  }
}

/// The signed-in person's own verification state, live.
final myVerificationProvider = StreamProvider<Verification?>((ref) {
  ref.watch(authStateProvider);
  if (_auth.currentUser == null) return const Stream.empty();
  return _db
      .doc('verifications/$myUid')
      .snapshots()
      .map((s) => s.exists ? Verification.fromDoc(s.id, s.data()!) : null);
});

/// Pending identity checks awaiting a reviewer.
final verifyQueueProvider = StreamProvider.autoDispose<List<Verification>>((
  ref,
) {
  ref.watch(authStateProvider);
  if (_auth.currentUser == null) return const Stream.empty();
  return _db
      .collection('verifications')
      .where('status', isEqualTo: 'PENDING')
      .snapshots()
      .map((s) {
        final out = <Verification>[];
        for (final d in s.docs) {
          try {
            out.add(Verification.fromDoc(d.id, d.data()));
          } catch (_) {}
        }
        return out;
      });
});

class SafetyReport {
  const SafetyReport({
    required this.id,
    required this.reporterId,
    required this.reportedId,
    required this.reason,
    required this.detail,
    required this.context,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String reporterId;
  final String reportedId;
  final String reason;
  final String detail;
  final List<String> context;
  final String status; // OPEN | ACKED | RESOLVED
  final DateTime createdAt;

  /// The IT Rules 2021 clock, published in Settings and the privacy
  /// policy: acknowledge within 24 h, resolve within 15 days.
  Duration get ackDue =>
      createdAt.add(const Duration(hours: 24)).difference(DateTime.now());
  Duration get resolveDue =>
      createdAt.add(const Duration(days: 15)).difference(DateTime.now());
  bool get ackOverdue => status == 'OPEN' && ackDue.isNegative;

  static SafetyReport fromDoc(String id, Map<String, dynamic> d) =>
      SafetyReport(
        id: id,
        reporterId: d['reporterId'] as String,
        reportedId: d['reportedId'] as String,
        reason: d['reason'] as String? ?? '',
        detail: d['detail'] as String? ?? '',
        context: [...(d['context'] as List? ?? []).cast<String>()],
        status: d['status'] as String? ?? 'OPEN',
        createdAt: (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      );
}

/// Open work only — resolved reports stay in the collection as the record
/// that a complaint was made and handled, but they leave the desk.
final reportQueueProvider = StreamProvider.autoDispose<List<SafetyReport>>((
  ref,
) {
  ref.watch(authStateProvider);
  if (_auth.currentUser == null) return const Stream.empty();
  return _db
      .collection('reports')
      .where('status', whereIn: ['OPEN', 'ACKED'])
      .orderBy('createdAt')
      .snapshots()
      .map((s) {
        final out = <SafetyReport>[];
        for (final d in s.docs) {
          try {
            out.add(SafetyReport.fromDoc(d.id, d.data()));
          } catch (_) {
            // One malformed report must not stall the safety queue.
          }
        }
        return out;
      });
});

abstract final class AdminRepo {
  /// Acknowledge or resolve. Rules pin everything except these three
  /// fields, so a reviewer can move the clock but not rewrite the report.
  static Future<void> setReportStatus(String id, String status) =>
      _db.doc('reports/$id').update({
        'status': status,
        'handledBy': myUid,
        'handledAt': FieldValue.serverTimestamp(),
      });

  /// The verdict. Rules let admins change status and nothing else.
  static Future<void> setProfileStatus(String uid, String status) =>
      _db.doc('profiles/$uid').update({'status': status});

  /// The identity verdict. The selfie is deleted in the same breath —
  /// Humble keeps the answer, not the face — and `path` is cleared so the
  /// record never points at bytes that are gone.
  static Future<void> decideVerification(
    Verification v, {
    required bool approved,
  }) async {
    if (v.path.isNotEmpty) {
      // The verdict clears `path`, so the bytes MUST actually be gone
      // first — swallowing a failed delete here would orphan the selfie
      // while the record claims it was destroyed. Only "already gone"
      // is tolerable; any other failure aborts so the reviewer retries.
      try {
        await FirebaseStorage.instance.ref(v.path).delete();
      } on FirebaseException catch (e) {
        if (e.code != 'object-not-found') rethrow;
      }
    }
    await _db.doc('verifications/${v.uid}').update({
      'status': approved ? 'APPROVED' : 'DECLINED',
      'path': '',
      'decidedBy': myUid,
      'decidedAt': FieldValue.serverTimestamp(),
    });
    // Both directions: approval grants the badge, decline revokes any
    // badge already held — the reviewer just judged that these photos and
    // this face do not match.
    await _db
        .doc('profiles/${v.uid}')
        .update({'verified': approved})
        .catchError((_) {});
  }

  /// Every photo of a user, all statuses — reviewers see the originals.
  static Future<List<PhotoItem>> photosOf(String uid) async {
    final snap = await _db.collection('photos/$uid/items').get();
    return [
      for (final d in snap.docs)
        PhotoItem(
          id: d.id,
          path: d.data()['path'] as String,
          status: d.data()['status'] as String,
          order: d.data()['order'] as int? ?? 0,
        ),
    ]..sort((a, b) => a.order.compareTo(b.order));
  }

  static Future<void> setPhotoStatus(
    String uid,
    String photoId,
    String status,
  ) => _db.doc('photos/$uid/items/$photoId').update({'status': status});
}
