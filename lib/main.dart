import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/theme.dart';
import 'data/repos.dart';
import 'features/admin/admin_screen.dart';
import 'features/auth/auth_screen.dart';
import 'features/chat/chat_screen.dart';
import 'features/home/home_shell.dart';
import 'features/onboarding/consent_screen.dart';
import 'features/onboarding/profile_setup_screen.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.ios);
  runApp(const ProviderScope(child: HumbleApp()));
}

// One GoRouter for the app's whole life. The redirect READS auth, admin
// and gate state and a refreshListenable re-evaluates it when they
// change — the provider must never WATCH them, because rebuilding the
// provider would mint a fresh router and throw away the navigation
// stack, which is exactly how a cold-start notification tap used to
// lose its chat the moment the gate resolved.
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.onDispose(refresh.dispose);
  ref.listen(authStateProvider, (_, _) => refresh.value++);
  ref.listen(amAdminProvider, (_, _) => refresh.value++);
  ref.listen(gateProvider, (_, _) => refresh.value++);
  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authStateProvider);
      final admin = ref.read(amAdminProvider);
      if (auth.isLoading || admin.isLoading) return null;
      final signedIn = auth.valueOrNull != null;
      final at = state.matchedLocation;
      if (!signedIn) return at == '/auth' ? null : '/auth';

      // Staff branch off here, before any dating-flow gate is even
      // consulted: an admin account is not a dating user, has no
      // consent and no profile, and must never see the deck, matches,
      // a chat, or onboarding. It has exactly one screen.
      if (admin.valueOrNull ?? false) {
        return at == '/admin' ? null : '/admin';
      }
      if (at == '/admin') return '/';

      final gate = ref.read(gateProvider);
      if (gate.isLoading) return null;
      final g = gate.valueOrNull ?? (consented: false, hasProfile: false);
      if (!g.consented) return at == '/consent' ? null : '/consent';
      if (!g.hasProfile) return at == '/setup' ? null : '/setup';
      if (at == '/auth' || at == '/consent' || at == '/setup') return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (_, _) => const HomeShell()),
      GoRoute(path: '/auth', builder: (_, _) => const AuthScreen()),
      GoRoute(path: '/consent', builder: (_, _) => const ConsentScreen()),
      GoRoute(path: '/setup', builder: (_, _) => const ProfileSetupScreen()),
      GoRoute(
        path: '/chat/:id',
        builder: (_, state) => ChatScreen(matchId: state.pathParameters['id']!),
      ),
      GoRoute(path: '/admin', builder: (_, _) => const AdminScreen()),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class HumbleApp extends ConsumerStatefulWidget {
  const HumbleApp({super.key});

  @override
  ConsumerState<HumbleApp> createState() => _HumbleAppState();
}

class _HumbleAppState extends ConsumerState<HumbleApp> {
  @override
  void initState() {
    super.initState();
    _wireNotificationTaps();
  }

  /// A notification is a promise about a destination. Both kinds Humble
  /// sends carry a matchId, so both land in that chat — whether the tap
  /// launched the app cold (getInitialMessage) or woke it from the
  /// background (onMessageOpenedApp). While the app is open, iOS is told
  /// to present the banner too; a message arriving mid-session would
  /// otherwise vanish silently.
  Future<void> _wireNotificationTaps() async {
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        sound: true,
      );
      final initial = await messaging.getInitialMessage();
      if (initial != null) _openFrom(initial);
      FirebaseMessaging.onMessageOpenedApp.listen(_openFrom);
    } catch (_) {
      // Push being unavailable must never delay the app itself.
    }
  }

  void _openFrom(RemoteMessage message) {
    final matchId = message.data['matchId'];
    if (matchId is String && matchId.isNotEmpty) {
      // push, not go: the router's redirect still guards the gates, and
      // backing out of the chat lands on the deck as usual.
      ref.read(routerProvider).push('/chat/$matchId');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Humble',
      debugShowCheckedModeBanner: false,
      theme: humbleTheme(Brightness.light),
      darkTheme: humbleTheme(Brightness.dark),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
