import 'dart:math' as math;

/// Live tracking (MSA §14): «the map is north up and flat, so a point's place follows from the camera's target and
/// zoom with plain Web Mercator arithmetic. No call to the map per frame.»
///
/// Google's tiles are 256 dp at zoom 0, so the world is `256 · 2^zoom` dp wide. Points are (lat, lng); screen places
/// are dp from the window's top left, the camera target in the window's middle (`GoogleMap` without padding — the map's
/// padding is set to zero for the tracking card and the free field is handled here, MSA §8.1).
class SpMerc {
  const SpMerc._();

  /// The latitude Web Mercator stops at.
  static const double maksBredde = 85.05112878;

  /// Google's ground resolution at the equator, metres per dp at zoom 0 (156 543.03392 = 2π · 6 378 137 / 256).
  static const double meterPerDpZoom0 = 156543.03392;

  /// x in [0, 1) across the world, from 180° W.
  static double normX(double lng) => (lng + 180) / 360;

  /// y in (0, 1) down the world, from the north edge.
  static double normY(double lat) {
    final f = lat.clamp(-maksBredde, maksBredde) * math.pi / 180;
    return .5 - math.log(math.tan(math.pi / 4 + f / 2)) / (2 * math.pi);
  }

  static double lngFraNormX(double x) => x * 360 - 180;

  static double latFraNormY(double y) => (2 * math.atan(math.exp((.5 - y) * 2 * math.pi)) - math.pi / 2) * 180 / math.pi;

  /// The world's width in dp at [zoom].
  static double verden(double zoom) => 256 * math.pow(2, zoom).toDouble();

  /// Metres on the ground per dp at [lat] and [zoom] (MSA §1.2: 0.59 at zoom 17 in Bergen).
  static double meterPerDp(double lat, double zoom) => meterPerDpZoom0 * math.cos(lat * math.pi / 180) / math.pow(2, zoom);

  /// The zoom at which [meterPerDp] holds at [lat] (inverse of [meterPerDp]).
  static double zoomForMeterPerDp(double lat, double mPerDp) => math.log(meterPerDpZoom0 * math.cos(lat * math.pi / 180) / mPerDp) / math.ln2;

  /// The dp distance across (dx) and down (dy) from [a] to [b] at [zoom] (signed: b right of / below a is positive).
  static (double, double) avstandDp((double, double) a, (double, double) b, double zoom) {
    final w = verden(zoom);
    var dx = normX(b.$2) - normX(a.$2);
    if (dx > .5) dx -= 1;
    if (dx < -.5) dx += 1;
    return (dx * w, (normY(b.$1) - normY(a.$1)) * w);
  }

  /// The largest zoom at which the span [dxDp0]/[dyDp0] (dp at zoom 0) fits in [bredde] × [hoyde] dp.
  static double zoomSomPasser(double dxDp0, double dyDp0, double bredde, double hoyde) {
    final zx = dxDp0.abs() < 1e-12 ? double.infinity : math.log(bredde / dxDp0.abs()) / math.ln2;
    final zy = dyDp0.abs() < 1e-12 ? double.infinity : math.log(hoyde / dyDp0.abs()) / math.ln2;
    return math.min(zx, zy);
  }
}

/// A camera on a window: the target (the window's middle), the zoom and the window's size in dp.
class SpVindu {
  const SpVindu({required this.lat, required this.lng, required this.zoom, required this.bredde, required this.hoyde});

  final double lat, lng, zoom, bredde, hoyde;

  double get _w => SpMerc.verden(zoom);

  /// The screen place (dp from the window's top left) of a point.
  (double, double) tilSkjerm((double, double) p) {
    var dx = SpMerc.normX(p.$2) - SpMerc.normX(lng);
    if (dx > .5) dx -= 1;
    if (dx < -.5) dx += 1;
    return (bredde / 2 + dx * _w, hoyde / 2 + (SpMerc.normY(p.$1) - SpMerc.normY(lat)) * _w);
  }

  /// The point under a screen place.
  (double, double) tilVerden((double, double) s) {
    var x = SpMerc.normX(lng) + (s.$1 - bredde / 2) / _w;
    x = x - x.floorToDouble();
    final y = (SpMerc.normY(lat) + (s.$2 - hoyde / 2) / _w).clamp(0.0, 1.0);
    return (SpMerc.latFraNormY(y), SpMerc.lngFraNormX(x));
  }

  /// Metres per dp at the target.
  double get meterPerDp => SpMerc.meterPerDp(lat, zoom);

  /// The camera target that puts [p] at the screen place [s] at [zoom] in a window [bredde] × [hoyde].
  static (double, double) maalFor((double, double) p, (double, double) s, double zoom, double bredde, double hoyde) {
    final w = SpMerc.verden(zoom);
    var x = SpMerc.normX(p.$2) - (s.$1 - bredde / 2) / w;
    x = x - x.floorToDouble();
    final y = (SpMerc.normY(p.$1) - (s.$2 - hoyde / 2) / w).clamp(0.0, 1.0);
    return (SpMerc.latFraNormY(y), SpMerc.lngFraNormX(x));
  }

  SpVindu med({double? lat, double? lng, double? zoom}) => SpVindu(lat: lat ?? this.lat, lng: lng ?? this.lng, zoom: zoom ?? this.zoom, bredde: bredde, hoyde: hoyde);
}
