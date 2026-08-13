import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/photo.dart';
import '../../core/theme.dart';
import '../../data/repos.dart';
import '../safety/safety_sheets.dart';

/// Match chat: text only, live via snapshots. The seeded system line
/// explains the mutual-rejection premise so nobody has to open with "hey."
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.matchId});
  final String matchId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  bool _sending = false;
  DateTime _lastSend = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send(HumbleMatch match) async {
    final body = _input.text.trim();
    if (body.isEmpty || _sending) return;
    // Client-side throttle (2s) — the humane pace; server hard limits are
    // a Functions-phase upgrade, documented in STACK.md.
    if (DateTime.now().difference(_lastSend).inMilliseconds < 2000) return;
    setState(() => _sending = true);
    try {
      await MatchRepo.send(match, body);
      _lastSend = DateTime.now();
      _input.clear();
    } on FirebaseException {
      // Rules refused it — expired without a first move, closed under us,
      // or a block landed. Say so instead of eating the message silently.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Message not sent — this match may have expired '
              'or closed.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .doc('matches/${widget.matchId}')
          .snapshots(),
      builder: (context, snap) {
        final match = snap.data?.exists == true
            ? HumbleMatch.fromDoc(snap.data!.id, snap.data!.data()!)
            : null;
        final messages =
            ref.watch(messagesProvider(widget.matchId)).valueOrNull ?? [];

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: match == null
                ? const Text('…')
                : Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 34,
                          height: 34,
                          child: HumblePhoto(
                            path: match.otherPhoto,
                            fallbackName: match.otherName,
                          ),
                        ),
                      ),
                      const SizedBox(width: H.s2),
                      Text(match.otherName),
                    ],
                  ),
            actions: [
              if (match != null)
                PopupMenuButton<String>(
                  onSelected: (choice) async {
                    switch (choice) {
                      case 'safety':
                        showSafetySheet(
                          context,
                          match.otherUid,
                          match.otherName,
                          chatContext: [
                            for (final m in messages.take(10))
                              '${m.senderId == myUid ? 'me' : 'them'}: ${m.text}',
                          ],
                        );
                      case 'leave':
                        final sure = await showDialog<bool>(
                          context: context,
                          builder: (d) => AlertDialog(
                            title: const Text('Leave this match?'),
                            content: const Text(
                                'The chat closes for both of you and you '
                                'will not match again.'),
                            actions: [
                              TextButton(
                                  onPressed: () =>
                                      Navigator.of(d).pop(false),
                                  child: const Text('Stay')),
                              FilledButton(
                                  onPressed: () =>
                                      Navigator.of(d).pop(true),
                                  child: const Text('Leave')),
                            ],
                          ),
                        );
                        if (sure == true) {
                          await MatchRepo.close(match);
                          if (context.mounted) {
                            Navigator.of(context).pop();
                          }
                        }
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                        value: 'safety', child: Text('Block or report')),
                    PopupMenuItem(value: 'leave', child: Text('Leave match')),
                  ],
                ),
            ],
          ),
          body: match == null
              ? const Center(child: CircularProgressIndicator())
              : !match.open
                  ? Center(
                      child: Text('This match has ended.',
                          style: text.bodyMedium),
                    )
                  : Column(
                      children: [
                        Expanded(
                          child: ListView(
                            reverse: true,
                            padding: const EdgeInsets.all(H.s3),
                            children: [
                              for (final m in messages)
                                _Bubble(
                                  text: m.text,
                                  mine: m.senderId == myUid,
                                ),
                              _SystemLine(match: match),
                            ],
                          ),
                        ),
                        SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                                H.s3, 0, H.s3, H.s2),
                            child: Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _input,
                                    minLines: 1,
                                    maxLines: 4,
                                    maxLength: 1000,
                                    textCapitalization:
                                        TextCapitalization.sentences,
                                    decoration: const InputDecoration(
                                      hintText: 'Say something true',
                                      counterText: '',
                                    ),
                                    onSubmitted: (_) => _send(match),
                                  ),
                                ),
                                const SizedBox(width: H.s2),
                                IconButton.filled(
                                  style: IconButton.styleFrom(
                                      backgroundColor: H.wine),
                                  onPressed:
                                      _sending ? null : () => _send(match),
                                  icon: const Icon(Icons.arrow_upward),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
        );
      },
    );
  }
}

class _SystemLine extends StatelessWidget {
  const _SystemLine({required this.match});
  final HumbleMatch match;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: H.s3),
      child: Container(
        padding: const EdgeInsets.all(H.s3),
        decoration: BoxDecoration(
          color: H.blush.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          'You both swiped left. On this app, that means something. '
          'Obvious first question: what made you pass?',
          style: text.bodySmall?.copyWith(height: 1.4),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.text, required this.mine});
  final String text;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding:
            const EdgeInsets.symmetric(horizontal: H.s3, vertical: H.s2),
        constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.75),
        decoration: BoxDecoration(
          color: mine ? H.wine : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 4),
            bottomRight: Radius.circular(mine ? 4 : 18),
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: mine ? Colors.white : scheme.onSurface,
            fontSize: 15,
            height: 1.35,
          ),
        ),
      ),
    );
  }
}
