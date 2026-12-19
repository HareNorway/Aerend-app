// V2-FIS-01: the Fiske «Hent premie» toast showed the server's raw error
// code (e.g. POINTS_INSUFFICIENT). It must go through CusPoengFeil.tekst.
import 'dart:io';

import 'package:aerend_customer/screens/bergen/fiske/fiske_copy.dart';
import 'package:aerend_customer/screens/bergen/poeng/poeng_feil.dart';
import 'package:flutter_test/flutter_test.dart';

import '../a3/a3_fakes.dart';

void main() {
  setUpAll(() async => a3Bootstrap());

  test('named points codes become readable text, unknown ones the fallback', () {
    const ellers = 'ellers';
    final t = CusPoengFeil.tekst('POINTS_INSUFFICIENT', ellers: ellers);
    expect(t, isNot('POINTS_INSUFFICIENT'));
    expect(t, isNot(ellers));
    expect(CusPoengFeil.tekst('SOMETHING_ELSE', ellers: ellers), ellers);
    expect(CusPoengFeil.tekst(null, ellers: ellers), ellers);
  });

  test('Fiske prize claim toast maps the error through CusPoengFeil', () {
    final src = File('lib/screens/bergen/fiske/fjordfiske_screen.dart').readAsStringSync();
    expect(src, contains('CusPoengFeil.tekst(r?.error, ellers: FiskeCopy.a1_fiske_toast_kunne_ikke)'));
    expect(src, isNot(contains('r?.error ?? FiskeCopy')));
    expect(FiskeCopy.a1_fiske_toast_kunne_ikke, isNotEmpty);
  });
}
