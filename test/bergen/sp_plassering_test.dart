import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/sporing/live/sp_plassering.dart';

/// Live tracking plan Step 14: the box by Ægil (MSA §7.1) and the address chip (MSA §7.3).
///
/// Cross-check: the expected penalties and choices below are the design's own. Its `lkRamme` (box) and `gmBrikke`
/// (chip) arithmetic was copied from «Ærend Kunde Bergen» (proto-latest/index.html, «Sporing · Google-realistisk
/// kart») into a node script with the DOM reads replaced by these same inputs, and run (node, 2026-11-29). The Dart
/// port must give the same numbers to the third decimal and the same choice.
void main() {
  List<(double, double)> foran(double Function(double) x, double Function(double) y, {double fra = 6, double til = 250, double steg = 11}) =>
      spForan((d) => (x(d), y(d)), fra: fra, til: til, steg: steg);
  List<double> r3(List<double> p) => [for (final x in p) (x * 1000).round() / 1000];

  group('the box (lkRamme)', () {
    final scener = <String, (BoksScene, List<double>, int)>{
      // Riding down-left in the card; the fullscreen button bottom right; the pin bottom left; the store top right.
      'B1': (
        BoksScene(ax: 230, ay: 200, bredde: 110, hoyde: 52, vinduB: 362, vinduH: 420, dekk: 60, knapp: (308, 306, 350, 348), hjem: (90, 330), butikk: (300, 70),
            foran: foran((d) => 230 - .6 * d, (d) => 200 + .8 * d)),
        [152000, 0.5, 128601, 1.5, 128602, 2.5, 161.4, 563.5, 4, 1559.7, 5, 285.5],
        1,
      ),
      // At the right edge riding left: the places on the right are pushed in over him; above/left cross the route.
      'B2': (
        BoksScene(ax: 320, ay: 150, bredde: 110, hoyde: 52, vinduB: 362, vinduH: 420, dekk: 60, hjem: (90, 330), butikk: (300, 70), foran: foran((d) => 320 - d, (d) => 150)),
        [277290, 770.5, 197435.4, 631.86, 197732, 772.5, 1155, 3.5, 1156, 1694.1, 5, 5.5],
        7,
      ),
      // Fullscreen, under the pill, riding straight down.
      'B3': (
        BoksScene(ax: 195, ay: 120, bredde: 110, hoyde: 52, vinduB: 390, vinduH: 844, dekk: 16, fullskjerm: true, budBrikke: (12, 64, 190, 118), knapp: (336, 774, 378, 816), hjem: (120, 700), butikk: (300, 60),
            foran: foran((d) => 195, (d) => 120 + d)),
        [0, 4576.5, 1, 4401.5, 2, 1463.3, 278803, 423.5, 4, 4404.5, 5, 5.5],
        0,
      ),
      // Bottom left, riding up-right towards the pin.
      'B4': (
        BoksScene(ax: 40, ay: 330, bredde: 110, hoyde: 52, vinduB: 362, vinduH: 420, dekk: 60, hjem: (300, 120), butikk: (330, 40), foran: foran((d) => 40 + .7 * d, (d) => 330 - .7 * d)),
        [210, 272160.5, 561, 194871.5, 142, 272092.5, 143, 272093.5, 634, 144.5, 145, 272095.5],
        4,
      ),
    };
    scener.forEach((navn, v) {
      test('$navn: the design\'s penalties and choice', () {
        final (s, forventet, best) = v;
        expect(r3(SpBoks.poeng(s)), forventet);
        final b = SpBoks().oppdater(s, t: 0, dt: 1 / 60, skalVises: true);
        expect(b.indeks, best);
        final k = SpBoks.kandidater(s)[best];
        expect((b.x, b.y), k);
        expect(b.synlig, isTrue);
      });
    });

    test('B1\'s candidates are pushed inside the window as the design does', () {
      final s = scener['B1']!.$1;
      expect(SpBoks.kandidater(s).map((p) => (p.$1, (p.$2 * 10).round() / 10)).toList(), [
        (244.0, 144.0), (78.0, 144.0), (244.0, 106.6), (78.0, 106.6), (244.0, 181.4), (78.0, 181.4),
        (175.0, 70.0), (175.0, 218.0), (244.0, 70.0), (78.0, 70.0), (244.0, 218.0), (78.0, 218.0),
      ]);
    });

    test('keeps its place unless ruled out or beaten by more than 60; follows at rate 9; a far move fades', () {
      final boks = SpBoks();
      BoksScene ved(double ax, {double ay = 200, List<(double, double)> f = const []}) => BoksScene(ax: ax, ay: ay, bredde: 110, hoyde: 52, vinduB: 362, vinduH: 420, dekk: 60, foran: f);
      // Free field: right (0) wins.
      expect(boks.oppdater(ved(150), t: 0, dt: 0, skalVises: true).indeks, 0);
      // The route ahead now runs under the right place once (+70): «upper right» (1) beats it by more than 60, and it
      // is 37 dp away — so the box fades out first and jumps after 170 ms.
      final ruteHoyre = [(200.0, 170.0)];
      final ut = boks.oppdater(ved(150, f: ruteHoyre), t: 1, dt: 1 / 60, skalVises: true);
      expect([ut.indeks, ut.synlig], [2, false]);
      final inn = boks.oppdater(ved(150, f: ruteHoyre), t: 1.18, dt: 1 / 60, skalVises: true);
      expect([inn.synlig, inn.y], [true, SpBoks.kandidater(ved(150))[2].$2]);
      // The box hangs on Ægil (its offset from him is kept): he moves 10 dp, it moves with him exactly.
      final f1 = boks.oppdater(ved(160, f: ruteHoyre), t: 1.2, dt: .05, skalVises: true);
      expect([f1.indeks, f1.x], [2, SpBoks.kandidater(ved(160))[2].$1]);
      // Near the top the place is pushed down to 26 (offset −93.4 → −89, under 36 dp): the offset eases there at rate 9.
      final f2 = boks.oppdater(ved(160, ay: 115, f: ruteHoyre), t: 1.25, dt: .05, skalVises: true);
      expect(f2.indeks, 2);
      expect(f2.y, closeTo(115 - 93.4 + 4.4 * (1 - 0.6376281516217733), 1e-6)); // 1 − e^(−0.05·9)
      expect(f2.synlig, isTrue);
      // Hidden at the door.
      expect(boks.oppdater(ved(160, f: ruteHoyre), t: 1.3, dt: .05, skalVises: false).synlig, isFalse);
    });
  });

  group('the address chip (gmBrikke)', () {
    final scener = <String, (BrikkeScene, List<double>, int)>{
      // Ægil standing on the pin, the box above right, the logo below left: «far right».
      'C1': (
        const BrikkeScene(hx: 90, hy: 330, bredde: 114, vinduB: 362, vinduH: 420, dekk: 60, hindringer: [(120, 250, 230, 302), (52, 263, 128, 339), (12, 340, 80, 356)]),
        [1640, 3840, 456, 5406, 1956, 3360, 0, 4560, 3580, 2970, 4560],
        6,
      ),
      // The route passes right of the pin, level with its head: «left».
      'C2': (
        BrikkeScene(hx: 300, hy: 200, bredde: 114, vinduB: 362, vinduH: 420, dekk: 60, hindringer: const [(12, 40, 186, 88)], rute: foran((d) => 290 + d, (d) => 170, fra: 6, til: 120, steg: 6)),
        [5940, 0, 4800, 0, 180, 180, 6240, 0, 180, 6240, 0],
        1,
      ),
      // At the right edge: «left».
      'C3': (const BrikkeScene(hx: 340, hy: 100, bredde: 114, vinduB: 362, vinduH: 420, dekk: 60, hindringer: [(12, 40, 186, 88)]), [7380, 0, 7200, 0, 2580, 2580, 8640, 98, 2580, 8640, 210], 1),
      // Just above the sheet: the places under the pin are out; the first place stays.
      'C4': (const BrikkeScene(hx: 180, hy: 350, bredde: 114, vinduB: 362, vinduH: 420, dekk: 60), [0, 0, 9576, 9576, 9576, 0, 0, 0, 11400, 0, 0], 0),
    };
    scener.forEach((navn, v) {
      test('$navn: the design\'s penalties and choice', () {
        final (s, forventet, best) = v;
        expect(r3(SpBrikke.poeng(s)), forventet);
        final b = SpBrikke();
        b.oppdater(s, t: 0);
        expect(b.oppdater(s, t: 2), SpBrikke.kandidater(114)[best]);
      });
    });

    test('the first place for the first 1.8 s; then it moves only when better by more than 40', () {
      final b = SpBrikke();
      const kant = BrikkeScene(hx: 340, hy: 100, bredde: 114, vinduB: 362, vinduH: 420);
      expect(b.oppdater(kant, t: 10), SpBrikke.kandidater(114)[0]);
      expect(b.oppdater(kant, t: 11.79), SpBrikke.kandidater(114)[0]);
      expect(b.oppdater(kant, t: 11.81), SpBrikke.kandidater(114)[1]); // left
      // A route point now under the left place (+60), the right is still off the edge (7380): stays left.
      final medRute = BrikkeScene(hx: 340, hy: 100, bredde: 114, vinduB: 362, vinduH: 420, rute: const [(250, 75)]);
      expect(SpBrikke.poeng(medRute)[1], 60);
      expect(b.oppdater(medRute, t: 12), SpBrikke.kandidater(114)[3]); // lower left (0) beats left (60) by 60 > 40
      const igjen = BrikkeScene(hx: 340, hy: 100, bredde: 114, vinduB: 362, vinduH: 420, rute: [(250, 113)]);
      // Lower left now costs 60, left 0: beaten by exactly 60 > 40 → back to left.
      expect(b.oppdater(igjen, t: 12.2), SpBrikke.kandidater(114)[1]);
    });
  });
}
