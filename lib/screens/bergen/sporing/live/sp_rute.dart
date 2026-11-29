import 'dart:math' as math;

/// Live tracking (v1.1 §9, §6.3): the order's route as the server sends it — `route.polyline`, a Google encoded
/// polyline (precision 5) — measured in metres along its length, so the motion model's `s` (metres from the route's
/// start, the same `s_m` the server's matcher writes) can be turned into a place and a direction on the map.
///
/// Pure Dart: no Flutter, no map plugin. Distances are great-circle (haversine), as the server measures them.
class SpRute {
  SpRute._(this.punkter, this._kum);

  /// Decodes `route.polyline`. An empty or broken string gives a route with no points ([lengde] 0).
  factory SpRute.fraPolyline(String? polyline) => SpRute.fraPunkter(dekodPolyline(polyline ?? ''));

  /// A route from points already decoded (lat, lng), e.g. the straight line store → door before a route exists.
  factory SpRute.fraPunkter(List<(double, double)> punkter) {
    final kum = <double>[0];
    for (var i = 1; i < punkter.length; i++) {
      kum.add(kum[i - 1] + meterMellom(punkter[i - 1], punkter[i]));
    }
    return SpRute._(List.unmodifiable(punkter), kum);
  }

  /// The points (lat, lng), start first.
  final List<(double, double)> punkter;
  final List<double> _kum;

  /// Metres from the start to each point.
  List<double> get kumulativ => List.unmodifiable(_kum);

  /// The route's whole length in metres.
  double get lengde => _kum.isEmpty ? 0 : _kum.last;

  bool get tom => punkter.length < 2;

  /// The point [s] metres from the start (clamped to the route). A route of one point answers that point; no points:
  /// null.
  (double, double)? punktVed(double s) {
    if (punkter.isEmpty) return null;
    if (punkter.length == 1) return punkter.first;
    final i = _segment(s);
    final a = punkter[i], b = punkter[i + 1];
    final l = _kum[i + 1] - _kum[i];
    final f = l <= 1e-9 ? 0.0 : ((s.clamp(0.0, lengde) - _kum[i]) / l).clamp(0.0, 1.0);
    return (a.$1 + (b.$1 - a.$1) * f, a.$2 + (b.$2 - a.$2) * f);
  }

  /// The route's direction at [s], in degrees clockwise from north (0 north, 90 east), from the segment that holds
  /// [s]. Null without a segment.
  double? retningVed(double s) {
    if (tom) return null;
    final i = _segment(s);
    return peiling(punkter[i], punkter[i + 1]);
  }

  /// Where along the route (metres) the point nearest to [p] lies — for keeping Ægil's place when a new route
  /// (`route.v + 1`) arrives (v1.1 §7, plan Step 12: «Ægil keeps his screen place»). Projected on a local flat plane
  /// per segment, which is exact enough over a city block.
  double naermesteS((double, double) p) {
    if (punkter.isEmpty) return 0;
    if (punkter.length == 1) return 0;
    var best = double.infinity;
    var bestS = 0.0;
    final kx = math.cos(p.$1 * math.pi / 180) * _mPerGrad;
    for (var i = 0; i < punkter.length - 1; i++) {
      final a = punkter[i], b = punkter[i + 1];
      final ax = (a.$2 - p.$2) * kx, ay = (a.$1 - p.$1) * _mPerGrad;
      final bx = (b.$2 - p.$2) * kx, by = (b.$1 - p.$1) * _mPerGrad;
      final dx = bx - ax, dy = by - ay;
      final l2 = dx * dx + dy * dy;
      final t = l2 <= 1e-12 ? 0.0 : (-(ax * dx + ay * dy) / l2).clamp(0.0, 1.0);
      final qx = ax + dx * t, qy = ay + dy * t;
      final d = qx * qx + qy * qy;
      if (d < best) {
        best = d;
        bestS = _kum[i] + (_kum[i + 1] - _kum[i]) * t;
      }
    }
    return bestS;
  }

  /// The part of the route between [fra] and [til] metres (both clamped), with the two cut points — for the split
  /// polylines (behind / ahead of Ægil, MSA §7.2).
  List<(double, double)> del(double fra, double til) {
    if (punkter.isEmpty) return const [];
    final a = fra.clamp(0.0, lengde), b = til.clamp(0.0, lengde);
    if (b <= a) return [punktVed(a)!];
    final ut = <(double, double)>[punktVed(a)!];
    for (var i = 0; i < punkter.length; i++) {
      if (_kum[i] > a && _kum[i] < b) ut.add(punkter[i]);
    }
    ut.add(punktVed(b)!);
    return ut;
  }

  int _segment(double s) {
    final x = s.clamp(0.0, lengde);
    var lo = 0, hi = _kum.length - 1;
    while (hi - lo > 1) {
      final m = (lo + hi) >> 1;
      if (_kum[m] <= x) {
        lo = m;
      } else {
        hi = m;
      }
    }
    return math.min(lo, punkter.length - 2);
  }

  static const double _jordR = 6371000;
  static const double _mPerGrad = _jordR * math.pi / 180;

  /// Great-circle distance in metres (haversine, the server's `CustomerTrackingReadModel::metresBetween`).
  static double meterMellom((double, double) a, (double, double) b) {
    final dLat = (b.$1 - a.$1) * math.pi / 180;
    final dLng = (b.$2 - a.$2) * math.pi / 180;
    final h = math.pow(math.sin(dLat / 2), 2) + math.cos(a.$1 * math.pi / 180) * math.cos(b.$1 * math.pi / 180) * math.pow(math.sin(dLng / 2), 2);
    return 2 * _jordR * math.asin(math.min(1.0, math.sqrt(h.toDouble())));
  }

  /// Initial bearing a → b in degrees clockwise from north, in [0, 360).
  static double peiling((double, double) a, (double, double) b) {
    final f1 = a.$1 * math.pi / 180, f2 = b.$1 * math.pi / 180, dl = (b.$2 - a.$2) * math.pi / 180;
    final y = math.sin(dl) * math.cos(f2);
    final x = math.cos(f1) * math.sin(f2) - math.sin(f1) * math.cos(f2) * math.cos(dl);
    return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
  }

  /// The point [m] metres from [a] towards [b] on the straight line (off route, v1.1 §7).
  static (double, double) langs((double, double) a, (double, double) b, double m) {
    final l = meterMellom(a, b);
    if (l <= 1e-9) return a;
    final f = (m / l).clamp(0.0, 1.0);
    return (a.$1 + (b.$1 - a.$1) * f, a.$2 + (b.$2 - a.$2) * f);
  }
}

/// Google's encoded polyline algorithm, precision 5 (what `BudRoutes` stores and the snapshot's `route.polyline`
/// carries). Stops at the first malformed character rather than throwing.
List<(double, double)> dekodPolyline(String s) {
  final ut = <(double, double)>[];
  var i = 0, lat = 0, lng = 0;
  int? les() {
    var shift = 0, result = 0;
    while (true) {
      if (i >= s.length) return null;
      final b = s.codeUnitAt(i++) - 63;
      if (b < 0) return null;
      result |= (b & 0x1f) << shift;
      shift += 5;
      if (b < 0x20) break;
    }
    return (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
  }

  while (i < s.length) {
    final dLat = les();
    if (dLat == null) break;
    final dLng = les();
    if (dLng == null) break;
    lat += dLat;
    lng += dLng;
    ut.add((lat / 1e5, lng / 1e5));
  }
  return ut;
}

/// The encoder (tests and the debug harness build routes with it).
String kodPolyline(List<(double, double)> punkter) {
  final sb = StringBuffer();
  var pLat = 0, pLng = 0;
  void skriv(int v) {
    var x = v < 0 ? ~(v << 1) : (v << 1);
    while (x >= 0x20) {
      sb.writeCharCode((0x20 | (x & 0x1f)) + 63);
      x >>= 5;
    }
    sb.writeCharCode(x + 63);
  }

  for (final p in punkter) {
    final lat = (p.$1 * 1e5).round(), lng = (p.$2 * 1e5).round();
    skriv(lat - pLat);
    skriv(lng - pLng);
    pLat = lat;
    pLng = lng;
  }
  return sb.toString();
}
