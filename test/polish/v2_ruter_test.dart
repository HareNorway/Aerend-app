import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// V2-MOD-01: the Bergen route maps are read by `BergenRoutes.generate` in
/// `onGenerateRoute`, never listed in `MaterialApp.routes`. Listed there, a
/// `pushNamed('/bergen/liga')` (Meg) built the bare screen and skipped
/// generate's wrappers: Liga's fjord scope and its light status icons (a dark
/// clock on the dark sky in Lys), the Menisk transition, the `aerend/` name.
void main() {
  test('main.dart keeps the branch route maps out of MaterialApp.routes', () {
    final src = File('lib/main.dart').readAsStringSync();
    final start = src.indexOf('routes: {');
    expect(start, greaterThan(0));
    final end = src.indexOf('},', start);
    final routes = src.substring(start, end);
    expect(routes.contains('bergenRoutesAgil1()'), isFalse);
    expect(routes.contains('bergenRoutesAgil3()'), isFalse);
    expect(src.contains('BergenRoutes.generate(settings)'), isTrue, reason: 'the fallback that serves them');
  });

  test('generate wraps the fjord routes (Liga) in ModusFjord', () {
    final src = File('lib/screens/bergen/kit/bergen_routes.dart').readAsStringSync();
    expect(src, contains("'/bergen/liga'"));
    expect(src, contains('fjordRuter.contains(key) ? (c) => ModusFjord('));
  });
}
