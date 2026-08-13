/// Geohash encoding — the only location primitive Humble has. Profiles
/// carry a 5-character cell (~4.9 x 4.9 km); precise coordinates never
/// leave the device. Port of beep's pinned implementation (strict `>` at
/// bisection midpoints).
library;

import 'dart:math' as math;

const _base32 = '0123456789bcdefghjkmnpqrstuvwxyz';

String geohashEncode(double lat, double lng, {int precision = 5}) {
  var latLo = -90.0, latHi = 90.0, lngLo = -180.0, lngHi = 180.0;
  var hash = StringBuffer();
  var even = true;
  var bit = 0;
  var ch = 0;
  while (hash.length < precision) {
    if (even) {
      final mid = (lngLo + lngHi) / 2;
      if (lng > mid) {
        ch = (ch << 1) + 1;
        lngLo = mid;
      } else {
        ch = ch << 1;
        lngHi = mid;
      }
    } else {
      final mid = (latLo + latHi) / 2;
      if (lat > mid) {
        ch = (ch << 1) + 1;
        latLo = mid;
      } else {
        ch = ch << 1;
        latHi = mid;
      }
    }
    even = !even;
    if (++bit == 5) {
      hash.write(_base32[ch]);
      bit = 0;
      ch = 0;
    }
  }
  return hash.toString();
}

({double lat, double lng}) geohashCenter(String hash) {
  var latLo = -90.0, latHi = 90.0, lngLo = -180.0, lngHi = 180.0;
  var even = true;
  for (final c in hash.split('')) {
    final cd = _base32.indexOf(c);
    for (var mask = 16; mask > 0; mask >>= 1) {
      if (even) {
        final mid = (lngLo + lngHi) / 2;
        if (cd & mask != 0) {
          lngLo = mid;
        } else {
          lngHi = mid;
        }
      } else {
        final mid = (latLo + latHi) / 2;
        if (cd & mask != 0) {
          latLo = mid;
        } else {
          latHi = mid;
        }
      }
      even = !even;
    }
  }
  return (lat: (latLo + latHi) / 2, lng: (lngLo + lngHi) / 2);
}

/// Great-circle distance between two cell CENTERS — deliberately coarse.
/// This feeds the frozen distance bucket; it can never be more precise
/// than the ~5 km cells themselves.
double cellDistanceKm(String a, String b) {
  final ca = geohashCenter(a), cb = geohashCenter(b);
  const r = 6371.0;
  final dLat = (cb.lat - ca.lat) * math.pi / 180;
  final dLng = (cb.lng - ca.lng) * math.pi / 180;
  final h =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(ca.lat * math.pi / 180) *
          math.cos(cb.lat * math.pi / 180) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return 2 * r * math.asin(math.sqrt(h));
}

/// The bucket shown on cards. Frozen at deck build; coarse by construction.
String distanceBucket(String myCell, String theirCell) {
  final km = cellDistanceKm(myCell, theirCell);
  if (km < 5) return 'nearby';
  if (km < 15) return '5–15 km';
  return '15+ km';
}
