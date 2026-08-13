import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Email + password, nothing clever. The person types their own
/// credentials; the app never sees anything beyond this session.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _creating = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final auth = FirebaseAuth.instance;
      if (_creating) {
        await auth.createUserWithEmailAndPassword(
          email: _email.text.trim(),
          password: _password.text,
        );
      } else {
        await auth.signInWithEmailAndPassword(
          email: _email.text.trim(),
          password: _password.text,
        );
      }
    } on FirebaseAuthException catch (e) {
      setState(() => _error = switch (e.code) {
            'invalid-credential' ||
            'wrong-password' ||
            'user-not-found' =>
              "That email and password don't match.",
            'email-already-in-use' =>
              'That email already has an account — sign in instead.',
            'weak-password' => 'Pick a longer password (8+ characters).',
            'invalid-email' => "That doesn't look like an email address.",
            _ => 'Something went wrong. Try again.',
          });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(H.s5),
          children: [
            const SizedBox(height: 60),
            Text('Humble', style: text.displaySmall),
            const SizedBox(height: H.s2),
            Text(
              'The app where two people who said no\nend up saying hello.',
              style: text.bodyLarge,
            ),
            const SizedBox(height: 48),
            TextField(
              controller: _email,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.emailAddress,
              textCapitalization: TextCapitalization.none,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: H.s3),
            TextField(
              controller: _password,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Password'),
              onSubmitted: (_) => _go(),
            ),
            if (_error != null) ...[
              const SizedBox(height: H.s3),
              Text(
                _error!,
                style: text.bodyMedium
                    ?.copyWith(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: H.s4),
            FilledButton(
              onPressed: _busy ? null : _go,
              child: Text(_creating ? 'Create account' : 'Sign in'),
            ),
            const SizedBox(height: H.s2),
            TextButton(
              onPressed: () => setState(() => _creating = !_creating),
              child: Text(
                _creating
                    ? 'Have an account? Sign in'
                    : 'New here? Create an account',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
