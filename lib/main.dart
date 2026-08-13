import 'package:firebase_core/firebase_core.dart';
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

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authStateProvider);
  final gate = ref.watch(gateProvider);
  return GoRouter(
    initialLocation: '/',
    redirect: (context, state) {
      if (auth.isLoading || gate.isLoading) return null;
      final signedIn = auth.valueOrNull != null;
      final g = gate.valueOrNull ?? (consented: false, hasProfile: false);
      final at = state.matchedLocation;
      if (!signedIn) return at == '/auth' ? null : '/auth';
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
});

class HumbleApp extends ConsumerWidget {
  const HumbleApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Humble',
      debugShowCheckedModeBanner: false,
      theme: humbleTheme(Brightness.light),
      darkTheme: humbleTheme(Brightness.dark),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
