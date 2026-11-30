import 'dart:math' as math;

/// The scale bar beside Google's logo (MSA §7.4): «Its length is the largest of 1, 2 or 5 times a power of ten that is
/// at most 58 dp wide: «50 m», «100 m», «200 m», «1 km».» The width is eased (300 ms) by the widget.
class SpSkala {
  const SpSkala({required this.meter, required this.bredde, required this.etikett});

  /// The bar's length on the ground.
  final double meter;

  /// The bar's width in dp.
  final double bredde;

  /// «50 m», «200 m», «1 km», «20 km».
  final String etikett;

  /// The widest the bar may be (MSA §7.4).
  static const double maksBredde = 58;

  /// The bar for [meterPerDp] (the camera's metres per dp at its target). Null when the scale cannot be measured.
  static SpSkala? forMeterPerDp(double meterPerDp, {double maks = maksBredde}) {
    if (!meterPerDp.isFinite || meterPerDp <= 0) return null;
    final maksMeter = maks * meterPerDp;
    final eksp = (math.log(maksMeter) / math.ln10).floor();
    double? best;
    for (var e = eksp - 1; e <= eksp; e++) {
      for (final f in const [1, 2, 5]) {
        final m = f * math.pow(10, e).toDouble();
        if (m <= maksMeter * (1 + 1e-9) && (best == null || m > best)) best = m;
      }
    }
    if (best == null) return null;
    return SpSkala(meter: best, bredde: best / meterPerDp, etikett: etikettFor(best));
  }

  /// «N m» below a kilometre, «N km» from it (a fraction of a kilometre never occurs: 1/2/5 × 10ⁿ).
  static String etikettFor(double meter) {
    if (meter >= 1000) {
      final km = meter / 1000;
      return '${km == km.roundToDouble() ? km.round() : km} km';
    }
    if (meter >= 1) return '${meter.round()} m';
    return '${meter.toStringAsFixed(1)} m';
  }
}
