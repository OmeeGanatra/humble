import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/photo.dart';
import '../../core/theme.dart';
import '../../data/repos.dart';
import '../safety/safety_sheets.dart';

/// The deck. Left = pass, right = interested — and the twist the app is
/// named for: two passes make a match.
class DeckScreen extends ConsumerStatefulWidget {
  const DeckScreen({super.key});

  @override
  ConsumerState<DeckScreen> createState() => _DeckScreenState();
}

class _DeckScreenState extends ConsumerState<DeckScreen> {
  Offset _drag = Offset.zero;
  bool _dragging = false;
  bool _busy = false;

  Future<void> _swipe(DeckCard card, {required bool left}) async {
    final mine = ref.read(myProfileProvider).valueOrNull;
    if (mine == null || _busy) return;
    setState(() => _busy = true);
    final SwipeOutcome outcome;
    try {
      outcome = await SwipeRepo.swipe(mine, card, left: left);
    } catch (_) {
      // Network or anything unexpected: snap the card back and let the
      // person try again — a failed swipe must never freeze the deck.
      if (!mounted) return;
      setState(() {
        _busy = false;
        _drag = Offset.zero;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("That swipe didn't go through — try again."),
        ),
      );
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _drag = Offset.zero;
    });
    switch (outcome) {
      case SwipeLimited():
        _showLimitSheet();
      case SwipeDenied():
        // They blocked me, or the profile is gone. Nothing was written;
        // hide the card for this session and move on quietly.
        ref
            .read(deckHiddenProvider.notifier)
            .update((s) => {...s, card.profile.uid});
        ref.invalidate(deckProvider);
      case SwipeMatched(:final match):
        HapticFeedback.heavyImpact();
        await _celebrate(match);
        ref.invalidate(deckProvider);
        ref.invalidate(swipesTodayProvider);
      case SwipeDone():
        ref.invalidate(deckProvider);
        ref.invalidate(swipesTodayProvider);
    }
  }

  void _showLimitSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => Padding(
        padding: const EdgeInsets.all(H.s5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "That's 50 for today",
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: H.s2),
            const Text(
              'The daily limit keeps Humble a place people browse with '
              'intention, and keeps moderation humane. Your deck refreshes '
              'tomorrow.',
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _celebrate(HumbleMatch match) => showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      child: Padding(
        padding: const EdgeInsets.all(H.s5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🥂', style: TextStyle(fontSize: 52)),
            const SizedBox(height: H.s3),
            Text(
              'You both said no',
              style: Theme.of(context).textTheme.headlineMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: H.s2),
            Text(
              'You passed on ${match.otherName}. ${match.otherName} '
              'passed on you. By the sacred rules of Humble, you two '
              'now have something to talk about.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: H.s4),
            FilledButton(
              onPressed: () {
                Navigator.of(context).pop();
                context.push('/chat/${match.id}');
              },
              child: const Text('Say hello, reluctantly'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Keep swiping'),
            ),
          ],
        ),
      ),
    ),
  );

  /// Shown instead of the deck while the person's own card awaits (or
  /// failed) review — rules would refuse their swipes anyway.
  Widget _reviewGate(String status, TextTheme text) {
    final rejected = status == 'REJECTED';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(H.s5),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(rejected ? '🖊️' : '⏳', style: const TextStyle(fontSize: 44)),
            const SizedBox(height: H.s3),
            Text(
              rejected
                  ? "Your profile wasn't approved"
                  : 'A human is checking your profile',
              style: text.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: H.s2),
            Text(
              rejected
                  ? 'Edit it in You → Edit profile and it will go straight '
                        'back into review.'
                  : 'Every profile on Humble is reviewed before anyone can '
                        'see it. You\'ll appear in decks — and can start '
                        'passing on people — once you\'re approved.',
              textAlign: TextAlign.center,
              style: text.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final deck = ref.watch(deckProvider);
    final mineAsync = ref.watch(myProfileProvider);
    final mine = mineAsync.valueOrNull;
    final text = Theme.of(context).textTheme;

    // Quietly count down the last stretch of the daily limit, so the wall
    // announces itself before anyone hits it.
    final swipesToday = ref.watch(swipesTodayProvider).valueOrNull ?? 0;
    final remaining = swipeDailyLimit - swipesToday;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Humble'),
        actions: [
          if (remaining <= 10 && remaining > 0)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: H.s2),
                child: Text(
                  '$remaining left today',
                  style: text.bodySmall?.copyWith(color: H.accent),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Refresh deck',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(deckProvider),
          ),
        ],
      ),
      // Wait for the profile before choosing a body: rendering the deck's
      // empty state while the review gate is still unknown misdirects
      // pending users toward a radius fix.
      body: mine == null && mineAsync.isLoading
          ? const Center(child: CircularProgressIndicator())
          : mine != null && !mine.live
          ? _reviewGate(mine.status, text)
          : switch (deck) {
              AsyncData(value: final cards) when cards.isEmpty => Center(
                child: Padding(
                  padding: const EdgeInsets.all(H.s5),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('🍃', style: TextStyle(fontSize: 44)),
                      const SizedBox(height: H.s3),
                      Text('Nobody new nearby', style: text.titleLarge),
                      const SizedBox(height: H.s2),
                      Text(
                        'Widen your radius in You → Edit profile, or come back '
                        'later. Good things, small batches.',
                        textAlign: TextAlign.center,
                        style: text.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
              AsyncData(value: final cards) => _cardStack(cards),
              AsyncError() => Center(
                child: Text(
                  'Deck failed to load — pull refresh.',
                  style: text.bodyMedium,
                ),
              ),
              _ => const Center(child: CircularProgressIndicator()),
            },
    );
  }

  Widget _cardStack(List<DeckCard> cards) {
    final card = cards.first;
    final tilt = (_drag.dx / 900).clamp(-0.25, 0.25);
    final passOpacity = (-_drag.dx / 120).clamp(0.0, 1.0);
    final likeOpacity = (_drag.dx / 120).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(H.s4, H.s2, H.s4, H.s4),
      child: Stack(
        children: [
          if (cards.length > 1)
            Positioned.fill(
              child: Transform.scale(
                scale: 0.96,
                child: _Card(card: cards[1], dimmed: true),
              ),
            ),
          Positioned.fill(
            child: GestureDetector(
              onPanStart: (_) => setState(() => _dragging = true),
              onPanUpdate: (d) => setState(() => _drag += d.delta),
              onPanEnd: (_) {
                setState(() => _dragging = false);
                if (_drag.dx.abs() > 110) {
                  final left = _drag.dx < 0;
                  setState(
                    () =>
                        _drag = Offset(left ? -560 : 560, _drag.dy * 1.4 - 40),
                  );
                  Future.delayed(
                    const Duration(milliseconds: 230),
                    () => _swipe(card, left: left),
                  );
                } else {
                  setState(() => _drag = Offset.zero);
                }
              },
              child: AnimatedContainer(
                key: ValueKey('card-${card.profile.uid}'),
                duration: _dragging
                    ? Duration.zero
                    : const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                transformAlignment: Alignment.center,
                transform: Matrix4.identity()
                  ..translateByDouble(_drag.dx, _drag.dy, 0, 1)
                  ..rotateZ(tilt),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Card(card: card),
                    Positioned(
                      top: 28,
                      left: 22,
                      child: Opacity(
                        opacity: passOpacity,
                        child: const _Stamp(
                          label: 'PASS',
                          color: H.accent,
                          angle: -0.15,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 28,
                      right: 22,
                      child: Opacity(
                        opacity: likeOpacity,
                        child: const _Stamp(
                          label: 'INTERESTED',
                          color: H.sage,
                          angle: 0.15,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stamp extends StatelessWidget {
  const _Stamp({required this.label, required this.color, required this.angle});
  final String label;
  final Color color;
  final double angle;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: angle,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          border: Border.all(color: color, width: 3),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 24,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
          ),
        ),
      ),
    );
  }
}

class _Card extends ConsumerStatefulWidget {
  const _Card({required this.card, this.dimmed = false});
  final DeckCard card;
  final bool dimmed;

  @override
  ConsumerState<_Card> createState() => _CardState();
}

class _CardState extends ConsumerState<_Card> {
  List<PhotoItem>? _photos;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    PhotoRepo.liveOf(widget.card.profile.uid)
        .then((photos) {
          if (mounted) setState(() => _photos = photos);
        })
        .catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.card.profile;
    final text = Theme.of(context).textTheme;
    final photos = _photos ?? const <PhotoItem>[];

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Opacity(
        opacity: widget.dimmed ? 0.5 : 1,
        child: ListView(
          physics: widget.dimmed
              ? const NeverScrollableScrollPhysics()
              : const BouncingScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            AspectRatio(
              aspectRatio: 4 / 5,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (photos.isEmpty)
                    HumblePhoto(path: null, fallbackName: p.name)
                  else
                    PageView(
                      onPageChanged: (i) => setState(() => _page = i),
                      children: [
                        for (final photo in photos)
                          HumblePhoto(path: photo.path, fallbackName: p.name),
                      ],
                    ),
                  if (photos.length > 1)
                    Positioned(
                      top: 10,
                      left: 12,
                      right: 12,
                      child: Row(
                        children: [
                          for (var i = 0; i < photos.length; i++)
                            Expanded(
                              child: Container(
                                height: 3,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: i == _page
                                      ? Colors.white
                                      : Colors.white38,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  Positioned(
                    right: 8,
                    top: 24,
                    child: IconButton(
                      icon: const Icon(
                        Icons.flag_outlined,
                        color: Colors.white,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black26,
                      ),
                      onPressed: () => showSafetySheet(context, p.uid, p.name),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(H.s4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Flexible(
                        child: Text(
                          '${p.name}, ${p.age}',
                          style: text.headlineMedium,
                        ),
                      ),
                      if (p.verified) ...[
                        const SizedBox(width: 6),
                        const Padding(
                          padding: EdgeInsets.only(bottom: 6),
                          child: Tooltip(
                            message:
                                'A reviewer matched a posed selfie to '
                                'these photos',
                            child: Icon(
                              Icons.verified,
                              size: 20,
                              color: H.accent,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: H.s2),
                      if (!p.hideDistance)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '📍 ${widget.card.bucket}',
                            style: text.bodySmall,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DatingProfile.intentions[p.intention] ?? '',
                    style: text.bodySmall?.copyWith(color: H.accent),
                  ),
                  if (p.work?.isNotEmpty == true ||
                      p.education?.isNotEmpty == true) ...[
                    const SizedBox(height: H.s2),
                    Text(
                      [
                        p.work,
                        p.education,
                      ].where((s) => s?.isNotEmpty == true).join(' · '),
                      style: text.bodySmall,
                    ),
                  ],
                  if (p.bio.isNotEmpty) ...[
                    const SizedBox(height: H.s3),
                    Text(p.bio, style: text.bodyLarge),
                  ],
                  if (p.interests.isNotEmpty) ...[
                    const SizedBox(height: H.s3),
                    Wrap(
                      spacing: H.s1,
                      runSpacing: H.s1,
                      children: [
                        for (final tag in p.interests)
                          Chip(
                            label: Text(tag),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                  ],
                  for (final prompt in p.prompts) ...[
                    const SizedBox(height: H.s3),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(H.s3),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: H.accent.withValues(alpha: 0.25),
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            prompt['q']!,
                            style: text.labelSmall?.copyWith(color: H.accent),
                          ),
                          const SizedBox(height: 4),
                          Text(prompt['a']!, style: text.bodyLarge),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: H.s4),
                  Center(
                    child: Text(
                      'left is pass · right is interested\n'
                      'two passes make a match — that\'s the game',
                      textAlign: TextAlign.center,
                      style: text.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
