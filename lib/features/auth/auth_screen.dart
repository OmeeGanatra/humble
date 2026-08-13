import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Phone-only sign-in: number → OTP → session. No passwords anywhere.
/// Numbers without a country code are assumed Indian (+91). On iOS,
/// verification uses silent APNs when available and falls back to
/// reCAPTCHA via the encoded-app-id URL scheme in Info.plist.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  String? _verificationId;
  int? _resendToken;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  String get _normalizedPhone {
    var raw = _phone.text.replaceAll(RegExp(r'[\s\-()]'), '');
    if (raw.startsWith('00')) raw = '+${raw.substring(2)}';
    if (!raw.startsWith('+')) {
      raw = '+91${raw.startsWith('0') ? raw.substring(1) : raw}';
    }
    return raw;
  }

  Future<void> _sendCode({bool resend = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: _normalizedPhone,
        forceResendingToken: resend ? _resendToken : null,
        verificationCompleted: (credential) async {
          // Instant/auto verification — signing in unmounts this screen.
          try {
            await FirebaseAuth.instance.signInWithCredential(credential);
          } on FirebaseAuthException catch (e) {
            _fail(e);
          } catch (_) {
            _unstick();
          }
        },
        verificationFailed: _fail,
        codeSent: (verificationId, resendToken) {
          if (!mounted) return;
          setState(() {
            _busy = false;
            _verificationId = verificationId;
            _resendToken = resendToken;
          });
        },
        codeAutoRetrievalTimeout: (verificationId) {
          _verificationId = verificationId;
        },
      );
    } on FirebaseAuthException catch (e) {
      _fail(e);
    } catch (_) {
      _unstick();
    }
  }

  Future<void> _confirmCode() async {
    final id = _verificationId;
    final code = _code.text.trim();
    if (id == null || code.length < 6) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FirebaseAuth.instance.signInWithCredential(
        PhoneAuthProvider.credential(verificationId: id, smsCode: code),
      );
      // authStateProvider routes away from here on success.
    } on FirebaseAuthException catch (e) {
      _fail(e);
    } catch (_) {
      _unstick();
    }
  }

  /// A platform/setup error must never strand the screen in busy — every
  /// auth call funnels unknown throws here.
  void _unstick() {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = 'Something went wrong. Try again.';
    });
  }

  void _fail(FirebaseAuthException e) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = switch (e.code) {
        'invalid-phone-number' => "That doesn't look like a phone number.",
        'invalid-verification-code' =>
          "That code isn't right — check it and try again.",
        'session-expired' => 'That code expired — send a fresh one.',
        'too-many-requests' || 'quota-exceeded' =>
          'Too many attempts from this device — wait a while and retry.',
        'billing-not-enabled' =>
          'SMS sign-in is not enabled on this Firebase project yet.',
        // Fires when the project's SMS region policy does not allow this
        // number's country — the provider itself is on.
        'operation-not-allowed' =>
          "We can't send codes to this number's region yet.",
        // Carry the code: a bare "something went wrong" is undiagnosable
        // from a TestFlight report.
        _ => 'Something went wrong (${e.code}). Try again.',
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final awaitingCode = _verificationId != null;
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
            if (!awaitingCode) ...[
              TextField(
                controller: _phone,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.phone,
                autofillHints: const [AutofillHints.telephoneNumber],
                decoration: const InputDecoration(
                  labelText: 'Phone number',
                  hintText: '+91 98765 43210',
                ),
                onSubmitted: (_) => _sendCode(),
              ),
              const SizedBox(height: H.s2),
              Text(
                'We sign you in with a one-time code — no passwords. '
                'Numbers without a country code are treated as +91.',
                style: text.bodySmall,
              ),
            ] else ...[
              Text('Code sent to $_normalizedPhone', style: text.titleMedium),
              const SizedBox(height: H.s3),
              TextField(
                controller: _code,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.number,
                maxLength: 6,
                autofillHints: const [AutofillHints.oneTimeCode],
                decoration: const InputDecoration(
                  labelText: '6-digit code',
                  counterText: '',
                ),
                onSubmitted: (_) => _confirmCode(),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: H.s3),
              Text(
                _error!,
                style: text.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: H.s4),
            FilledButton(
              onPressed: _busy
                  ? null
                  : awaitingCode
                  ? _confirmCode
                  : _sendCode,
              child: Text(awaitingCode ? 'Verify' : 'Text me a code'),
            ),
            if (awaitingCode) ...[
              const SizedBox(height: H.s2),
              TextButton(
                onPressed: _busy ? null : () => _sendCode(resend: true),
                child: const Text('Resend code'),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _verificationId = null;
                        _resendToken = null;
                        _code.clear();
                        _error = null;
                      }),
                child: const Text('Use a different number'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
