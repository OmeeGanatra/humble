import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

/// Push registration.
///
/// Humble sends two kinds of notification and no others: you matched, and
/// you have a message. Nothing promotional, nothing engineered to pull
/// people back — the spec's ban on rewards that escalate contact volume
/// applies here too.
///
/// Notifications are also what makes the 24-hour first-move window fair:
/// without them a match can expire before either person knows it exists.
abstract final class PushRepo {
  static final _db = FirebaseFirestore.instance;
  static final _auth = FirebaseAuth.instance;
  static bool _listening = false;

  /// Ask once, then keep the current device's token registered. Safe to
  /// call on every launch; iOS shows its prompt only the first time.
  static Future<void> register() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;

      // On iOS the APNs token can lag behind the FCM one right after the
      // permission prompt; getToken() throws rather than waiting, and a
      // throw here must never break sign-in.
      final token = await messaging.getToken();
      if (token != null) await _save(uid, token);

      if (!_listening) {
        _listening = true;
        messaging.onTokenRefresh.listen((t) {
          final current = _auth.currentUser?.uid;
          if (current != null) _save(current, t).catchError((_) {});
        });
      }
    } catch (_) {
      // No push is a degraded experience, never a broken one.
    }
  }

  static Future<void> _save(String uid, String token) => _db
      .doc('push/$uid/tokens/$token')
      .set({'at': FieldValue.serverTimestamp()});

  /// Drop this device's token — on sign-out so the next person to use the
  /// phone gets nothing, and as part of the DPDP purge.
  static Future<void> unregister() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _db.doc('push/$uid/tokens/$token').delete();
    } catch (_) {}
  }

  /// Every token for a user, deleted. Used by the purge.
  static Future<void> deleteAll(String uid) async {
    final snap = await _db.collection('push/$uid/tokens').get();
    await Future.wait([for (final d in snap.docs) d.reference.delete()]);
  }
}
