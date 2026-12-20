import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/kit/bergen_bilde.dart';
import 'package:aerend_customer/ui/kit/kfolelse.dart';

/// V3-P2: a network picture fades in (300 ms ease) instead of popping in; P2 off, gapless or a caller's own frame
/// builder: no fade, as before.
void main() {
  Future<Iterable<AnimatedOpacity>> fade(WidgetTester tester, {bool gapless = false, ImageFrameBuilder? fb, bool rolig = false}) async {
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: rolig), child: child!),
      home: Center(child: BergenBilde.nett('https://example.invalid/a.png', width: 80, height: 80, gaplessPlayback: gapless, frameBuilder: fb, errorBuilder: (_, __, ___) => const SizedBox(width: 80, height: 80))),
    ));
    final r = tester.widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity)).toList();
    expect(tester.getSize(find.byType(Image)), const Size(80, 80));
    return r;
  }

  testWidgets('P2 on: the picture waits at 0 and fades in over 300 ms', (tester) async {
    final r = await fade(tester);
    expect(r, hasLength(1));
    expect(r.single.opacity, 0);
    expect(r.single.duration, const Duration(milliseconds: 300));
  });

  testWidgets('Reduce Motion (or Konto «Roligere bevegelse»): the picture is shown at once', (tester) async {
    final r = await fade(tester, rolig: true);
    expect(r, hasLength(1));
    expect(r.single.duration, Duration.zero);
  });

  testWidgets('P2 off: no fade', (tester) async {
    KFolelse.sett(const {'folP2': false}, ombygg: false);
    final r = await fade(tester);
    KFolelse.sett(const {}, ombygg: false);
    expect(r, isEmpty);
  });

  testWidgets('gapless playback and a caller\'s own frame builder: no fade', (tester) async {
    expect(await fade(tester, gapless: true), isEmpty);
    expect(await fade(tester, fb: (_, c, __, ___) => c), isEmpty);
  });
}
