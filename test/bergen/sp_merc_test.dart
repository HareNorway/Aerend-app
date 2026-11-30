import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/sporing/live/sp_merc.dart';

/// Live tracking plan Step 14: screen places from the camera by Web Mercator (MSA §14).
void main() {
  const bergen = (60.3925, 5.3233);

  test('metres per dp: MSA §1.2 — 0.59 at zoom 17 in Bergen, 5.0 at 13.9; and back', () {
    expect(SpMerc.meterPerDp(bergen.$1, 17), closeTo(.59, .005));
    expect(SpMerc.meterPerDp(bergen.$1, 13.9), closeTo(5.0, .1));
    expect(SpMerc.zoomForMeterPerDp(bergen.$1, SpMerc.meterPerDp(bergen.$1, 15.2)), closeTo(15.2, 1e-9));
    expect(SpMerc.verden(0), 256);
  });

  test('a window: world → screen → world, the target in the middle', () {
    const v = SpVindu(lat: 60.3925, lng: 5.3233, zoom: 16, bredde: 362, hoyde: 420);
    expect(v.tilSkjerm(bergen), (181.0, 210.0));
    final p = (60.394, 5.327);
    final s = v.tilSkjerm(p);
    expect(s.$1, greaterThan(181)); // east is right
    expect(s.$2, lessThan(210)); // north is up
    final tilbake = v.tilVerden(s);
    expect(tilbake.$1, closeTo(p.$1, 1e-9));
    expect(tilbake.$2, closeTo(p.$2, 1e-9));
    // 100 m east at zoom 16 is 100 / metres-per-dp dp to the right.
    final ost = (60.3925, 5.3233 + 100 / (111319.49 * 0.4941));
    expect(v.tilSkjerm(ost).$1 - 181, closeTo(100 / SpMerc.meterPerDp(60.3925, 16), .5));
  });

  test('the target that puts a point at a screen place', () {
    final m = SpVindu.maalFor(bergen, (202, 166), 17, 362, 420);
    final s = SpVindu(lat: m.$1, lng: m.$2, zoom: 17, bredde: 362, hoyde: 420).tilSkjerm(bergen);
    expect(s.$1, closeTo(202, 1e-6));
    expect(s.$2, closeTo(166, 1e-6));
  });

  test('distances in dp, the short way round the antimeridian, and the zoom a span fits at', () {
    final (dx, _) = SpMerc.avstandDp((0, 179.9), (0, -179.9), 0);
    expect(dx, closeTo(256 * .2 / 360, 1e-9));
    expect(SpMerc.zoomSomPasser(1, 0, 256, 100), closeTo(8, 1e-9));
    expect(SpMerc.zoomSomPasser(0, 0, 256, 100), double.infinity);
  });
}
