import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/photo.dart';
import '../../core/theme.dart';
import '../../data/repos.dart';

class MatchesScreen extends ConsumerWidget {
  const MatchesScreen({super.key});

  String _clock(HumbleMatch m) {
    if (m.firstMoveAt != null) return '';
    final left = m.expiresAt.difference(DateTime.now());
    if (left.isNegative) return 'expired';
    if (left.inHours >= 1) return '${left.inHours}h to say hello';
    return '${left.inMinutes}m to say hello';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final matches = ref.watch(matchesProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Matches')),
      body: switch (matches) {
        AsyncData(value: final all) => () {
            final open = all.where((m) => m.open).toList();
            if (open.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(H.s5),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('🫖', style: TextStyle(fontSize: 44)),
                      const SizedBox(height: H.s3),
                      Text('No matches yet', style: text.titleLarge),
                      const SizedBox(height: H.s2),
                      Text(
                        'Somewhere out there is a person who will '
                        'reject you correctly.',
                        textAlign: TextAlign.center,
                        style: text.bodyMedium,
                      ),
                    ],
                  ),
                ),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(H.s4),
              itemCount: open.length,
              separatorBuilder: (_, _) => const SizedBox(height: H.s2),
              itemBuilder: (context, i) {
                final m = open[i];
                final clock = _clock(m);
                final dead = m.expired;
                return Card(
                  child: ListTile(
                    onTap:
                        dead ? null : () => context.push('/chat/${m.id}'),
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(
                        width: 52,
                        height: 52,
                        child: HumblePhoto(
                          path: m.otherPhoto,
                          fallbackName: m.otherName,
                        ),
                      ),
                    ),
                    title: Text(m.otherName, style: text.titleMedium),
                    subtitle: Text(
                      dead
                          ? 'Expired — nobody said hello in time'
                          : clock.isEmpty
                              ? 'Conversation open'
                              : clock,
                      style: text.bodySmall?.copyWith(
                        color: dead
                            ? null
                            : clock.isEmpty
                                ? H.sage
                                : H.wine,
                      ),
                    ),
                    trailing: dead
                        ? IconButton(
                            tooltip: 'Remove',
                            icon: const Icon(Icons.close),
                            onPressed: () => MatchRepo.close(m),
                          )
                        : const Icon(Icons.chevron_right),
                  ),
                );
              },
            );
          }(),
        AsyncError() =>
          Center(child: Text('Could not load matches', style: text.bodyMedium)),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}
