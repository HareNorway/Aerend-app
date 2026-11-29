import 'dart:ui' as ui;

import 'package:aerend_customer/screens/bergen/lopet/lopet_hud_fx.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Gamification plan Step 4: the design's texts and flights in a run (game page `pop`, `ftNy`, `ftFly`, `flyFl`, `aeg`),
/// on the game's clock.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  LopetHudFx.googleFont = false;

  Future<int> ikkeTomme(WidgetTester tester, LopetHudFx fx, {ui.Image? aeg}) async {
    final rec = ui.PictureRecorder();
    fx.paint(Canvas(rec), const Size(200, 400), popTop: 196 / 2, aegTop: 49, aegil: aeg, sorry: aeg);
    final pic = rec.endRecording();
    final d = (await tester.runAsync(() async {
      final img = await pic.toImage(200, 400);
      final b = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      img.dispose();
      return b;
    }))!;
    var n = 0;
    for (var k = 3; k < d.lengthInBytes; k += 4) {
      if (d.getUint8(k) > 20) n++;
    }
    return n;
  }

  test('everything runs on the given clock and ends when the design says', () async {
    var t = 1000.0;
    final fx = LopetHudFx(naa: () => t);
    expect(fx.aktiv, isFalse);
    fx.pop('Sett seil!', Colors.white);
    expect(fx.aktiv, isTrue);
    t += 1499;
    expect(fx.aktiv, isTrue, reason: 'the pop lasts 1.5 s');
    t += 2;
    expect(fx.aktiv, isFalse);

    fx.ftNy('+1 kasse', const Color(0xFFE7BE82), 100, 300, -62, 933);
    t += 932;
    expect(fx.aktiv, isTrue);
    t += 2;
    expect(fx.aktiv, isFalse, reason: 'a floating text lasts 933 ms');

    fx.ftFly('Bøye 1 · +3 poeng', const Color(0xFF7FF0CB), 100, 300, const Offset(60, 70));
    t += 966;
    expect(fx.aktiv, isTrue);
    t += 2;
    expect(fx.aktiv, isFalse, reason: 'the points fly for 967 ms');

    fx.kasse(100, 300, const Offset(40, 100));
    t += 401;
    expect(fx.aktiv, isFalse, reason: 'a crate flies for 400 ms');

    fx.aeg(false);
    t += 1001;
    expect(fx.aktiv, isFalse, reason: 'the sorry Ægil shows for 1 s, the glad one 1.6 s');
  });

  testWidgets('the pop is invisible at its start, drawn in the middle, gone at its end; tom() clears everything', (tester) async {
    var t = 0.0;
    final fx = LopetHudFx(naa: () => t);
    fx.pop('Ny rekord', const Color(0xFFF2C14E));
    expect(await ikkeTomme(tester, fx), 0, reason: 'opacity 0 at the first frame');
    t = 750;
    expect(await ikkeTomme(tester, fx), greaterThan(100), reason: 'held at full opacity mid-way');
    t = 1500;
    expect(await ikkeTomme(tester, fx), 0);
    t = 2000;
    fx.ftNy('Forbi Seiler 30!', Colors.white, 100, 300, -62, 933);
    fx.kasse(100, 300, const Offset(40, 100));
    t = 2100;
    expect(await ikkeTomme(tester, fx), greaterThan(50));
    fx.tom();
    expect([fx.aktiv, await ikkeTomme(tester, fx)], [false, 0]);
  });
}
