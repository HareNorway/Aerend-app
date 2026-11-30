import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/sporing/live/globe/klode_geo.dart';

/// Live Tracking Step 22 (MSA §11): the globe's geometry (the design's `gmKlodeGeo`) and when it opens and closes
/// (`gmVedMin`, `gmKlodeLukk`, the opening's hold).
void main() {
  test('geometry: 112 dp at +15/+40 from the window centre; Ægil 42° up the rim over 74° N 16° E', () {
    final g = KlodeGeo.for_(bredde: 362, hoyde: 420, psi: 0);
    expect((g.cx, g.cy, g.r), (196.0, 250.0, 112.0));
    expect(g.ay, closeTo(250 - 112 * math.sin(42 * math.pi / 180), 1e-9));
    // The point under his feet on the screen's sphere: (0, sin 42°, cos 42°) → 74° N, 16° E on the globe.
    final n = [0.0, math.sin(42 * math.pi / 180), math.cos(42 * math.pi / 180)];
    final gq = [for (var j = 0; j < 3; j++) n[0] * g.m[0][j] + n[1] * g.m[1][j] + n[2] * g.m[2][j]];
    expect(math.asin(gq[1]) * 180 / math.pi, closeTo(74, 1e-6));
    expect(math.atan2(gq[0], gq[2]) * 180 / math.pi, closeTo(16, 1e-6));
    // The rotation stays a rotation while it rolls.
    final r = KlodeGeo.for_(bredde: 390, hoyde: 844, psi: 40);
    for (var i = 0; i < 3; i++) {
      expect(r.m[i][0] * r.m[i][0] + r.m[i][1] * r.m[i][1] + r.m[i][2] * r.m[i][2], closeTo(1, 1e-9));
    }
    expect(r.cx, 196 + (390 - 362) / 2);
  });

  test('the home pin: 27° + 63° × min(1, left/3000 m), on his side of the rim', () {
    expect(KlodeGeo.pinVinkel(0), 27);
    expect(KlodeGeo.pinVinkel(1500), 58.5);
    expect(KlodeGeo.pinVinkel(9000), 90);
    final g = KlodeGeo.for_(bredde: 362, hoyde: 420, th: 90, snu: 1);
    final (x, y, _) = g.pinSkjerm();
    expect(x, lessThan(g.cx), reason: 'facing left, the home is ahead on the left');
    expect(y, closeTo(g.cy, 1e-9));
  });

  test('opens on a new zoom-out at the floor: ≥ 0.45 s after reaching it and 0.28 s after the previous one', () {
    final k = KlodeStyring();
    expect(k.vedMin(t: 0, zoom: 2, minZoom: 2, zoomerUt: true, kanApne: true), isFalse, reason: 'reaching the floor');
    expect(k.vedMin(t: .2, zoom: 2, minZoom: 2, zoomerUt: true, kanApne: true), isFalse, reason: 'the same gesture');
    expect(k.vedMin(t: .6, zoom: 2, minZoom: 2, zoomerUt: true, kanApne: true), isTrue, reason: 'a new zoom-out');
    expect(k.apen, isTrue);
    expect(k.kilde, 'zoom');

    final ikke = KlodeStyring();
    ikke.vedMin(t: 0, zoom: 2, minZoom: 2, zoomerUt: true, kanApne: false);
    expect(ikke.vedMin(t: .8, zoom: 2, minZoom: 2, zoomerUt: true, kanApne: false), isFalse, reason: 'not at the door, not for self-delivery');
  });

  test('closes: idle globe_idle_s, a pinch past 18 %, a tap outside Ægil; a tap on him rings; touches locked 1.5 s', () {
    final k = KlodeStyring(idleS: 8)..apne(0, 'zoom');
    expect(k.tikk(7.9), isNull);
    expect(k.tikk(8.1), 'tid');
    expect(k.laast(8.5), isTrue);
    expect(k.laast(9.7), isFalse);

    k.apne(20, 'zoom');
    expect(k.knip(20.5, 1.1), isNull);
    expect(k.knip(20.6, 1.2), 'zoom');

    k.apne(30, 'zoom');
    expect(k.trykk(31, paaAegil: true), 'bjelle');
    expect(k.apen, isTrue);
    expect(k.trykk(32, paaAegil: false), 'trykk');
  });

  test('the opening is held until 450 ms after the stage transition and at least 1.4 s', () {
    final k = KlodeStyring()
      ..apne(0, 'apning')
      ..apning = (t0: 0, hold: 1.4);
    expect(k.tikk(1.0, stegSkifteT: .5), isNull);
    expect(k.tikk(1.5, stegSkifteT: 1.2), isNull, reason: '450 ms after the stage change');
    expect(k.tikk(1.7, stegSkifteT: 1.2), 'apning');
  });
}
