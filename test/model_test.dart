import 'package:flutter_test/flutter_test.dart';

void main() {
  group('pair ids', () {
    test('deterministic regardless of who swipes last', () {
      String pairOf(String a, String b) => ([a, b]..sort()).join('_');
      expect(pairOf('zoe', 'arjun'), pairOf('arjun', 'zoe'));
      expect(pairOf('zoe', 'arjun'), 'arjun_zoe');
    });
  });

  group('swipe day key', () {
    test('UTC date key is stable within a day', () {
      final key = DateTime.utc(
        2026,
        8,
        13,
        23,
        59,
      ).toIso8601String().substring(0, 10);
      expect(key, '2026-08-13');
    });
  });
}
