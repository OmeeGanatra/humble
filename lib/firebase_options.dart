import 'package:firebase_core/firebase_core.dart';

/// Hand-written options (no GoogleService-Info.plist needed) — same pattern
/// as beep. These are public client identifiers, not secrets; access is
/// governed entirely by security rules.
abstract final class DefaultFirebaseOptions {
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyCFFb5GzeOCoMXQ-YmfVTCV7-pYsWk2u78',
    appId: '1:703022210574:ios:5c1136e606d8772748265f',
    messagingSenderId: '703022210574',
    projectId: 'humble-app-bedca',
    storageBucket: 'humble-app-bedca.firebasestorage.app',
    iosBundleId: 'com.skykraft.humble',
  );
}
