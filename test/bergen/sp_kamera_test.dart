import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/sporing/live/sp_kamera.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/sp_merc.dart';

/// Live tracking plan Step 15 (MSA §8): the ladder level picker, the follow and door frames, and when the camera
/// moves. The card is 362 × 420; the sheet covers its lowest 50 dp; the courier chip's foot is at 88 (so the free
/// field's top is 94, MSA §8.1).
void main() {
  const k = KameraParams();
  const kam = SpKamera(k);
  const hjem = (60.3913, 5.3221);
  const mLat = 6371000 * math.pi / 180;
  (double, double) nord(double m) => (hjem.$1 + m / mLat, hjem.$2);
  (double, double) ost(double m) => (hjem.$1, hjem.$2 + m / (mLat * math.cos(hjem.$1 * math.pi / 180)));
  final felt = FriFelt.maal(bredde: 362, hoyde: 420, dekk: 50, toppBrikker: const [(12, 40, 186, 88)]);

  test('the ladder: 17.0 down in 0.4 to 11.0, no float drift', () {
    expect(k.ladder.first, 17.0);
    expect(k.ladder.last, 11.0);
    expect(k.ladder.length, 16);
    expect(k.ladder[5], 15.0);
    expect(KameraParams.fromConfig({'cam_max_zoom': 17.5, 'cam_anim_ms': 600}).ladder.first, 17.5);
    expect(KameraParams.fromConfig({'cam_anim_ms': 600}).animMs, 600);
  });

  test('the free field: 6 under the courier chip, 24 above the sheet, 29 above the door card', () {
    expect([felt.topp, felt.bunn, felt.dekk], [94, 346, 50]);
    final medKort = FriFelt.maal(bredde: 362, hoyde: 420, dekk: 50, toppBrikker: const [(12, 40, 186, 88)], doerKortH: 150);
    expect(medKort.bunn, 420 - 50 - 150 - 41);
    // A chip in the window's lower half does not count; neither does one above the window.
    expect(FriFelt.maal(bredde: 362, hoyde: 420, dekk: 0, toppBrikker: const [(0, 300, 50, 330), (0, -40, 50, -2)]).topp, 12);
    expect(felt.flyttetFra(FriFelt.maal(bredde: 362, hoyde: 420, dekk: 55, toppBrikker: const [(12, 40, 186, 88)])), isFalse);
    expect(felt.flyttetFra(FriFelt.maal(bredde: 362, hoyde: 420, dekk: 60, toppBrikker: const [(12, 40, 186, 88)])), isTrue);
  });

  // The space: 362 − 136 = 226 wide; (420 − 50) − 188 = 182 high. Metres per dp at zoom z in Bergen ≈ 0.59 × 2^(17−z).
  // 300 m north needs ≥ 1.648 m/dp → z ≤ 15.52 → 15.4. 1 km east needs ≥ 4.425 m/dp → z ≤ 14.09 → 13.8.
  // 3.5 km north needs ≥ 19.2 m/dp → z ≤ 11.97 → 11.8. 30 km east needs ≥ 132.7 m/dp → z ≤ 9.19: below the ladder, a free fit.
  for (final (navn, aegil, z, trinn) in [
    ('50 m north (framed as 90 m)', nord(50), 17.0, 0),
    ('90 m east', ost(90), 17.0, 0),
    ('300 m north', nord(300), 15.4, 4),
    ('1 km east', ost(1000), 13.8, 8),
    ('3.5 km north and east', (nord(3500).$1, ost(3500).$2), 11.8, 13),
  ]) {
    test('ladder level: $navn → $z', () {
      final m = kam.folg(aegil: aegil, hjem: hjem, felt: felt);
      expect(m.zoom, z);
      expect(m.trinn, trinn);
      // Both in the space with their air.
      final v = SpVindu(lat: m.lat, lng: m.lng, zoom: m.zoom, bredde: 362, hoyde: 420);
      for (final p in [aegil, hjem]) {
        final s = v.tilSkjerm(p);
        expect(s.$1, inInclusiveRange(68 - 1, 362 - 68 + 1));
        expect(s.$2, inInclusiveRange(94 - 1 - 16, 370 - 94 + 1 + 16));
      }
      // One level closer would not fit.
      if (trinn! > 0) {
        final naermere = k.ladder[trinn - 1];
        final (dx, dy) = SpMerc.avstandDp(aegil, hjem, naermere);
        final min = k.minSpennM / SpMerc.meterPerDp((aegil.$1 + hjem.$1) / 2, naermere);
        expect(math.max(dx.abs(), min) > 226 || math.max(dy.abs(), min) > 182, isTrue);
      }
    });
  }

  test('below the ladder: a free fit (30 km)', () {
    final m = kam.folg(aegil: ost(30000), hjem: hjem, felt: felt);
    expect(m.trinn, isNull);
    expect(m.zoom, closeTo(9.19, .02));
  });

  test('the midpoint is drawn 16 dp below the middle of the space', () {
    final a = nord(300);
    final m = kam.folg(aegil: a, hjem: hjem, felt: felt);
    final v = SpVindu(lat: m.lat, lng: m.lng, zoom: m.zoom, bredde: 362, hoyde: 420);
    final sa = v.tilSkjerm(a), sh = v.tilSkjerm(hjem);
    expect((sa.$1 + sh.$1) / 2, closeTo(181, .5));
    expect((sa.$2 + sh.$2) / 2, closeTo((0 + 370) / 2 + 16, .5));
  });

  test('when both cannot fit (the 60 dp floor under a tall sheet), Ægil is kept 80 dp from the top', () {
    final hoy = FriFelt.maal(bredde: 362, hoyde: 420, dekk: 300, toppBrikker: const [(12, 40, 186, 88)]);
    final a = nord(50);
    final m = kam.folg(aegil: a, hjem: hjem, felt: hoy);
    final s = SpVindu(lat: m.lat, lng: m.lng, zoom: m.zoom, bredde: 362, hoyde: 420).tilSkjerm(a);
    expect(s.$2, closeTo(80, .5));
  });

  test('the door frame: the closest level, the pin 21 right of the middle, its tip 29 below the free field\'s middle', () {
    final medKort = FriFelt.maal(bredde: 362, hoyde: 420, dekk: 50, toppBrikker: const [(12, 40, 186, 88)], doerKortH: 150);
    final m = kam.doer(hjem: hjem, felt: medKort);
    expect(m.zoom, 17.0);
    final s = SpVindu(lat: m.lat, lng: m.lng, zoom: 17, bredde: 362, hoyde: 420).tilSkjerm(hjem);
    expect(s.$1, closeTo(202, 1e-6));
    // (94 + 179) / 2 + 29 = 165.5, but at least 94 + 72 = 166 from the field's top (and at most 179 − 12).
    expect(s.$2, closeTo(166, 1e-6));
    final uten = kam.doer(hjem: hjem, felt: felt);
    expect(SpVindu(lat: uten.lat, lng: uten.lng, zoom: 17, bredde: 362, hoyde: 420).tilSkjerm(hjem).$2, closeTo((94 + 346) / 2 + 29, 1e-6));
  });

  test('refit: a change of state at once; otherwise after 3 s when the level changed or the target moved > 12 dp', () {
    final f = KameraFolger(k);
    final a = kam.folg(aegil: nord(300), hjem: hjem, felt: felt);
    expect(f.vurder(now: 0, maal: a, tilstand: 'paavei', felt: felt), isNotNull); // the first
    // 5 dp further: never (under 12 dp), not even after 3 s.
    final litt = KameraMaal(lat: a.lat + 5 * SpMerc.meterPerDp(a.lat, a.zoom) / 111195, lng: a.lng, zoom: a.zoom);
    expect(f.vurder(now: 1, maal: litt, tilstand: 'paavei', felt: felt), isNull);
    expect(f.vurder(now: 4, maal: litt, tilstand: 'paavei', felt: felt), isNull);
    // Another level: not before 3 s since the last fit, then yes.
    final nytt = kam.folg(aegil: nord(150), hjem: hjem, felt: felt);
    expect(nytt.zoom, isNot(a.zoom));
    expect(f.vurder(now: 2.9, maal: nytt, tilstand: 'paavei', felt: felt), isNull);
    expect(f.vurder(now: 3.0, maal: nytt, tilstand: 'paavei', felt: felt), isNotNull);
    // A change of state: at once.
    expect(f.vurder(now: 3.1, maal: nytt, tilstand: 'likeved', felt: felt), isNotNull);
    // The free field moved more than 6 dp: at once.
    final ny = FriFelt.maal(bredde: 362, hoyde: 420, dekk: 120, toppBrikker: const [(12, 40, 186, 88)]);
    expect(f.vurder(now: 3.2, maal: nytt, tilstand: 'likeved', felt: ny), isNotNull);
  });

  test('touch: following stops, «Sentrer» shows; it comes back after 20 s or on «Sentrer», with a fit at once', () {
    final f = KameraFolger(k);
    final a = kam.folg(aegil: nord(300), hjem: hjem, felt: felt);
    f.vurder(now: 0, maal: a, tilstand: 'paavei', felt: felt);
    expect(f.erDrag(3, 2), isFalse);
    expect(f.erDrag(3, 3), isTrue);
    expect(f.beroring(5), isTrue);
    expect([f.folger, f.visSentrer], [false, true]);
    expect(f.vurder(now: 10, maal: a, tilstand: 'likeved', felt: felt), isNull); // not even a change of state
    expect(f.vurder(now: 24.9, maal: a, tilstand: 'likeved', felt: felt), isNull);
    expect(f.vurder(now: 25.0, maal: a, tilstand: 'likeved', felt: felt), isNotNull);
    expect(f.visSentrer, isFalse);
    f.beroring(30);
    f.sentrer();
    expect(f.vurder(now: 30.5, maal: a, tilstand: 'likeved', felt: felt), isNotNull);
  });

  test('back from the world: 600 ms + 70 per level below 14, at most 1.4 s', () {
    expect([k.tilbakeMs(15), k.tilbakeMs(12), k.tilbakeMs(2)], [600, 740, 1400]);
  });
}
