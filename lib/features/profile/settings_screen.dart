import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/export.dart';
import '../../core/legal.dart';
import '../../core/photo.dart';
import '../../core/push.dart';
import '../../core/theme.dart';
import '../../data/repos.dart';
import '../onboarding/profile_setup_screen.dart';
import '../verify/verify_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider).valueOrNull;
    final photos = ref.watch(myPhotosProvider).valueOrNull ?? [];
    final filters = ref.watch(deckFiltersProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('You')),
      body: profile == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(H.s4),
              children: [
                ProfileHeader(
                  profile: profile,
                  onEdit: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ProfileSetupScreen(existing: profile),
                    ),
                  ),
                ),
                const SizedBox(height: H.s4),
                Text('PHOTOS', style: text.labelSmall),
                const SizedBox(height: H.s2),
                _PhotoGrid(profile: profile, photos: photos),
                const SizedBox(height: H.s4),
                Text('DISCOVERY', style: text.labelSmall),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Snooze'),
                  subtitle: const Text(
                    'Hide me from every deck. Matches stay.',
                  ),
                  value: !profile.active,
                  activeThumbColor: H.accent,
                  onChanged: (snoozed) =>
                      ProfileRepo.save(profile.copyWith(active: !snoozed)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Hide my distance'),
                  subtitle: const Text('Cards show no distance bucket at all.'),
                  value: profile.hideDistance,
                  activeThumbColor: H.accent,
                  onChanged: (hide) =>
                      ProfileRepo.save(profile.copyWith(hideDistance: hide)),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Age range'),
                  subtitle: Text('${filters.ageMin}–${filters.ageMax}'),
                  trailing: SizedBox(
                    width: 180,
                    child: RangeSlider(
                      values: RangeValues(
                        filters.ageMin.toDouble(),
                        filters.ageMax.toDouble(),
                      ),
                      min: 18,
                      max: 99,
                      onChanged: (v) =>
                          ref.read(deckFiltersProvider.notifier).state = (
                            ageMin: v.start.round(),
                            ageMax: v.end.round(),
                          ),
                    ),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Verification'),
                  subtitle: Text(switch ((
                    profile.verified,
                    ref.watch(myVerificationProvider).valueOrNull?.status,
                  )) {
                    (true, _) => 'Verified — your card carries the badge.',
                    (_, 'PENDING') => 'Selfie submitted, awaiting review.',
                    (_, 'REQUESTED' || 'POSED') =>
                      'Your pose is ready — finish your verification.',
                    (_, 'DECLINED') =>
                      "That selfie didn't match your photos. Try again.",
                    _ =>
                      'Prove your photos are you with a posed selfie. '
                          'Seen only by a reviewer, deleted after.',
                  }),
                  trailing: profile.verified
                      ? const Icon(Icons.verified, color: H.accent)
                      : const Icon(Icons.chevron_right),
                  onTap: profile.verified
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const VerifyScreen(),
                          ),
                        ),
                ),
                if (ref.watch(amAdminProvider).valueOrNull ?? false) ...[
                  const Divider(height: H.s5),
                  Text('REVIEW DESK', style: text.labelSmall),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Review profiles'),
                    subtitle: const Text(
                      'Approve or decline pending profiles and photos.',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/admin'),
                  ),
                ],
                const Divider(height: H.s5),
                Text('LEGAL & SAFETY', style: text.labelSmall),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Grievance officer'),
                  // Selectable so the address can be copied without adding a
                  // URL-launcher dependency for one line of text.
                  subtitle: SelectableText(
                    Legal.grievanceBlurb,
                    style: text.bodySmall,
                  ),
                ),
                if (Legal.privacyPolicyUrl.isNotEmpty)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Privacy policy'),
                    subtitle: SelectableText(
                      Legal.privacyPolicyUrl,
                      style: text.bodySmall,
                    ),
                  ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Download my data'),
                  subtitle: const Text(
                    'Everything Humble holds about you, as a file you keep. '
                    'Swipes are counted, not listed.',
                  ),
                  trailing: const Icon(Icons.ios_share),
                  onTap: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      await ExportRepo.shareFile();
                    } catch (_) {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text(
                            "Couldn't build your file — try again.",
                          ),
                        ),
                      );
                    }
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Consent'),
                  subtitle: Text(
                    'You accepted $consentVersion. Revoking removes you '
                    'from all decks and deletes your dating data.',
                  ),
                ),
                const Divider(height: H.s5),
                OutlinedButton(
                  onPressed: () async {
                    // Drop this device's token first, so whoever holds the
                    // phone next is not notified about someone else's
                    // matches.
                    await PushRepo.unregister();
                    await FirebaseAuth.instance.signOut();
                  },
                  child: const Text('Sign out'),
                ),
                const SizedBox(height: H.s2),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: () => _confirmErasure(context, ref),
                  child: const Text('Revoke consent & delete everything'),
                ),
                const SizedBox(height: H.s5),
              ],
            ),
    );
  }

  Future<void> _confirmErasure(BuildContext context, WidgetRef ref) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Delete everything?'),
        content: const Text(
          'This revokes your dating consent, deletes your profile, '
          'photos, swipes and messages, closes your matches, and deletes '
          'your account. There is no undo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('Keep my account'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Delete everything'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await ConsentRepo.revoke();
      await ConsentRepo.purgeAndDelete();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login' && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sign in again first, then delete — a security requirement.',
            ),
          ),
        );
      }
    } catch (_) {
      // Purge is resumable: consent is already revoked, every step is
      // idempotent, and re-running finishes what was interrupted.
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Deletion did not finish — check your connection '
              'and try again.',
            ),
          ),
        );
      }
    }
  }
}

/// Photo, name, intention, review status, and the edit affordance.
/// Extracted from Settings so its layout is pinned by a widget test —
/// this Row is where a themed button once collapsed the name column.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({super.key, required this.profile, this.onEdit});

  final DatingProfile profile;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SizedBox(
            width: 64,
            height: 64,
            child: HumblePhoto(
              path: profile.primaryPhoto,
              fallbackName: profile.name,
            ),
          ),
        ),
        const SizedBox(width: H.s3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      '${profile.name}, ${profile.age}',
                      style: text.titleLarge,
                    ),
                  ),
                  if (profile.verified) ...[
                    const SizedBox(width: 5),
                    const Icon(Icons.verified, size: 17, color: H.accent),
                  ],
                ],
              ),
              Text(
                DatingProfile.intentions[profile.intention] ?? '',
                style: text.bodySmall,
              ),
              Text(
                switch (profile.status) {
                  'LIVE' => 'Live — visible in decks',
                  'REJECTED' => 'Not approved — edit to resubmit',
                  _ => 'In review',
                },
                style: text.bodySmall?.copyWith(
                  color: profile.live ? H.sage : H.accent,
                ),
              ),
            ],
          ),
        ),
        // The theme gives outlined buttons minimumSize Size.fromHeight(50),
        // which is Size(double.infinity, 50) — an infinite minimum WIDTH.
        // That is what makes the full-width primary buttons full width, but
        // in a Row it claims every pixel and squeezes the name column to one
        // character per line. Constrain it to its content here.
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(76, 40)),
          onPressed: onEdit,
          child: const Text('Edit'),
        ),
      ],
    );
  }
}

class _PhotoGrid extends ConsumerWidget {
  const _PhotoGrid({required this.profile, required this.photos});
  final DatingProfile profile;
  final List<PhotoItem> photos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: H.s2,
      crossAxisSpacing: H.s2,
      children: [
        for (final photo in photos)
          Stack(
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: HumblePhoto(
                  path: photo.path,
                  fallbackName: profile.name,
                ),
              ),
              if (photo.status != 'LIVE')
                Positioned(
                  left: 4,
                  bottom: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: photo.status == 'PENDING'
                          ? Colors.black54
                          : Theme.of(context).colorScheme.error,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      photo.status == 'PENDING' ? 'In review' : 'Rejected',
                      style: const TextStyle(color: Colors.white, fontSize: 10),
                    ),
                  ),
                ),
              if (photo.status == 'LIVE' && profile.primaryPhoto != photo.path)
                Positioned(
                  left: 2,
                  top: 2,
                  child: IconButton(
                    tooltip: 'Make primary',
                    icon: const Icon(
                      Icons.star_border,
                      color: Colors.white,
                      size: 18,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black38,
                    ),
                    onPressed: () => ProfileRepo.save(
                      profile.copyWith(primaryPhoto: photo.path),
                    ),
                  ),
                ),
              Positioned(
                right: 2,
                top: 2,
                child: IconButton(
                  tooltip: 'Remove photo',
                  icon: const Icon(Icons.close, color: Colors.white, size: 18),
                  style: IconButton.styleFrom(backgroundColor: Colors.black38),
                  onPressed: () => PhotoRepo.remove(photo),
                ),
              ),
            ],
          ),
        if (photos.length < 6)
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () async {
              final picked = await ImagePicker().pickImage(
                source: ImageSource.gallery,
                maxWidth: 1600,
                imageQuality: 85,
              );
              if (picked == null) return;
              try {
                await PhotoRepo.upload(File(picked.path), photos.length);
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Upload failed — photo storage may not be enabled '
                        'yet on this project.',
                      ),
                    ),
                  );
                }
              }
            },
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: H.accent.withValues(alpha: 0.4)),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.add_a_photo_outlined, color: H.accent),
                  const SizedBox(height: 4),
                  Text('Add', style: text.bodySmall),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
