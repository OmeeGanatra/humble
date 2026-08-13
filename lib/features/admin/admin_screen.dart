import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/photo.dart';
import '../../core/theme.dart';
import '../../data/repos.dart';

/// The review desk: every profile (and photo) passes a human here before
/// any other user can see it. Reachable only by uids with an admins/{uid}
/// doc — granted in the Firebase console, never from a client.
class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(reviewQueueProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Review')),
      body: switch (queue) {
        AsyncData(value: final pending) when pending.isEmpty => Center(
          child: Padding(
            padding: const EdgeInsets.all(H.s5),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('☕', style: TextStyle(fontSize: 44)),
                const SizedBox(height: H.s3),
                Text('Queue is clear', style: text.titleLarge),
                const SizedBox(height: H.s2),
                Text(
                  'Every profile has a verdict. New submissions land '
                  'here the moment they are saved.',
                  textAlign: TextAlign.center,
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
        ),
        AsyncData(value: final pending) => ListView.separated(
          padding: const EdgeInsets.all(H.s4),
          itemCount: pending.length,
          separatorBuilder: (_, _) => const SizedBox(height: H.s3),
          itemBuilder: (context, i) => _ReviewCard(
            // Keyed by uid so a verdict collapsing the list doesn't
            // hand one profile's photo state to the next.
            key: ValueKey(pending[i].uid),
            profile: pending[i],
          ),
        ),
        AsyncError() => Center(
          child: Text('Queue failed to load.', style: text.bodyMedium),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _ReviewCard extends ConsumerStatefulWidget {
  const _ReviewCard({super.key, required this.profile});
  final DatingProfile profile;

  @override
  ConsumerState<_ReviewCard> createState() => _ReviewCardState();
}

class _ReviewCardState extends ConsumerState<_ReviewCard> {
  List<PhotoItem>? _photos;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    AdminRepo.photosOf(widget.profile.uid)
        .then((photos) {
          if (mounted) setState(() => _photos = photos);
        })
        .catchError((_) {});
  }

  Future<void> _verdict(String status) async {
    setState(() => _busy = true);
    try {
      await AdminRepo.setProfileStatus(widget.profile.uid, status);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              status == 'LIVE'
                  ? '${widget.profile.name} is live.'
                  : '${widget.profile.name} was declined.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Verdict did not save — try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final text = Theme.of(context).textTheme;
    final photos = _photos ?? const <PhotoItem>[];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(H.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${p.name}, ${p.age}', style: text.titleLarge),
            const SizedBox(height: 2),
            Text(
              '${p.gender} seeking ${p.seeking.join('/')} · '
              '${DatingProfile.intentions[p.intention] ?? p.intention} · '
              'cell ${p.cell}',
              style: text.bodySmall,
            ),
            if (p.work?.isNotEmpty == true || p.education?.isNotEmpty == true)
              Text(
                [
                  p.work,
                  p.education,
                ].where((s) => s?.isNotEmpty == true).join(' · '),
                style: text.bodySmall,
              ),
            if (p.bio.isNotEmpty) ...[
              const SizedBox(height: H.s2),
              Text(p.bio, style: text.bodyMedium),
            ],
            for (final prompt in p.prompts) ...[
              const SizedBox(height: H.s2),
              Text(
                prompt['q'] ?? '',
                style: text.labelSmall?.copyWith(color: H.wine),
              ),
              Text(prompt['a'] ?? '', style: text.bodyMedium),
            ],
            if (p.interests.isNotEmpty) ...[
              const SizedBox(height: H.s2),
              Text(p.interests.join(' · '), style: text.bodySmall),
            ],
            if (photos.isNotEmpty) ...[
              const SizedBox(height: H.s3),
              SizedBox(
                height: 96,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: photos.length,
                  separatorBuilder: (_, _) => const SizedBox(width: H.s2),
                  itemBuilder: (context, i) =>
                      _PhotoVerdict(uid: p.uid, photo: photos[i]),
                ),
              ),
            ],
            const SizedBox(height: H.s3),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                      minimumSize: const Size.fromHeight(44),
                    ),
                    onPressed: _busy ? null : () => _verdict('REJECTED'),
                    child: const Text('Decline'),
                  ),
                ),
                const SizedBox(width: H.s2),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                    ),
                    onPressed: _busy ? null : () => _verdict('LIVE'),
                    child: const Text('Approve'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One photo thumbnail with its moderation state and flip buttons.
class _PhotoVerdict extends StatefulWidget {
  const _PhotoVerdict({required this.uid, required this.photo});
  final String uid;
  final PhotoItem photo;

  @override
  State<_PhotoVerdict> createState() => _PhotoVerdictState();
}

class _PhotoVerdictState extends State<_PhotoVerdict> {
  late String _status = widget.photo.status;

  Future<void> _set(String status) async {
    try {
      await AdminRepo.setPhotoStatus(widget.uid, widget.photo.id, status);
      if (mounted) setState(() => _status = status);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: HumblePhoto(path: widget.photo.path, fallbackName: '?'),
          ),
          Positioned(
            left: 4,
            top: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: switch (_status) {
                  'LIVE' => H.sage,
                  'REJECTED' => Theme.of(context).colorScheme.error,
                  _ => Colors.black54,
                },
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                _status,
                style: const TextStyle(color: Colors.white, fontSize: 9),
              ),
            ),
          ),
          Positioned(
            right: 2,
            bottom: 2,
            child: Row(
              children: [
                if (_status != 'REJECTED')
                  IconButton(
                    tooltip: 'Reject photo',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.close,
                      color: Colors.white,
                      size: 16,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black45,
                    ),
                    onPressed: () => _set('REJECTED'),
                  ),
                if (_status != 'LIVE')
                  IconButton(
                    tooltip: 'Approve photo',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.check,
                      color: Colors.white,
                      size: 16,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black45,
                    ),
                    onPressed: () => _set('LIVE'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
