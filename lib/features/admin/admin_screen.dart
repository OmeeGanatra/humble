import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/photo.dart';
import '../../core/push.dart';
import '../../core/theme.dart';
import '../../data/repos.dart';

/// The whole app, for an admin account: this screen and nothing else.
/// Staff have no dating profile, no consent record, no deck, no matches —
/// firestore.rules refuses an admin uid from ever creating either of the
/// docs those would need, and the router sends an admin here regardless
/// of what URL it was asked to open. Reachable only by uids with an
/// admins/{uid} doc — granted from the console or tool/grant_admin.sh,
/// never from a client.
class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingCount =
        ref.watch(reviewQueueProvider).valueOrNull?.length ?? 0;
    final reportCount = ref.watch(reportQueueProvider).valueOrNull?.length ?? 0;

    final verifyCount = ref.watch(verifyQueueProvider).valueOrNull?.length ?? 0;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Humble Admin'),
          actions: [
            IconButton(
              tooltip: 'Sign out',
              icon: const Icon(Icons.logout),
              onPressed: () async {
                await PushRepo.unregister();
                await FirebaseAuth.instance.signOut();
              },
            ),
          ],
          bottom: TabBar(
            labelColor: H.accent,
            indicatorColor: H.accent,
            isScrollable: true,
            tabs: [
              Tab(
                text: pendingCount == 0
                    ? 'Profiles'
                    : 'Profiles ($pendingCount)',
              ),
              Tab(
                text: reportCount == 0 ? 'Reports' : 'Reports ($reportCount)',
              ),
              Tab(
                text: verifyCount == 0 ? 'Identity' : 'Identity ($verifyCount)',
              ),
            ],
          ),
        ),
        body: const TabBarView(
          children: [_ProfileQueue(), _ReportQueue(), _VerifyQueue()],
        ),
      ),
    );
  }
}

class _ProfileQueue extends ConsumerWidget {
  const _ProfileQueue();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(reviewQueueProvider);
    final text = Theme.of(context).textTheme;

    return switch (queue) {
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
    };
  }
}

/// The safety queue. Every open complaint, oldest first, with the clock
/// Humble publishes in Settings and the privacy policy shown against it.
class _ReportQueue extends ConsumerWidget {
  const _ReportQueue();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(reportQueueProvider);
    final text = Theme.of(context).textTheme;

    return switch (queue) {
      AsyncData(value: final reports) when reports.isEmpty => Center(
        child: Padding(
          padding: const EdgeInsets.all(H.s5),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('🕊️', style: TextStyle(fontSize: 44)),
              const SizedBox(height: H.s3),
              Text('Nothing to answer for', style: text.titleLarge),
              const SizedBox(height: H.s2),
              Text(
                'No open reports. New ones arrive here immediately, with '
                '24 hours to acknowledge and 15 days to resolve.',
                textAlign: TextAlign.center,
                style: text.bodyMedium,
              ),
            ],
          ),
        ),
      ),
      AsyncData(value: final reports) => ListView.separated(
        padding: const EdgeInsets.all(H.s4),
        itemCount: reports.length,
        separatorBuilder: (_, _) => const SizedBox(height: H.s3),
        itemBuilder: (context, i) =>
            _ReportCard(key: ValueKey(reports[i].id), report: reports[i]),
      ),
      AsyncError() => Center(
        child: Text('Reports failed to load.', style: text.bodyMedium),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }
}

/// Identity checks: the posed selfie beside the gallery it claims to be.
class _VerifyQueue extends ConsumerWidget {
  const _VerifyQueue();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(verifyQueueProvider);
    final text = Theme.of(context).textTheme;

    return switch (queue) {
      AsyncData(value: final pending) when pending.isEmpty => Center(
        child: Padding(
          padding: const EdgeInsets.all(H.s5),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('🪞', style: TextStyle(fontSize: 44)),
              const SizedBox(height: H.s3),
              Text('Nobody waiting', style: text.titleLarge),
              const SizedBox(height: H.s2),
              Text(
                'Verification selfies land here. Approve only if the pose '
                'matches what was asked and the face matches the gallery.',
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
        itemBuilder: (context, i) =>
            _VerifyCard(key: ValueKey(pending[i].uid), check: pending[i]),
      ),
      AsyncError() => Center(
        child: Text('Queue failed to load.', style: text.bodyMedium),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }
}

class _VerifyCard extends ConsumerStatefulWidget {
  const _VerifyCard({super.key, required this.check});
  final Verification check;

  @override
  ConsumerState<_VerifyCard> createState() => _VerifyCardState();
}

class _VerifyCardState extends ConsumerState<_VerifyCard> {
  List<PhotoItem>? _gallery;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    AdminRepo.photosOf(widget.check.uid)
        .then((p) {
          if (mounted) setState(() => _gallery = p);
        })
        .catchError((_) {});
  }

  Future<void> _decide(bool approved) async {
    setState(() => _busy = true);
    try {
      await AdminRepo.decideVerification(widget.check, approved: approved);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(approved ? 'Verified.' : 'Declined.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save — try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.check;
    final text = Theme.of(context).textTheme;
    final gallery = _gallery ?? const <PhotoItem>[];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(H.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pose asked for', style: text.labelSmall),
            Text(v.pose, style: text.titleMedium),
            const SizedBox(height: H.s3),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    Text('SELFIE', style: text.labelSmall),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 120,
                        height: 150,
                        child: HumblePhoto(path: v.path, fallbackName: '?'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: H.s3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('THEIR PHOTOS', style: text.labelSmall),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: 150,
                        child: gallery.isEmpty
                            ? Text(
                                'No photos to compare against — decline.',
                                style: text.bodySmall,
                              )
                            : ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: gallery.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: H.s2),
                                itemBuilder: (context, i) => ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: SizedBox(
                                    width: 120,
                                    child: HumblePhoto(
                                      path: gallery[i].path,
                                      fallbackName: '?',
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: H.s3),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                      minimumSize: const Size.fromHeight(44),
                    ),
                    onPressed: _busy ? null : () => _decide(false),
                    child: const Text('Decline'),
                  ),
                ),
                const SizedBox(width: H.s2),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                    ),
                    onPressed: _busy ? null : () => _decide(true),
                    child: const Text('Verify'),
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

class _ReportCard extends ConsumerStatefulWidget {
  const _ReportCard({super.key, required this.report});
  final SafetyReport report;

  @override
  ConsumerState<_ReportCard> createState() => _ReportCardState();
}

class _ReportCardState extends ConsumerState<_ReportCard> {
  bool _busy = false;

  String _due(Duration d, String label) {
    if (d.isNegative) return '$label OVERDUE';
    if (d.inHours >= 48) return '${d.inDays}d to $label';
    if (d.inHours >= 1) return '${d.inHours}h to $label';
    return '${d.inMinutes}m to $label';
  }

  Future<void> _set(String status) async {
    setState(() => _busy = true);
    try {
      await AdminRepo.setReportStatus(widget.report.id, status);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update — try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final clock = r.status == 'OPEN'
        ? _due(r.ackDue, 'acknowledge')
        : _due(r.resolveDue, 'resolve');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(H.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(r.reason, style: text.titleMedium)),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: r.ackOverdue ? scheme.error : H.accentSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    clock,
                    style: TextStyle(
                      fontSize: 11,
                      color: r.ackOverdue ? Colors.white : H.accentDeep,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text('reported ${r.reportedId}', style: text.bodySmall),
            Text('by ${r.reporterId}', style: text.bodySmall),
            if (r.detail.isNotEmpty) ...[
              const SizedBox(height: H.s2),
              Text(r.detail, style: text.bodyMedium),
            ],
            if (r.context.isNotEmpty) ...[
              const SizedBox(height: H.s3),
              Text('CONVERSATION', style: text.labelSmall),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(H.s3),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final line in r.context)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(line, style: text.bodySmall),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: H.s3),
            Row(
              children: [
                if (r.status == 'OPEN')
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                      ),
                      onPressed: _busy ? null : () => _set('ACKED'),
                      child: const Text('Acknowledge'),
                    ),
                  )
                else
                  Expanded(child: Text('Acknowledged', style: text.bodySmall)),
                const SizedBox(width: H.s2),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                    ),
                    onPressed: _busy ? null : () => _set('RESOLVED'),
                    child: const Text('Resolve'),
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
                style: text.labelSmall?.copyWith(color: H.accent),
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
