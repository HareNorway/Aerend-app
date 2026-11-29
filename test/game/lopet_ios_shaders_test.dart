import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aerend_customer/game/fjordlopet/render/lopet_look.dart';
import 'package:aerend_customer/game/fjordlopet/render/lopet_sea9.dart';
import 'package:flutter_test/flutter_test.dart';

/// Gamification plan Step 3: the iOS twins of the water shaders (`*_ios.frag`, every uniform packed in one vec4 array
/// because Metal allows 31 buffer arguments — the plain shaders never compiled on an iPhone) draw exactly what the
/// plain shaders draw from the same floats, and they are up to date with the plain ones.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    LopetSea9.ios = null;
    LopetSea9.resetForTest();
    LopetSea9.dpr = 1;
  });

  test('the twins are generated from the current shaders', () {
    final r = Process.runSync('dart', ['run', 'tool/lopet_ios_shaders.dart', '--check']);
    expect(r.exitCode, 0, reason: '${r.stderr}');
  });

  test('each twin has one float uniform (one Metal buffer), the plain shaders keep separate ones', () {
    int floats(String f) => File(f).readAsLinesSync().where((l) => RegExp(r'^uniform\s+(float|vec[234])\s').hasMatch(l.trim())).length;
    expect(floats('shaders/lopet_sjo9_ios.frag'), 1);
    expect(floats('shaders/lopet_lav9_ios.frag'), 1);
    expect(floats('shaders/lopet_sjo9.frag'), greaterThan(30), reason: 'Android stays as it was (arrays broke under Impeller there)');
  });

  Future<Uint8List> pixels(ui.Image img) async => (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();

  Future<List<LopetSea9>> pair(LopetMode mode) async {
    final out = <LopetSea9>[];
    for (final ios in [false, true]) {
      LopetSea9.resetForTest();
      LopetSea9.ios = ios;
      final p = await LopetSea9.load();
      final l = await LopetSea9.loadLav();
      expect(p, isNotNull, reason: 'ios=$ios');
      final s = LopetSea9(p!, mode, lav: l);
      await s.makeLavTex();
      out.add(s);
    }
    return out;
  }

  Float32List filled(int n, double Function(int) f) => Float32List.fromList([for (var i = 0; i < n; i++) f(i)]);

  test('the water: the same pixels from the plain shader and the iOS twin (Dag and Kveld, objects, ripples, wake)', () async {
    for (final mode in [LopetMode.dag, LopetMode.kveld]) {
      final ss = await pair(mode);
      final tr = filled(8, (i) => 100 + 20.0 * i);
      // Three objects (x, y, half w, half h), the rest empty; two ripples (x m, z m, age, strength).
      final ob = filled(48, (i) => i < 12 ? [60.0, 80.0, 18.0, 10.0, 140.0, 40.0, 30.0, 8.0, 100.0, 140.0, 12.0, 12.0][i] : 0);
      final rp = filled(32, (i) => i < 8 ? [1.0, 2.0, .8, .6, -2.0, 4.0, 1.5, .4][i] : 0);
      final imgs = <Uint8List>[];
      for (final s in ss) {
        final rec = ui.PictureRecorder();
        s.paint(ui.Canvas(rec), const ui.Size(48, 96),
            vs: .75, t: 12.5, m: 16, by: 70, vf: .4, zF: 123.456, fr: .3, baat: 1, dod: 0, rolig: false, clouds: true, regn: 0, edge: 6,
            kjol: const [.5, .94, .8, 1], trail: tr, obs: ob, rip: rp);
        final img = rec.endRecording().toImageSync(48, 96);
        imgs.add(await pixels(img));
        img.dispose();
        s.dispose();
      }
      var bright = 0;
      for (var k = 0; k < imgs[0].length; k += 4) {
        if (imgs[0][k] + imgs[0][k + 1] + imgs[0][k + 2] > 60) bright++;
      }
      expect(bright, greaterThan(imgs[0].length ~/ 8), reason: '$mode: the water is drawn, not blank');
      expect(imgs[1], imgs[0], reason: '$mode: the twin reads every uniform as the plain shader does');
    }
  });

  test('Lav: the same pixels from the plain shader and the iOS twin', () async {
    final ss = await pair(LopetMode.dag);
    final tr = filled(8, (i) => 90 + 15.0 * i);
    final ob = filled(48, (i) => i < 8 ? [50.0, 60.0, 16.0, 9.0, 120.0, 30.0, 24.0, 8.0][i] : 0);
    final imgs = <Uint8List>[];
    for (final s in ss) {
      final rec = ui.PictureRecorder();
      final ok = s.paintLav(ui.Canvas(rec), const ui.Size(48, 96), t: 3, m: 16, by: 70, vf: .2, zF: 77.7, fr: .4, baat: 1, dod: 0, edge: 6, trail: tr, obs: ob);
      expect(ok, isTrue);
      final img = rec.endRecording().toImageSync(48, 96);
      imgs.add(await pixels(img));
      img.dispose();
      s.dispose();
    }
    expect(imgs[1], imgs[0]);
  });
}
