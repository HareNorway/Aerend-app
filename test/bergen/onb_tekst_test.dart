import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/onboarding/onb_steg.dart';

/// V1-OB-02: the tour's Butikk step named the design's demo store («Burger
/// King») whatever store it opened.
void main() {
  test('the Butikk step names the store the tour opened', () {
    final s = onbStegListe(bio: false, posisjonGitt: true).firstWhere((x) => x.id == 'butikk');
    expect(s.tx, isNot(contains('Burger King')));
    expect(onbTekst(s.tx, butikk: 'Holy Cow'), 'Velkommen til Holy Cow! Jeg ror bestillingen fra kjøkkenet til deg.');
    expect(onbTekst(s.tx), startsWith('Velkommen til butikken!'));
    expect(onbTekst(s.tx, butikk: '  '), startsWith('Velkommen til butikken!'));
    expect(onbTekst('Uten navn'), 'Uten navn');
  });
}
