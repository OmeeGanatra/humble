import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/repos.dart';

/// DPDP consent + the one-time DOB. The birthdate is written once, is
/// immutable afterwards, and the server rules reject anyone under 18 —
/// the picker's constraint is UX, not the enforcement.
class ConsentScreen extends ConsumerStatefulWidget {
  const ConsentScreen({super.key});

  @override
  ConsumerState<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends ConsumerState<ConsentScreen> {
  DateTime? _birthDate;
  bool _agreed = false;
  bool _busy = false;
  String? _error;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 25, now.month, now.day),
      firstDate: DateTime(now.year - 100),
      lastDate: now,
      helpText: 'Your date of birth',
    );
    if (picked != null) setState(() => _birthDate = picked);
  }

  Future<void> _continue() async {
    final birth = _birthDate;
    if (birth == null || !_agreed) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ConsentRepo.grant(birth);
      ref.invalidate(gateProvider);
    } catch (_) {
      setState(
        () => _error =
            'You must be 18 or older to use Humble. This is checked, not asked.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Before you start'),
        actions: [
          TextButton(
            onPressed: () => FirebaseAuth.instance.signOut(),
            child: const Text('Sign out'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(H.s4),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(H.s4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Consent for dating', style: text.titleLarge),
                  const SizedBox(height: H.s3),
                  Text(
                    'Humble processes the profile you write, your swipes, '
                    'your matches and messages, your photos, and a coarse '
                    '(~5 km) location cell to show people near you. Your '
                    'exact location and date of birth are never shown to '
                    'anyone.\n\n'
                    'A human reviews every profile and photo before it '
                    'becomes visible to other people.\n\n'
                    'You can revoke this consent at any time in Settings — '
                    'that removes you from every deck and deletes your '
                    'dating data. Deleting your account erases everything.\n\n'
                    'Version: $consentVersion',
                    style: text.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: H.s3),
          Card(
            child: ListTile(
              onTap: _pickDate,
              title: Text(
                _birthDate == null
                    ? 'Date of birth'
                    : 'Born ${_birthDate!.toLocal().toString().substring(0, 10)}',
                style: text.titleMedium,
              ),
              subtitle: const Text(
                'Set once, never shown, never editable. 18+ only.',
              ),
              trailing: const Icon(Icons.cake_outlined),
            ),
          ),
          const SizedBox(height: H.s3),
          CheckboxListTile(
            value: _agreed,
            onChanged: (v) => setState(() => _agreed = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('I agree, and I am 18 or older'),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: H.s2),
              child: Text(
                _error!,
                style: text.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          const SizedBox(height: H.s4),
          FilledButton(
            onPressed: _birthDate != null && _agreed && !_busy
                ? _continue
                : null,
            child: const Text('I consent — continue'),
          ),
        ],
      ),
    );
  }
}
