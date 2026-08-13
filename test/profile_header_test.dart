import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:humble/core/theme.dart';
import 'package:humble/data/repos.dart';
import 'package:humble/features/profile/settings_screen.dart';

DatingProfile _profile({String status = 'PENDING'}) => DatingProfile(
  uid: 'u1',
  name: 'Omee',
  age: 36,
  gender: 'NB',
  seeking: const ['W'],
  bio: '',
  prompts: const [],
  interests: const [],
  intention: 'FIGURING_OUT',
  cell: 'te7mt',
  radiusKm: 25,
  hideDistance: false,
  active: true,
  status: status,
);

void main() {
  // The app theme gives buttons `minimumSize: Size.fromHeight(n)`, which is
  // Size(double.infinity, n) — an infinite minimum WIDTH. That is what makes
  // the full-width primary buttons full width, but inside a Row it lets the
  // button claim every pixel and squeeze its siblings to nothing.
  testWidgets('the name keeps real width beside the Edit button', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: humbleTheme(Brightness.light),
        home: Scaffold(body: ProfileHeader(profile: _profile())),
      ),
    );

    final name = find.text('Omee, 36');
    expect(name, findsOneWidget);
    final width = tester.getSize(name).width;
    expect(
      width,
      greaterThan(120),
      reason:
          'the name rendered only ${width.toStringAsFixed(1)}px wide — the Row '
          'is collapsing it, which wraps the text one character per line',
    );
    expect(find.text('Edit'), findsOneWidget);
  });

  testWidgets('review status is surfaced to the owner', (tester) async {
    for (final (status, label) in const [
      ('PENDING', 'In review'),
      ('LIVE', 'Live — visible in decks'),
      ('REJECTED', 'Not approved — edit to resubmit'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: humbleTheme(Brightness.light),
          home: Scaffold(body: ProfileHeader(profile: _profile(status: status))),
        ),
      );
      expect(find.text(label), findsOneWidget, reason: 'for status $status');
    }
  });
}
