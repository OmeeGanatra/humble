import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/photo.dart';
import '../../core/theme.dart';
import '../../data/repos.dart';
import '../onboarding/profile_setup_screen.dart';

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
                Row(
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
                          Text('${profile.name}, ${profile.age}',
                              style: text.titleLarge),
                          Text(
                            DatingProfile.intentions[profile.intention] ?? '',
                            style: text.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              ProfileSetupScreen(existing: profile),
                        ),
                      ),
                      child: const Text('Edit'),
                    ),
                  ],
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
                      'Hide me from every deck. Matches stay.'),
                  value: !profile.active,
                  activeThumbColor: H.wine,
                  onChanged: (snoozed) => ProfileRepo.save(DatingProfile(
                    uid: profile.uid,
                    name: profile.name,
                    age: profile.age,
                    gender: profile.gender,
                    seeking: profile.seeking,
                    bio: profile.bio,
                    prompts: profile.prompts,
                    interests: profile.interests,
                    intention: profile.intention,
                    cell: profile.cell,
                    radiusKm: profile.radiusKm,
                    hideDistance: profile.hideDistance,
                    active: !snoozed,
                    heightCm: profile.heightCm,
                    work: profile.work,
                    education: profile.education,
                    primaryPhoto: profile.primaryPhoto,
                  )),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Hide my distance'),
                  subtitle:
                      const Text('Cards show no distance bucket at all.'),
                  value: profile.hideDistance,
                  activeThumbColor: H.wine,
                  onChanged: (hide) => ProfileRepo.save(DatingProfile(
                    uid: profile.uid,
                    name: profile.name,
                    age: profile.age,
                    gender: profile.gender,
                    seeking: profile.seeking,
                    bio: profile.bio,
                    prompts: profile.prompts,
                    interests: profile.interests,
                    intention: profile.intention,
                    cell: profile.cell,
                    radiusKm: profile.radiusKm,
                    hideDistance: hide,
                    active: profile.active,
                    heightCm: profile.heightCm,
                    work: profile.work,
                    education: profile.education,
                    primaryPhoto: profile.primaryPhoto,
                  )),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Age range'),
                  subtitle: Text('${filters.ageMin}–${filters.ageMax}'),
                  trailing: SizedBox(
                    width: 180,
                    child: RangeSlider(
                      values: RangeValues(filters.ageMin.toDouble(),
                          filters.ageMax.toDouble()),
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
                const Divider(height: H.s5),
                Text('LEGAL & SAFETY', style: text.labelSmall),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Grievance officer'),
                  subtitle: const Text(
                      '[GRIEVANCE OFFICER NAME] · [GRIEVANCE CONTACT]\n'
                      'Reports acknowledged within 24 h, resolved within '
                      '15 days (IT Rules, 2021).'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Consent'),
                  subtitle: Text(
                      'You accepted $consentVersion. Revoking removes you '
                      'from all decks and deletes your dating data.'),
                ),
                const Divider(height: H.s5),
                OutlinedButton(
                  onPressed: () => FirebaseAuth.instance.signOut(),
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
            'your account. There is no undo.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(d).pop(false),
              child: const Text('Keep my account')),
          FilledButton(
              onPressed: () => Navigator.of(d).pop(true),
              child: const Text('Delete everything')),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await ConsentRepo.revoke();
      await ConsentRepo.purgeAndDelete();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login' && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Sign in again first, then delete — a security requirement.'),
        ));
      }
    } catch (_) {
      // Purge is resumable: consent is already revoked, every step is
      // idempotent, and re-running finishes what was interrupted.
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Deletion did not finish — check your connection '
              'and try again.'),
        ));
      }
    }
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
                    path: photo.path, fallbackName: profile.name),
              ),
              if (photo.status != 'LIVE')
                Positioned(
                  left: 4,
                  bottom: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: photo.status == 'PENDING'
                          ? Colors.black54
                          : Theme.of(context).colorScheme.error,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      photo.status == 'PENDING' ? 'In review' : 'Rejected',
                      style: const TextStyle(
                          color: Colors.white, fontSize: 10),
                    ),
                  ),
                ),
              if (photo.status == 'LIVE' &&
                  profile.primaryPhoto != photo.path)
                Positioned(
                  left: 2,
                  top: 2,
                  child: IconButton(
                    tooltip: 'Make primary',
                    icon: const Icon(Icons.star_border,
                        color: Colors.white, size: 18),
                    style: IconButton.styleFrom(
                        backgroundColor: Colors.black38),
                    onPressed: () => ProfileRepo.save(DatingProfile(
                      uid: profile.uid,
                      name: profile.name,
                      age: profile.age,
                      gender: profile.gender,
                      seeking: profile.seeking,
                      bio: profile.bio,
                      prompts: profile.prompts,
                      interests: profile.interests,
                      intention: profile.intention,
                      cell: profile.cell,
                      radiusKm: profile.radiusKm,
                      hideDistance: profile.hideDistance,
                      active: profile.active,
                      heightCm: profile.heightCm,
                      work: profile.work,
                      education: profile.education,
                      primaryPhoto: photo.path,
                    )),
                  ),
                ),
              Positioned(
                right: 2,
                top: 2,
                child: IconButton(
                  tooltip: 'Remove photo',
                  icon: const Icon(Icons.close,
                      color: Colors.white, size: 18),
                  style:
                      IconButton.styleFrom(backgroundColor: Colors.black38),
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
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text(
                        'Upload failed — photo storage may not be enabled '
                        'yet on this project.'),
                  ));
                }
              }
            },
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: H.wine.withValues(alpha: 0.4)),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.add_a_photo_outlined, color: H.wine),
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
