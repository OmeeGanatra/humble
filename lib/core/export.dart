import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// DPDP §11: a person may obtain a summary of the personal data being
/// processed about them, and the processing activities involved.
///
/// The export is assembled **on the device, from what that person can
/// already read** — it deliberately uses no admin path and no Function.
/// That means it can never disclose more than the rules allow, which also
/// makes it impossible to turn into a data-exfiltration tool if the client
/// is tampered with.
///
/// Two things are summarised rather than dumped, because they are somebody
/// else's data as much as this person's:
///   * swipes are reported as counts, not as a list of who was passed on —
///     revealing that would leak judgements about other people;
///   * messages include only what this person wrote, never the replies.
abstract final class ExportRepo {
  static final _db = FirebaseFirestore.instance;
  static final _auth = FirebaseAuth.instance;

  static Future<Map<String, dynamic>> build() async {
    final user = _auth.currentUser!;
    final uid = user.uid;

    // Fetched separately rather than through an untyped Future.wait, so
    // every snapshot keeps its Map<String, dynamic> type.
    final private = (await _db.doc('private/$uid').get()).data();
    final profile = (await _db.doc('profiles/$uid').get()).data();
    final verification = (await _db.doc('verifications/$uid').get()).data();
    final photos = (await _db.collection('photos/$uid/items').get()).docs;
    final swipes = (await _db.collection('swipes/$uid/out').get()).docs;
    final blocks = (await _db.collection('blocks/$uid/list').get()).docs;
    final limits = (await _db.collection('limits/$uid/days').get()).docs;
    final matches =
        (await _db
                .collection('matches')
                .where('users', arrayContains: uid)
                .get())
            .docs;

    // Only the messages this person wrote. The other side of a
    // conversation belongs to the other person.
    final conversations = <Map<String, dynamic>>[];
    for (final m in matches) {
      final mine = await _db
          .collection('matches/${m.id}/messages')
          .where('senderId', isEqualTo: uid)
          .get();
      conversations.add({
        'matchId': m.id,
        'status': m.data()['status'],
        'createdAt': _stamp(m.data()['createdAt']),
        'messagesYouSent': [
          for (final d in mine.docs)
            {'text': d.data()['text'], 'at': _stamp(d.data()['at'])},
        ],
      });
    }

    return {
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'aboutThisFile':
          'Everything Humble holds about you that you are entitled to see. '
          'Swipes are counted rather than listed, and conversations include '
          'only messages you sent — the rest is other people\'s data.',
      'account': {
        'uid': uid,
        'phone': user.phoneNumber,
        'signedUp': user.metadata.creationTime?.toUtc().toIso8601String(),
      },
      'consent': private == null
          ? null
          : {
              'version': private['consentVersion'],
              'acceptedAt': _stamp(private['consentAt']),
              'revokedAt': _stamp(private['revokedAt']),
              'dateOfBirth': _stamp(private['birthDate']),
              'note':
                  'Your date of birth is stored to prove you are 18+ and is '
                  'never shown to anyone.',
            },
      'profile': profile == null ? null : _clean(profile),
      'location': {
        'cell': profile?['cell'],
        'note':
            'A geohash cell roughly 4.9 km across. Humble never receives or '
            'stores your precise coordinates.',
      },
      'photos': [
        for (final p in photos)
          {'status': p.data()['status'], 'uploadedAt': _stamp(p.data()['at'])},
      ],
      'verification': verification == null
          ? null
          : {'status': verification['status'], 'pose': verification['pose']},
      'swipes': {
        'total': swipes.length,
        'passes': swipes.where((d) => d.data()['dir'] == 'L').length,
        'interested': swipes.where((d) => d.data()['dir'] == 'R').length,
        'note':
            'Counts only. Who you swiped on is a judgement about another '
            'person and is never disclosed, to you or to them.',
      },
      'dailySwipeCounters': {for (final d in limits) d.id: d.data()['count']},
      'blocksYouMade': blocks.length,
      'conversations': conversations,
    };
  }

  /// Strips server-internal fields a person did not write.
  static Map<String, dynamic> _clean(Map p) => {
    for (final e in p.entries)
      if (e.key != 'updatedAt') e.key.toString(): _stamp(e.value) ?? e.value,
  };

  static String? _stamp(dynamic v) =>
      v is Timestamp ? v.toDate().toUtc().toIso8601String() : null;

  /// Write it out and hand it to the system share sheet — the file leaves
  /// the device only if the person chooses where it goes.
  static Future<void> shareFile() async {
    final data = await build();
    final json = const JsonEncoder.withIndent('  ').convert(data);
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now().toUtc().toIso8601String().split('T').first;
    final file = File('${dir.path}/humble-data-$stamp.json');
    await file.writeAsString(json);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: 'Your Humble data',
      ),
    );
  }
}
