import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/sporing/live/sp_skala.dart';

/// Live tracking plan Step 14: the scale bar beside Google's logo (MSA §7.4).
void main() {
  test('the scale bar: the largest 1/2/5 × 10ⁿ that is at most 58 dp (MSA §7.4)', () {
    SpSkala s(double mpp) => SpSkala.forMeterPerDp(mpp)!;
    expect([s(.59).meter, s(.59).etikett], [20, '20 m']);
    expect(s(.59).bredde, closeTo(33.9, .1));
    expect([s(1.2).meter, s(1.2).etikett], [50, '50 m']);
    expect([s(5).meter, s(5).etikett, s(5).bredde], [200, '200 m', 40]);
    expect([s(20).meter, s(20).etikett, s(20).bredde], [1000, '1 km', 50]);
    expect([s(100).etikett, s(4000).etikett], ['5 km', '200 km']);
    for (final mpp in const <double>[.3, .59, 1, 2.7, 9.9, 33, 170, 20000]) {
      expect(s(mpp).bredde, lessThanOrEqualTo(58 + 1e-9));
      expect(s(mpp).bredde, greaterThan(58 / 2.5 - 1e-9)); // never less than the next step down allows
    }
    expect(SpSkala.forMeterPerDp(0), isNull);
  });
}
