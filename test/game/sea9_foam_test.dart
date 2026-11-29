import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aerend_customer/game/fjordlopet/render/lopet_atlas9.dart';
import 'package:aerend_customer/game/fjordlopet/render/lopet_look.dart';
import 'package:aerend_customer/game/fjordlopet/render/lopet_sea9.dart';
import 'package:flutter_test/flutter_test.dart';

/// Design (9) 1:1 (2026-11-24, emulator): a ring or streak stamped into the foam map fades away within seconds, as the
/// design's (`max(t − 0.0055·dt, 0) · 0.985^dt`); under Impeller the colour-matrix fade did nothing and every stamp stayed.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  LopetAtlas9.googleFont = false;

  test('a stamp fades out of the foam map', () async {
    final a = await LopetAtlas9.build(density: 2);
    final s = LopetSea9((await LopetSea9.load())!, LopetMode.kveld);
    Future<int> maxRed() async {
      final d = (await s.foamImage!.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      var mx = 0;
      for (var k = 0; k < d.lengthInBytes; k += 4) {
        if (d.getUint8(k) > mx) mx = d.getUint8(k);
      }
      return mx;
    }

    s.stamp(a.id('ringS'), 64, 256, 1, 1, 1);
    s.updateFoam(1, atlas: a.image, src: a.src, geo: a.geo, density: a.density, on: true);
    expect(await maxRed(), greaterThan(150));
    for (var i = 0; i < 240; i++) {
      s.updateFoam(1, atlas: a.image, src: a.src, geo: a.geo, density: a.density, on: true);
    }
    expect(await maxRed(), lessThanOrEqualTo(3), reason: 'gone after 4 s at 60 Hz');
    // A new run starts on clean water.
    s.stamp(a.id('ringS'), 64, 256, 1, 1, 1);
    s.updateFoam(1, atlas: a.image, src: a.src, geo: a.geo, density: a.density, on: true);
    s.clearFoam();
    expect(s.foamImage, isNull);
    s.dispose();
    a.dispose();
  });

  test('Gamification Step 3: stamps reuse their arrays — many frames of many stamps, the map still fades right', () async {
    final a = await LopetAtlas9.build(density: 2);
    final s = LopetSea9((await LopetSea9.load())!, LopetMode.dag);
    for (var f = 0; f < 30; f++) {
      for (var k = 0; k < LopetSea9.stampCap + 10; k++) {
        s.stamp(a.id('prikk'), (k * 7) % 128 + .5, (k * 13) % 512 + .5, .5, .5, .4);
      }
      s.updateFoam(1, atlas: a.image, src: a.src, geo: a.geo, density: a.density, on: true);
    }
    final d = (await s.foamImage!.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    var mx = 0;
    for (var k = 0; k < d.lengthInBytes; k += 4) {
      if (d.getUint8(k) > mx) mx = d.getUint8(k);
    }
    expect(mx, greaterThan(50), reason: 'the stamps are in the map');
    s.dispose();
    a.dispose();
  });

  test('Gamification Step 3: the water is drawn at the design\'s min(2, DPR) pixels per point', () async {
    final s = LopetSea9((await LopetSea9.load())!, LopetMode.dag);
    final tr = Float32List(8), ob = Float32List(48), rp = Float32List(32);
    void mal(double dpr) {
      LopetSea9.dpr = dpr;
      final rec = ui.PictureRecorder();
      s.paint(ui.Canvas(rec), const ui.Size(39, 84), vs: .75, t: 0, m: 16, by: 60, vf: 0, zF: 0, fr: 0, baat: 1, dod: 0, rolig: false, clouds: true, regn: 0, edge: 4, kjol: const [0, 0, 0, 0], trail: tr, obs: ob, rip: rp);
      rec.endRecording().dispose();
    }

    mal(3);
    expect(LopetSea9.pxPerPt, 2, reason: 'capped at 2, as the design');
    mal(1.5);
    expect(LopetSea9.pxPerPt, 1.5);
    LopetSea9.dpr = 1;
    s.dispose();
  });

  test('Gamification Step 11: the map is flattened every 30 frames — the same pixels, and no chain as long as the run', () async {
    final a = await LopetAtlas9.build(density: 2);
    final p = (await LopetSea9.load())!;
    Future<List<int>> spill(int flatEtter) async {
      LopetSea9.flatEtter = flatEtter;
      final s = LopetSea9(p, LopetMode.dag);
      var maks = 0;
      for (var f = 0; f < 150; f++) {
        if (f % 5 == 0) s.stamp(a.id('ringS'), 20.0 + f % 90, 40.0 + (f * 3) % 400, 1, 1, .8);
        s.updateFoam(1, atlas: a.image, src: a.src, geo: a.geo, density: a.density, on: true);
        if (s.kjede > maks) maks = s.kjede;
        await Future<void>.delayed(Duration.zero); // lets a flattening finish, as frames do
      }
      for (var k = 0; k < 20 && s.kjede > 40; k++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      final d = (await s.foamImage!.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List().toList();
      if (flatEtter == 30) expect(maks, lessThan(60), reason: 'the chain stays short');
      s.dispose();
      return d;
    }

    final flat = await spill(30);
    final kjede = await spill(1 << 30);
    LopetSea9.flatEtter = 30;
    var diff = 0;
    for (var k = 0; k < flat.length; k++) {
      final d = (flat[k] - kjede[k]).abs();
      if (d > diff) diff = d;
    }
    expect(diff, lessThanOrEqualTo(1), reason: 'flattening does not change the map');
    a.dispose();
  });
}
