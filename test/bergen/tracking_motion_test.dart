import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/sporing/live/sp_rute.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/tracking_motion.dart';

/// Live tracking plan Step 12 (LT3): the motion model against a simulated courier — v1.1 T10–T13 and MSA §17.3 (T11
/// as «Ægil stops within 4 s»). A 2 km straight route at 5 m/s cruise; fixes every 5 s, each on the customer's phone
/// 1 s after it was taken (the upload and the socket), and at once at a stop or a start (M7, + 1 s).
void main() {
  // 2 km due north from Bergen, a point every 100 m.
  final start = (60.39, 5.32);
  const mPerGradLat = 6371000 * math.pi / 180;
  final punkter = [for (var i = 0; i <= 20; i++) (start.$1 + i * 100 / mPerGradLat, start.$2)];
  final rute = SpRute.fraPunkter(punkter);
  const cruise = 5.0;
  final t0 = DateTime.utc(2026, 11, 29, 18, 0, 0);
  DateTime at(double s) => t0.add(Duration(microseconds: (s * 1e6).round()));

  TrackingMotion ny() => TrackingMotion()..onRoute(rute, distanceM: rute.lengde, durationS: rute.lengde / cruise, v: 1);

  MotionPos fix(double tFix, double s, {double v = cruise, bool? moving, List<MotionSpor> trail = const []}) =>
      MotionPos(fixTs: at(tFix), sM: s, speedMps: v, moving: moving ?? v > 0, routeV: 1, trail: trail);

  /// Steps from [fra] to [til] at uneven frame times (12–22 ms), calling [hver] with each frame.
  void kjor(TrackingMotion m, double fra, double til, void Function(double t, MotionFrame f) hver, {int seed = 1}) {
    final r = math.Random(seed);
    var t = fra;
    while (t < til) {
      t += .012 + r.nextDouble() * .010;
      hver(t, m.step(at(t)));
    }
  }

  test('rute: decodes, measures and maps s to a place and a direction', () {
    final kode = kodPolyline(punkter);
    final r2 = SpRute.fraPolyline(kode);
    expect(r2.punkter.length, 21);
    expect(r2.lengde, closeTo(2000, 2));
    final p = r2.punktVed(1000)!;
    expect(SpRute.meterMellom(p, (start.$1 + 1000 / mPerGradLat, start.$2)), lessThan(1.5));
    expect(r2.retningVed(500), closeTo(0, .5)); // due north
    expect(r2.naermesteS((start.$1 + 750 / mPerGradLat, start.$2 + .0002)), closeTo(750, 1.5));
    expect(SpRute.fraPolyline('').lengde, 0);
    expect(r2.del(250, 450).length, 4); // the cut, the points at 300 and 400, the cut
  });

  test('config: the snapshot values, the plan defaults where missing', () {
    final p = MotionParams.fromConfig({'max_extrapolate_s': 10, 'catchup_gain': '2'});
    expect([p.maxExtrapolateS, p.catchupGain, p.maxExtrapolateApproachS, p.topSpeedX, p.arrivalFarM], [10, 2, 6, 5, 150]);
    expect(MotionParams.fromConfig(null).maxExtrapolateS, 8);
  });

  test('T10: a steady ride — never a jump larger than the speed allows, within 30 m of the truth', () {
    final m = ny();
    double sann(double t) => cruise * t;
    var neste = 0.0;
    double? forrige;
    var maksAvvik = 0.0, maksSteg = 0.0, maksV = 0.0;
    kjor(m, 0, 300, (t, f) {
      while (neste + 1 <= t) {
        m.onPosition(fix(neste, sann(neste)), at: at(neste + 1));
        neste += 5;
      }
      // From the first drawn frame on (before the first position there is nothing to draw).
      if (forrige != null && t > 1.1) {
        maksSteg = math.max(maksSteg, f.s - forrige!);
        maksV = math.max(maksV, f.v);
        expect(f.s, greaterThanOrEqualTo(forrige! - 1e-9)); // never backwards
      }
      forrige = f.s;
      if (t > 2) maksAvvik = math.max(maksAvvik, (f.s - sann(t)).abs());
      expect(f.alpha, 1);
    });
    // A frame is at most 22 ms, i.e. at most two 60 Hz grid steps: never more than the top speed allows for it — and
    // in a steady ride the speed stays close to the courier's own.
    expect(maksSteg, lessThanOrEqualTo(5 * cruise * 2 / 60));
    expect(maksV, lessThan(cruise * 1.6));
    expect(maksAvvik, lessThan(30));
  });

  test('T11 (MSA §17.3): stops within 4 s of the courier, and starts within 4 s', () {
    final m = ny();
    // Rides 60 s, stands 30 s at 300 m, rides on.
    double sann(double t) => t < 60 ? cruise * t : (t < 90 ? 300 : 300 + cruise * (t - 90));
    final fixer = <double>[for (var t = 0.0; t < 60; t += 5) t, 60, 65, 70, 75, 80, 85, 90, 92, 97, 102];
    var i = 0;
    double? stoppet, startet;
    kjor(m, 0, 110, (t, f) {
      while (i < fixer.length && fixer[i] + 1 <= t) {
        final tf = fixer[i++];
        final staar = tf >= 60 && tf < 90;
        m.onPosition(fix(tf, sann(tf), v: staar ? 0 : cruise, moving: !staar), at: at(tf + 1));
      }
      if (t > 60 && stoppet == null && f.v == 0) stoppet = t;
      if (t > 90 && startet == null && f.inMotion) startet = t;
      if (t > 62 && t < 90) expect(f.s, lessThan(300 + 30)); // never wanders on while the courier stands
    });
    expect(stoppet, isNotNull);
    expect(stoppet! - 60, lessThanOrEqualTo(4));
    expect(startet, isNotNull);
    expect(startet! - 90, lessThanOrEqualTo(4));
  });

  test('T12: 40 s without positions — runs on 8 s, stops, then plays the trail', () {
    final m = ny();
    double sann(double t) => cruise * t;
    var neste = 0.0;
    var trailKom = false;
    double? stoppet;
    double? framme;
    var maksTrailFart = 0.0;
    kjor(m, 0, 160, (t, f) {
      // Fixes every 5 s up to 100; nothing reaches the phone until 141, when one upload brings 105…140.
      while (neste <= 100 && neste + 1 <= t) {
        m.onPosition(fix(neste, sann(neste)), at: at(neste + 1));
        neste += 5;
      }
      if (!trailKom && t >= 141) {
        trailKom = true;
        m.onPosition(
          fix(140, sann(140), trail: [for (var k = 105.0; k < 140; k += 5) MotionSpor(fixTs: at(k), sM: sann(k))]),
          at: at(141),
        );
      }
      if (t > 100 && t < 141) {
        if (stoppet == null && f.v == 0) stoppet = t;
        if (t > 112) expect(f.inMotion, isFalse);
        if (t > 125) expect(f.stale, isTrue); // dimmed after 20 s (MSA §4)
      }
      // While the trail plays (3 s from 141), outside the fade: at most 3 × the trail's speed.
      if (t > 141 && t < 144 && f.alpha == 1) maksTrailFart = math.max(maksTrailFart, f.v);
      if (t > 141 && framme == null && (f.s - sann(t)).abs() < 5) framme = t;
    });
    // Ran on until the 8 s limit after the last fix (100 + 8, + the 1 s it took to arrive at the most), then stood.
    expect(stoppet, isNotNull);
    expect(stoppet!, inInclusiveRange(107.5, 110.5));
    // The trail is played at 3 × its speed (5 m/s → 15) and he is back with the truth within the 3 s (+ a little).
    expect(maksTrailFart, lessThanOrEqualTo(3 * cruise + 1e-6));
    expect(framme, isNotNull);
    expect(framme! - 141, lessThan(3.4));
  });

  test('T13: a new route — the line changes under him without a jump', () {
    final m = ny();
    double sann(double t) => cruise * t;
    var neste = 0.0;
    (double, double)? for_;
    kjor(m, 0, 40, (t, f) {
      while (neste + 1 <= t) {
        m.onPosition(fix(neste, sann(neste)), at: at(neste + 1));
        neste += 5;
      }
      for_ = f.punkt;
    });
    // v2 leaves the old line at 220 m and bends east; Ægil is at ~200 m.
    final b = [punkter[0], punkter[1], (start.$1 + 220 / mPerGradLat, start.$2), (start.$1 + 300 / mPerGradLat, start.$2 + .002), (start.$1 + 900 / mPerGradLat, start.$2 + .004)];
    final r2 = SpRute.fraPunkter(b);
    m.onRoute(r2, distanceM: r2.lengde, durationS: r2.lengde / cruise, v: 2);
    final etter = m.step(at(40.001)).punkt!;
    expect(SpRute.meterMellom(for_!, etter), lessThan(3));
    expect(m.ruteV, 2);
  });

  test('determinism: two phones, the same messages at the same times, uneven frames — the same place', () {
    final a = ny(), b = ny();
    final meldinger = <(double, MotionPos)>[for (var t = 0.0; t < 120; t += 5) (t + 1 + (t % 3) * .1, fix(t, cruise * t * (t > 50 ? .8 : 1.0), v: t > 50 ? 4 : cruise))];
    for (final (m, seed) in [(a, 1), (b, 7)]) {
      var i = 0;
      kjor(m, 0, 130, (t, f) {
        while (i < meldinger.length && meldinger[i].$1 <= t) {
          m.onPosition(meldinger[i].$2, at: at(meldinger[i].$1));
          i++;
        }
      }, seed: seed);
    }
    for (final t in [130.5, 131.0, 140.0]) {
      final fa = a.step(at(t)), fb = b.step(at(t));
      expect(fa.s, closeTo(fb.s, 1e-9));
      expect(fa.v, closeTo(fb.v, 1e-9));
    }
  });

  test('more than 40 m ahead of the truth: the one move backwards, over 1 s', () {
    final m = ny();
    m.onPosition(fix(0, 500), at: at(0));
    m.step(at(2));
    // The server corrects: the courier was really 120 m further back, and now stands.
    m.onPosition(fix(2, 400, v: 0, moving: false), at: at(2.2));
    final f1 = m.step(at(2.3));
    final f2 = m.step(at(3.4));
    expect(f1.s, greaterThan(f2.s));
    expect(f2.s, closeTo(400, 1));
  });

  test('a gap of more than 300 m without a trail fades out and in at the new place', () {
    final m = ny();
    m.onPosition(fix(0, 100), at: at(0));
    m.step(at(1));
    m.onPosition(fix(1, 600), at: at(1.05));
    final midt = m.step(at(1.12));
    expect(midt.alpha, lessThan(1));
    final etter = m.step(at(1.5));
    expect(etter.alpha, 1);
    expect(etter.s, greaterThan(590));
  });

  test('off route: a straight line between raw positions, then back on the line', () {
    final m = ny();
    m.onPosition(fix(0, 100), at: at(0));
    m.step(at(1));
    final raa = (start.$1 + 140 / mPerGradLat, start.$2 + .0008); // ~45 m east of the line
    m.onPosition(MotionPos(fixTs: at(5), offRoute: true, lat: raa.$1, lng: raa.$2), at: at(6));
    final f = m.step(at(12));
    expect(f.offRoute, isTrue);
    expect(SpRute.meterMellom(f.punkt!, raa), lessThan(1));
  });

  test('M9: an arrival within 150 m glides him to the pin in 0.6–2 s; further away he stays', () {
    final m = ny();
    m.onPosition(fix(0, 1960, v: 0, moving: false), at: at(0));
    m.step(at(.5));
    m.arrive(distanceM: 30, at: at(.5));
    expect(m.step(at(1.0)).arrived, isFalse);
    final f = m.step(at(.5 + 1.01)); // 40 m ÷ 40 = 1 s
    expect([f.arrived, f.s], [true, rute.lengde]);

    final n = ny();
    n.onPosition(fix(0, 800, v: 0, moving: false), at: at(0));
    n.step(at(.5));
    n.arrive(distanceM: 2000, at: at(.5));
    final g = n.step(at(3));
    expect(g.s, closeTo(800, .5));
    // No more positions are drawn after the arrival.
    n.onPosition(fix(3, 900), at: at(3.1));
    expect(n.step(at(4)).s, closeTo(800, .5));
  });

  test('Ægil on the spot: breathing standing, the bob riding, the lines from a quarter of cruise, the 12° turn', () {
    final pos = AegilPositur();
    MotionFrame ramme(double v, {bool stale = false}) => MotionFrame(s: 0, v: v, cruise: cruise, inMotion: !stale && v > .12 * cruise, stale: stale, lost: false, alpha: 1, offRoute: false, arrived: false);
    for (var i = 0; i < 120; i++) {
      pos.oppdater(dt: 1 / 60, t: i / 60, f: ramme(cruise), kjoretoy: Kjoretoy.sykkel, skjermDx: .1);
    }
    expect(pos.lean, closeTo(0, .1));
    expect(pos.linjer, greaterThan(.9));
    expect(pos.venstre, isTrue); // 0.1 < sin 12°: no turn yet
    pos.oppdater(dt: 1 / 60, t: 2, f: ramme(cruise), kjoretoy: Kjoretoy.sykkel, skjermDx: .3);
    expect(pos.venstre, isFalse);
    for (var i = 0; i < 120; i++) {
      pos.oppdater(dt: 1 / 60, t: 3 + i / 60, f: ramme(0), kjoretoy: Kjoretoy.sykkel);
    }
    expect(pos.lean, closeTo(-3.5, .1));
    expect(pos.linjer, lessThan(.05));
    expect(pos.hopp.abs(), lessThanOrEqualTo(.95)); // breathing: 0.9 dp
    expect(AegilPositur.kile(30, framme: false), closeTo(.95 * 25 / 40, 1e-9));
    expect([AegilPositur.kile(4, framme: false), AegilPositur.kile(100, framme: true)], [0, 0]);
    final (andel, dx, dy) = AegilPositur.svingInn(igjenDp: 0, zoom: 17, svingDp: 42);
    expect([andel, dx, dy], [1, -42, 3]);
    expect(AegilPositur.svingInn(igjenDp: 0, zoom: 12, svingDp: 42).$1, 0);
  });
}
