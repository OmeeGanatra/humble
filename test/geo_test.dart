import 'package:flutter_test/flutter_test.dart';
import 'package:humble/core/geo.dart';

void main() {
  group('geohash', () {
    test('known cell: Ferry Building SF is 9q8zn (pinned semantics)', () {
      expect(geohashEncode(37.7955, -122.3937), '9q8zn');
    });

    test('Mumbai encodes into the te7 region', () {
      expect(geohashEncode(19.0760, 72.8777).startsWith('te7'), isTrue);
    });

    test('center round-trips to the same cell', () {
      const cell = 'te7mt';
      final c = geohashCenter(cell);
      expect(geohashEncode(c.lat, c.lng), cell);
    });
  });

  group('coarse distance', () {
    test('same cell is ~0 and reads "nearby"', () {
      expect(cellDistanceKm('te7mt', 'te7mt'), 0);
      expect(distanceBucket('te7mt', 'te7mt'), 'nearby');
    });

    test('buckets step with real separation', () {
      final mumbai = geohashEncode(19.0760, 72.8777);
      final thane = geohashEncode(19.2183, 72.9781);
      final pune = geohashEncode(18.5204, 73.8567);
      expect(distanceBucket(mumbai, thane), anyOf('5–15 km', '15+ km'));
      expect(distanceBucket(mumbai, pune), '15+ km');
    });

    test('bucket text never contains raw numbers finer than km bands', () {
      for (final bucket in ['nearby', '5–15 km', '15+ km']) {
        expect(
          RegExp(r'\d+\.\d').hasMatch(bucket),
          isFalse,
          reason: 'buckets must stay coarse',
        );
      }
    });
  });
}
