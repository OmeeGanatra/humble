import 'package:flutter/material.dart';

import '../data/repos.dart';
import 'theme.dart';

/// Renders a Storage photo by path, memoizing download URLs for the
/// session. Falls back to a warm monogram tile — the photoless app must
/// still feel finished.
class HumblePhoto extends StatelessWidget {
  const HumblePhoto({
    super.key,
    this.path,
    this.fallbackName = '?',
    this.fit = BoxFit.cover,
  });

  final String? path;
  final String fallbackName;
  final BoxFit fit;

  static final _urls = <String, Future<String>>{};

  @override
  Widget build(BuildContext context) {
    final p = path;
    if (p == null) return _Monogram(name: fallbackName);
    return FutureBuilder<String>(
      future: _urls.putIfAbsent(p, () => PhotoRepo.url(p)),
      builder: (context, snap) {
        if (snap.hasError) return _Monogram(name: fallbackName);
        if (!snap.hasData) {
          return const ColoredBox(
            color: H.sand,
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        return Image.network(
          snap.data!,
          fit: fit,
          errorBuilder: (_, _, _) => _Monogram(name: fallbackName),
        );
      },
    );
  }
}

class _Monogram extends StatelessWidget {
  const _Monogram({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    final letter = name.isEmpty ? '?' : name[0].toUpperCase();
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [H.accentSoft, H.sand],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: const TextStyle(
          fontFamily: 'Georgia',
          fontSize: 64,
          fontWeight: FontWeight.w700,
          color: H.accentDeep,
        ),
      ),
    );
  }
}
