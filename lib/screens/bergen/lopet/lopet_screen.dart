import 'dart:async';
import 'dart:math' as math;
import 'dart:io' show Platform;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'package:package_info_plus/package_info_plus.dart';

import '../../../game/fjordlopet/haptics/game_haptics.dart';
import '../../../game/fjordlopet/haptics/haptikk_lab.dart';
import '../../../game/fjordlopet/haptics/haptikk_moenster.dart';
import '../../../game/fjordlopet/input/lopet_input.dart';
import '../../../game/fjordlopet/lopet_lyd.dart';
import '../../../game/fjordlopet/nearest_goal.dart';
import '../../../game/fjordlopet/render/lopet_atlas9.dart';
import '../../../game/fjordlopet/render/lopet_look.dart';
import '../../../game/fjordlopet/render/lopet_loop.dart';
import '../../../game/fjordlopet/render/lopet_quality.dart';
import '../../../game/fjordlopet/render/lopet_scene9.dart';
import '../../../game/fjordlopet/render/lopet_sea9.dart';
import '../../../game/fjordlopet/render/lopet_ytelse.dart';
import '../hjem/hjem_hero.dart';
import '../hjem/hjem_harness.dart' show HjemHarness;
import '../../common/auth/launch/lf_css.dart' show LfFrame;
import '../../../game/fjordlopet/sim/engine.dart';
import '../kit/bergen_kit.dart';
import '../kit/bergen_bakt.dart' show BergenBakt;
import '../kit/bergen_perf.dart' show BergenPerf;
import '../../../services/lopet_utboks.dart';
import 'lopet_copy.dart';
import 'lopet_kart9.dart';
import 'lopet_liste.dart';
import 'lopet_vibrasjon.dart';
import 'lopet_kai.dart';
import 'lopet_hud_fx.dart';
import '../kit/ae_mynt.dart' show AeMynt;
import 'lopet_data.dart';
import '../../../utils/shared_pref_utill.dart' show prefGetBoolOr, prefSetBool;

enum _Fase { start, spill, pause, slutt }

/// Points plan Step 7 (game spec §4, §5.2, §6.3, §7, §12, §15): Fjordløpet — the start screen at the quay, the run,
/// the pause and the end of the run, with the delivery strip on every screen.
///
/// The delivery always wins: the strip shows the order's stage, window and the courier's minutes, and a tap pauses and
/// opens Sporing; the courier at the door ends a run (its distance counts); a card, a call or message, any CRITICAL
/// notification and the app going to the background pause it, and it resumes with 3 · 2 · 1. No new run once the
/// courier is within two minutes. Runs are recorded tick by tick and kept on the phone for Step 8 to submit.
class LopetScreen extends StatefulWidget {
  const LopetScreen({super.key, this.orderId, this.api, this.haptics, this.pollEvery = const Duration(seconds: 6), this.tilSporingEtter = const Duration(milliseconds: 1500), this.fraSporing});

  final int? orderId;
  final LopetApi? api;

  /// Opened from Sporing (route argument `fra: sporing`): «Til sporing» goes back. From Hjem, Utforsk or Ægil it opens
  /// Sporing in the quay's place (T3 GAM-D05: at the door the app went back to Hjem instead of Sporing).
  final bool? fraSporing;

  /// The game's haptics (tests pass one with a fake channel); the screen makes its own otherwise.
  final GameHaptics? haptics;
  final Duration pollEvery;

  /// After the courier reached the door, how long the end card stays before Sporing (spec T6).
  final Duration tilSporingEtter;

  /// Fjordløpet v1.3 plan Step 9 (spec §12.2): from «Sett seil» the picture moves into play in at most 0.6 s — when
  /// Home's scene is there to move (widget tests start at once unless a test sets [overgangTest]).
  // Design 21 Nov plan Step 9: the design's Bølge — 0.6 s with a wave front sweeping up from the bottom.
  static Duration get overgang => overgangTest ?? (hjemScene ? const Duration(milliseconds: 600) : Duration.zero);
  static Duration? overgangTest;

  /// The start screen sits on Home's Bryggen and Vågen scene (the same widget). Off in widget tests (FLUTTER_TEST):
  /// the scene's shaders and live mirror are not there; a plain backdrop of the same height stands in.
  static bool hjemScene = !Platform.environment.containsKey('FLUTTER_TEST');

  @override
  State<LopetScreen> createState() => _LopetScreenState();
}

class _LopetScreenState extends State<LopetScreen> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  // Gamification plan Step 0 (§4 `lopet_ref.py`): the shooter's fixed state (debug/profile only).
  late final Map<String, dynamic>? _h = kReleaseMode || widget.api != null ? null : HjemHarness.lopet;
  late final LopetApi _api = widget.api ?? (_h?['state'] is Map ? _LopetHarnessApi(Map<String, dynamic>.from(_h!['state'] as Map)) : LopetApi());
  bool _hGjort = false;
  int _frysK = 0;
  int? _frysTil;
  late final Ticker _ticker;
  StreamSubscription<LopetSignal>? _sig;
  Timer? _poll;
  Timer? _nedtelling;

  int _orderId = 0;
  bool _fraSporing = false;
  LopetState? _s;
  bool _laster = true;
  bool _stengt = false;
  _Fase _fase = _Fase.start;

  // Fjordløpet v1.3 plan Step 5 (spec §12.2–12.4): the fixed-step loop, the atlas, the flags and the frame numbers.
  FjordLoop? _loop;
  LopetAtlas9? _atlas;
  bool _atlasLaster = false;
  final LopetFlags9 _flags = LopetFlags9();
  final FramePerf _perf = FramePerf();

  // Fjordløpet v1.3 plan Step 9 (spec §12.2, §12.5, §12.6): the quality level, the shader water, the particle pool,
  // Home's sea mode and Ægil's back for the boat sprite — all made when the session opens.
  LopetQuality? _q;
  LopetSea9? _water;
  final LopetFx9 _fx = LopetFx9();
  late final LopetMode _mode = switch (_h?['modus']) { 'dag' => LopetMode.dag, 'kveld' => LopetMode.kveld, 'regn' => LopetMode.regn, _ => LopetLook.now() };
  final ValueNotifier<int> _kaiTikk = ValueNotifier<int>(0);
  Timer? _kaiTimer;
  bool _overgang = false; // the ≤ 0.6 s move from the quay into play
  final ValueNotifier<LopetState?> _sVn = ValueNotifier<LopetState?>(null);
  final ValueNotifier<String> _perfTekst = ValueNotifier<String>('');
  Timer? _krasjTimer;
  String? _appVersion;
  String? _token;
  int _startetMs = 0;
  static const bool _perfOverlay = bool.fromEnvironment('LOPET_PERF');

  // Gamification plan Step 1 (GD3, GD9, design `ytelseRamme`): the frame meter, shown when switched on (Vilkår,
  // long-press the title 2 s) or forced by LOPET_PERF; the run's interval summary goes with its `perf`.
  final LopetYtelse _yt = LopetYtelse();
  bool _ytelsePaa = LopetYtelse.paa;
  Duration? _sistVsync, _sistMalt;
  double _runT0Ms = 0, _ytVist = 0;
  final Stopwatch _skript = Stopwatch();
  static final Stopwatch _klokke = Stopwatch()..start();
  static double get _naaMs => _klokke.elapsedMicroseconds / 1000;
  Timer? _ytelseHold;

  // Fjordløpet v1.3 plan Step 6 (spec §12.1, §4.6): flashes on the water, the near-miss zoom, the end screen's lines.

  // Gamification plan Step 4: the design's texts and flights in a run (pop, floating texts, crates to the gauge, Ægil),
  // on the game's clock; the gauge's fields and the points' target are measured once at the start, as the design's
  // `hudMaal`.
  late final LopetHudFx _hud = LopetHudFx(naa: () => LopetScene9.klokke?.call() ?? DateTime.now().microsecondsSinceEpoch / 1000.0);
  final GlobalKey _meterKey = GlobalKey(), _maalerKey = GlobalKey(), _feltKey = GlobalKey();
  final ScrollController _sluttScroll = ScrollController();
  FjordLoop? _forhand; // the run drawn beneath the quay's wave
  // The overlay's own repaints while the game's ticker is stopped (the crash freeze, a pause): the design's texts and
  // Ægil play on (review 2026-11-29).
  final ValueNotifier<int> _hudTikk = ValueNotifier(0);
  Timer? _hudPumpe;
  int _sistMeter = 0;
  List<Offset> _maalerFelt = const [];
  Offset _poengMaal = const Offset(60, 70);
  ui.Image? _aegGlad, _aegLei;
  /// T3 Vivo: «Tap left or right to steer» on the first runs, until a run gets past the first obstacle.
  final ValueNotifier<bool> _styrHint = ValueNotifier(false);
  static const _styrHintPref = 'lopetStyrHintLaert';
  final ValueNotifier<double> _zoom = ValueNotifier<double>(1);
  Timer? _zoomTimer;
  int? _forBesteRun;
  bool _rekordVist = false;
  int _porterVist = 0;
  int _ordrePoeng = 0;
  FjordGoal? _sluttMaal;

  String? _pauseGrunn; // manuell | bakgrunn | trenger (a courier call or message, a CRITICAL push) | kort (a card for the customer)
  String? _trengerSett; // the needs-you card that already paused a run
  Timer? _doraTimer;
  String? _sluttToken; // the token of the run on the end card
  String? _sluttMaalServer; // the server's nearest goal for that run, once it answered
  // The state as the run ended. The end card adds this run to its badge progress; the 6 s poll's newer state already
  // counts the run once the server has it, so that one would count it twice (T3 GAM-E03).
  LopetState? _sluttS;
  int? _teller;

  FjordResult? _res;

  /// Design 21 Nov plan Step 7: how many places win from Premiehylla (the ladder's voucher prizes), for the tile.
  int? _toppVinner;

  bool _premieHentet = false;
  String _sluttGrunn = 'kollisjon'; // kollisjon | ved_dora
  int _sluttPoeng = 0;
  int? _sluttFraRekord;
  bool _sluttRekord = false;
  bool _lyd = false;
  final LopetLyd _lyder = LopetLyd();

  // Fjordløpet haptics plan Step 4: every haptic of the game goes through GameHaptics (spec §6), next to the sound.
  late final GameHaptics _hap = widget.haptics ?? GameHaptics.felles;
  bool _rivalForbi = false;
  bool _ukeForbi = false;
  // Step 5: the knock for «Budet er to minutter unna» waits for the run (DH9) and, after a collision, for a touch.
  bool _snartSett = false;
  bool _bankVenter = false;
  bool _bonusVist = false;
  String? _sistLosgrad;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    WidgetsBinding.instance.addObserver(this);
    _sig = LopetSignaler.stream.listen(_onSignal);
    LopetUtboks.onSvar = _svar;
    unawaited(_hap.prepare());
    unawaited(PackageInfo.fromPlatform().then((i) => _appVersion = i.version, onError: (_) => null));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_orderId == 0) {
      final hOrdre = ((_h?['state'] as Map?)?['session'] as Map?)?['order_id'];
      _orderId = widget.orderId ?? (hOrdre is num ? hOrdre.toInt() : null) ?? int.tryParse(BergenRoutes.argsOf(context)['order_id'] ?? '') ?? 0;
      _fraSporing = widget.fraSporing ?? BergenRoutes.argsOf(context)['fra'] == 'sporing';
      _hent();
      unawaited(LopetUtboks.send()); // runs left over from an offline session
      _poll = Timer.periodic(widget.pollEvery, (_) => _hent(stille: true));
    }
    // Fjordløpet v1.3 plan Step 5 (spec §12.2): a covered screen stops the run, as the background does.
    final dekket = !TickerMode.of(context); // same value as valuesOf(context).enabled, which needs Flutter ≥ 3.38
    if (dekket && _fase == _Fase.spill) _pause('dekket');
    // Haptics plan Step 4: covered, nothing plays (also during the freeze after a collision, which is not paused).
    if (dekket) {
      _hap.hold(true);
    } else if (_fase != _Fase.pause) {
      _hap.hold(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sig?.cancel();
    if (LopetUtboks.onSvar == _svar) LopetUtboks.onSvar = null;
    _poll?.cancel();
    _nedtelling?.cancel();
    _krasjTimer?.cancel();
    _doraTimer?.cancel();
    // Leaving mid-run (the route replaced, the app closing the screen): the run is kept and its token spent.
    if ((_fase == _Fase.spill || _fase == _Fase.pause) && _token != null) unawaited(_avslutt('forlatt', vis: false));
    _kaiTimer?.cancel();
    _kaiTikk.dispose();
    _ticker.dispose();
    _perf.stop();
    _loop?.dispose();
    if (LopetSjokortStor.atlas == _atlas) LopetSjokortStor.atlas = null;
    _atlas?.dispose();
    _water?.dispose();
    _aegGlad?.dispose();
    _aegLei?.dispose();
    _sluttScroll.dispose();
    _forhand?.dispose();
    _forhand = null;
    _hudPumpe?.cancel();
    _hudTikk.dispose();
    _hud.dispose();
    _sVn.dispose();
    _perfTekst.dispose();
    _ytelseHold?.cancel();
    BergenPerf.settKai(false);
    if (_h != null) {
      FjordLoop.autopilot = null;
      LopetScene9.klokke = null;
    }
    _zoomTimer?.cancel();
    _styrHint.dispose();
    unawaited(_lyder.dispose());
    // The shared instance outlives the screen: stopped, and free to play elsewhere.
    _hap
      ..stop()
      ..hold(false)
      ..newRun();
    _zoom.dispose();
    super.dispose();
  }

  // ── session ──────────────────────────────────────────────────────────────

  Future<void> _hent({bool stille = false}) async {
    final s = _orderId > 0 ? await _api.state(_orderId) : null;
    if (!mounted) return;
    if (s != null) {
      // Haptics plan Step 7 (DH8, TH12): the policies apply at every state read — no release needed.
      _hap.setPolicy(enabled: s.hapticsEnabled, scale: s.hapticsScale);
      _rundtHaptikk(s);
    }
    // Fjordløpet v1.3 plan Step 5: offline or a timeout is not the window closing — the run goes on (spec §12).
    if (s == null && _api.lastOffline) {
      if (_laster) setState(() => _laster = false);
      return;
    }
    if (s != null && (_fase == _Fase.spill || _fase == _Fase.pause)) {
      // During a run the tree is not rebuilt: the strip listens on its own.
      _s = s;
      _sVn.value = s;
      _settLyd(s.soundOn);
      final trenger = s.delivery['needs_you'];
      if ((s.delivery['state'] ?? '') == 'arrived_customer') {
        _vedDora();
      } else if (trenger is String && trenger.isNotEmpty && trenger != _trengerSett) {
        _trengerSett = trenger;
        // A card that needs the customer's answer (spec §7), once per card: a delay or problem notice from the store or
        // Ærend, not a courier message, so «Ærendet ditt trenger deg» (T3 GAM-D03).
        _pause('kort');
      }
      return;
    }
    if (s == null) {
      // The window closed: the courier is at the door, or the order was delivered or cancelled.
      if (_fase == _Fase.spill || _fase == _Fase.pause) {
        _vedDora();
      }
      setState(() {
        _laster = false;
        _stengt = true;
      });
      LopetPort.status.value = null;
      return;
    }
    final hNivaa = _h?['nivaa'];
    // The shooter's level is forced: it never drops and is never stored.
    _q ??= hNivaa != null ? LopetQuality(tvungen: LopetNivaaX.parse(hNivaa, LopetNivaa.high)) : LopetQuality.fromState(s.quality);
    setState(() {
      _s = s;
      _laster = false;
      _stengt = false;
      _settLyd(s.soundOn);
    });
    _sVn.value = s;
    _byggAtlas(s);
    LopetPort.status.value = LopetInngang(orderId: s.orderId, runsLeft: _igjen);
    if ((s.delivery['state'] ?? '') == 'arrived_customer' && (_fase == _Fase.spill || _fase == _Fase.pause)) {
      _vedDora();
    }
  }

  /// Runs left on this phone: the session's tokens not yet played here (a run is never played twice on one token).
  int get _igjen {
    final s = _s;
    if (s == null || s.noNewRun) return 0;
    return LopetLager.ledige(s).length;
  }

  // ── the run ──────────────────────────────────────────────────────────────

  /// The atlas is made when the session opens, before «Sett seil» (spec §12.2): nothing decodes during a run. Design
  /// (9) 1:1 plan D1: the design's own atlas, with the gate labels, flags, landmark tags and the customer's hull drawn in.
  Future<void> _byggAtlas(LopetState s) async {
    if (_atlas != null || _atlasLaster) return;
    _atlasLaster = true;
    try {
      final dpr = WidgetsBinding.instance.platformDispatcher.views.first.devicePixelRatio;
      LopetSea9.dpr = dpr;
      final program = await LopetSea9.load();
      final lm = <int, String>{};
      for (final l in s.landmarks) {
        final id = _lmId[l['k']];
        if (id == null) continue;
        final n = s.landmarkName('${l['k']}') ?? '';
        lm[id] = n.isEmpty ? n : n[0].toUpperCase() + n.substring(1);
      }
      final a = await LopetAtlas9.build(
        density: dpr.clamp(2.0, 3.0).toDouble(),
        mode: _mode,
        level: _nivaa(s.boat),
        labels: LopetCopy.porter,
        flags: [LopetCopy.dinBesteKort, s.rival?.name ?? '', LopetCopy.ukensBeste],
        ghost: LopetCopy.dinBesteKort,
        name: s.boatName ?? '',
        landmarks: lm,
      );
      if (!mounted) {
        a.dispose();
        return;
      }
      // A shader that does not load means Low for the session (spec §12.5, T32).
      if (program == null) {
        _q?.markShaderFailed();
      } else {
        final w = _water ??= LopetSea9(program, _mode, lav: await LopetSea9.loadLav());
        await w.makeLavTex();
      }
      if (mounted) unawaited(_varm(a, s));
      if (_aegGlad == null) unawaited(_lastAegil(dpr));
      LopetSjokortStor.atlas = a;
      setState(() => _atlas = a);
      _harnessGo();
    } catch (_) {
      // Without an atlas the field draws only the water (the run itself does not depend on it).
    } finally {
      _atlasLaster = false;
    }
  }

  /// Gamification plan Step 4: Ægil glad and sorry for the run (the design's `aegil-s/explore.png` and `sorry.png`), decoded
  /// once at the quay at the size drawn (58 px wide).
  Future<void> _lastAegil(double dpr) async {
    Future<ui.Image?> last(String a) async {
      try {
        final data = await rootBundle.load(a);
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(), targetWidth: (58 * dpr).round());
        final img = (await codec.getNextFrame()).image;
        codec.dispose();
        return img;
      } catch (_) {
        return null;
      }
    }

    final g = await last('assets/images/aegil/explore.png'), l = await last('assets/images/dashboard/sorry.png');
    if (!mounted) {
      g?.dispose();
      l?.dispose();
      return;
    }
    setState(() {
      _aegGlad = g;
      _aegLei = l;
    });
  }

  /// Gamification Step 3 (design `glVarm`, H4): while the quay shows, one real frame of the field is drawn off screen at
  /// each level (Høy, Middels, Lav), so every pipeline the run uses — the water and Lav shaders, the foam map's blend
  /// modes, the sprite batch — is compiled and its first image made before «Sett seil», not in the run's first frames.
  /// Not in widget tests: flutter_tester draws the shader on the CPU (T35). Only the levels the phone may use (the cap);
  /// the frames are painted at once (no await between them, so a run started meanwhile never shares the foam map with
  /// it) and then rasterized with `Picture.toImage`, which always draws (a `toImageSync` image disposed at once may be
  /// dropped before it is drawn — review 2026-11-29).
  Future<void> _varm(LopetAtlas9 a, LopetState s) async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    final sz = MediaQuery.sizeOf(context);
    if (sz.isEmpty) return;
    final cap = _water == null ? LopetNivaa.low : (_q?.cap ?? LopetNivaa.high);
    final nivaaer = [for (final l in const [LopetNivaa.high, LopetNivaa.medium, LopetNivaa.low]) if (l.index <= cap.index) l];
    final bilder = <ui.Picture>[];
    final loop = FjordLoop(FjordSim(s.course, 'none'));
    try {
      for (final lvl in nivaaer) {
        final p = LopetScene9(
          loop: loop,
          atlas: a,
          sea: _water,
          fx: LopetFx9(),
          flags: LopetFlags9(),
          milestones: s.milestones,
          mode: _mode,
          level: _nivaa(s.boat),
          rolig: false,
          quality: LopetQuality(tvungen: lvl, lagre: false),
          landmarks: s.landmarks,
        );
        for (var f = 0; f < 2; f++) {
          loop.frame(Duration(microseconds: 16667 * f));
          final rec = ui.PictureRecorder();
          p.paint(Canvas(rec), sz);
          bilder.add(rec.endRecording());
        }
      }
    } catch (_) {
      // A warm-up that fails changes nothing: the run compiles on its first frame, as before.
    } finally {
      loop.dispose();
      // The pictures keep their own references to the foam and water images; the sea starts the run clean.
      _water?.clearFoam();
    }
    final w = math.max(1, (sz.width * .25).round()), h = math.max(1, (sz.height * .25).round());
    for (final b in bilder) {
      try {
        (await b.toImage(w, h)).dispose();
      } catch (_) {}
      b.dispose();
    }
  }

  static const Map<String, int> _lmId = {'naust': 0, 'kran': 1, 'fyr': 2, 'akvariet': 3, 'festningen': 4, 'seilskute': 5, 'verftet': 6, 'sjobad': 7};

  /// The play field for [loop] (Design (9) 1:1: the design's scene); also behind the end of a run, frozen.
  LopetScene9 _felt(FjordLoop loop, LopetAtlas9 atlas, LopetState s, bool rolig) => LopetScene9(
        loop: loop,
        atlas: atlas,
        sea: _water,
        fx: _fx,
        flags: _flags,
        milestones: s.milestones,
        mode: _mode,
        level: _nivaa(s.boat),
        vimpel: _pyntId(s.equipped['pennant']),
        kjol: _pyntId(s.equipped['wake']),
        figur: _pyntId(s.equipped['figurehead']),
        rolig: rolig,
        quality: _q,
        landmarks: s.landmarks,
      );

  /// Design (9) 1:1 plan Step 5 («Fjordløpet · Slutt på seilas»): the end of the run over the frozen field, under the
  /// design's veil (rgba(8,26,33) .5 → .84 → .95).
  Widget _sluttOverFelt() {
    // The frozen field and the veil are drawn edge to edge behind (_feltLag).
    return Stack(
      children: [
        Positioned.fill(child: Padding(padding: const EdgeInsets.only(top: 58), child: _Inn(ms: 260, child: _slutt()))),
      ],
    );
  }

  /// The level boats (spec §5.7) as the design's levels: robåt Bronse, robåt med vimpel Sølv, snekke Gull, egen båt Platina.
  static String _nivaa(String boat) => switch (boat) { 'vimpel' => 'Sølv', 'snekke' => 'Gull', 'egen' => 'Platina', _ => 'Bronse' };

  /// The equipped cosmetics as the design's ids (pennant gull|striper, wake mint|gull, figurehead brygga|stjerne).
  static String _pyntId(String? item) => switch (item) {
        'pennant_gull' => 'gull',
        'pennant_stripes' => 'striper',
        'wake_mint' => 'mint',
        'wake_gull' => 'gull',
        'figurehead_bryggen' => 'brygga',
        'figurehead_star' => 'stjerne',
        _ => '',
      };

  /// «Sett seil»: the quay moves up and the play view comes in (at most 0.6 s, spec §12.2), then the run starts.
  /// Gamification plan Step 0: the shooter's screen once the atlas is made — a sheet, or a run stepped one tick per
  /// frame (the field's clock follows the ticks) to `tikk`, then held there, paused or counting down.
  void _harnessGo() {
    final h = _h, s = _s;
    if (h == null || _hGjort || s == null) return;
    _hGjort = true;
    final skjerm = '${h['skjerm'] ?? 'start'}';
    // Screens (the quay, a sheet): the shooter's marker once the route and the sheet have settled.
    if (const {'start', 'vilkaar', 'pynt', 'liste', 'kart'}.contains(skjerm)) {
      Timer(const Duration(milliseconds: 1500), () {
        if (mounted) HjemHarness.lopetHoldt(0);
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      switch (skjerm) {
        case 'vilkaar':
          _vilkaar();
        case 'pynt':
          _pynt();
        case 'liste':
          LopetListe.vis(context, s: s);
        case 'kart':
          LopetSjokortStor.vis(context, s, LopetLager.beste(s.week) ?? s.personalBestM ?? 0);
        case 'spill' || 'pause' || 'nedtelling' || 'slutt':
          _fx.reseed((h['seed'] as num?)?.toInt() ?? 7);
          FjordLoop.autopilot = [
            for (final p in (h['autopilot'] as List?) ?? const [])
              for (final v in p as List) (v as num).toInt(),
          ];
          _frysTil = skjerm == 'slutt' ? null : (h['tikk'] as num?)?.toInt() ?? 0;
          _frysK = 0;
          LopetScene9.klokke = () => 1.0e9 + _frysK * 16.667;
          _settSeil();
      }
    });
  }

  void _frysHold() {
    final h = _h;
    if (h == null) return;
    final skjerm = '${h['skjerm']}';
    if (skjerm == 'pause' || skjerm == 'nedtelling') _pause('manuell');
    if (skjerm == 'nedtelling') setState(() => _teller = (h['teller'] as num?)?.toInt() ?? 3);
  }

  void _settSeilMedOvergang() {
    final s = _s;
    if (s == null || s.noNewRun || LopetLager.ledige(s).isEmpty || _overgang) return;
    if (MediaQuery.of(context).disableAnimations || LopetScreen.overgang == Duration.zero) {
      _settSeil();
      return;
    }
    _forhand?.dispose();
    _forhand = FjordLoop(FjordSim(s.course, 'none'));
    setState(() => _overgang = true);
    Future<void>.delayed(LopetScreen.overgang, () {
      if (!mounted) return; // dispose() has disposed the preview
      _forhand?.dispose();
      _forhand = null;
      setState(() => _overgang = false);
      // Covered or in the background meanwhile: stay on the quay (review 2026-11-30).
      final ls = WidgetsBinding.instance.lifecycleState;
      if (ls != null && ls != AppLifecycleState.resumed) return;
      _settSeil();
    });
  }

  void _settSeil() {
    final s = _s;
    if (s == null || s.noNewRun) return;
    final ledige = LopetLager.ledige(s);
    if (ledige.isEmpty) return;
    _loop?.dispose();
    // From the second run of the week the ghost of the best verified run sails along (spec §5.5).
    final g = s.ghost;
    final loop = g == null
        ? FjordLoop(FjordSim(s.course, _perkFor(s, ledige.first)))
        : FjordLoop(FjordSim(s.course, _perkFor(s, ledige.first)), ghost: FjordSim(s.course, g.perk), ghostTicks: g.ticks, ghostInputs: g.inputs);
    final best = LopetLager.beste(s.week) ?? s.personalBestM;
    _flags
      ..bestMm = best == null ? -1 : best * 1000.0
      ..weekMm = s.weekBestM == null || s.weekBestM == best ? -1 : s.weekBestM! * 1000.0
      ..rivalMm = s.rival == null ? -1 : s.rival!.distanceM * 1000.0;
    _forBesteRun = best;
    _rekordVist = false;
    _porterVist = 0;
    _rivalForbi = false;
    _ukeForbi = false;
    loop.onTickEvents = LopetAB.noHap ? null : _hap.tickEvents;
    _hap.newRun();
    _styrHint.value = !_styrHintLaert();
    setState(() {
      _token = ledige.first;
      _loop = loop;
      _startetMs = DateTime.now().millisecondsSinceEpoch;
      _res = null;
      _fase = _Fase.spill;
      _pauseGrunn = null;
    });
    _perf.start();
    _q?.runStarted();
    _yt.startRun(_q?.level.key ?? 'low');
    _runT0Ms = _naaMs;
    _sistVsync = _sistMalt = null;
    _fx.clear();
    _water?.clearFoam();
    loop.resetClock();
    _ticker.start();
    _hap.hold(false);
    _hap.play(HaptikkId.h14); // control starts
    _hud.tom();
    _sistMeter = loop.meter.value;
    _hud.pop(LopetCopy.popSettSeil, Colors.white);
    WidgetsBinding.instance.addPostFrameCallback((_) => _hudMaal());
  }

  /// The design's `hudMaal`: where the gauge's fields and the distance are, in the field's coordinates (read once).
  void _hudMaal() {
    final felt = _feltKey.currentContext?.findRenderObject() as RenderBox?;
    if (felt == null || !felt.hasSize) return;
    RenderBox? boks(GlobalKey k) {
      final b = k.currentContext?.findRenderObject();
      return b is RenderBox && b.hasSize ? b : null;
    }

    final m = boks(_meterKey);
    if (m != null) {
      final o = felt.globalToLocal(m.localToGlobal(Offset.zero));
      _poengMaal = Offset(o.dx + 46, o.dy + m.size.height / 2);
    }
    final g = boks(_maalerKey);
    final full = _loop?.sim.full ?? 8;
    if (g != null) {
      final o = felt.globalToLocal(g.localToGlobal(Offset.zero));
      // _Maaler: 9 px padding, the 13 px crate, 7 px, then fields of 13 × 10 every 16 px.
      _maalerFelt = [for (var i = 0; i < full; i++) Offset(o.dx + 1 + 9 + 13 + 7 + i * 16 + 6.5, o.dy + g.size.height / 2)]; // + the 1 px border
    }
  }

  Offset get _baat => LopetScene9.sistBaat;

  /// Keeps the overlay moving while the ticker is stopped, until nothing in it moves (not in the shooter's frozen time).
  void _hudPump() {
    if (_hudPumpe != null || _h != null || !_hud.aktiv) return;
    _hudPumpe = Timer.periodic(const Duration(milliseconds: 16), (t) {
      if (!mounted || !_hud.aktiv || _ticker.isActive) {
        t.cancel();
        _hudPumpe = null;
        return;
      }
      _hudTikk.value++;
    });
  }

  /// The design's `flyt`: a text over the boat, rising 62 px in 933 ms.
  void _flyt(String tx, Color c) => _hud.ftNy(tx, c, _baat.dx, _baat.dy - 50, -62, 933);

  void _onTick(Duration elapsed) {
    final loop = _loop;
    if (loop == null || _fase != _Fase.spill || _krasjTimer != null) return;
    if (_h != null && LopetScene9.klokke != null) elapsed = Duration(microseconds: 16667 * _frysK++);
    final sv = _sistVsync;
    _sistVsync = elapsed;
    if (sv != null) _yt.vsync((elapsed - sv).inMicroseconds / 1000);
    // Gamification plan Step 2 (GD1): the field draws at 60 Hz on every phone, like the design (Safari's rAF is 60 Hz on
    // ProMotion) and the heat rule — on a 120 Hz screen every second vsync; a lane input is drawn at once. The rest of
    // the app keeps its rate (CADisableMinimumFrameDurationOnPhone stays on).
    final sm = _sistMalt;
    // The interval since the last frame drawn, capped at 100 ms like the design's `el` (review 2026-11-29).
    final el = sm == null ? 0.0 : math.min(100.0, (elapsed - sm).inMicroseconds / 1000);
    final frTidlig = !LopetAB.a120 && sm != null && el < _yt.vsyncMs * (_takt(_yt.vsyncMs) - .5);
    if (frTidlig && !loop.harInput) return;
    _skript
      ..reset()
      ..start();
    if (LopetAB.slow6) {
      final t = Stopwatch()..start();
      while (t.elapsedMicroseconds < 6000) {}
    }
    loop.frame(elapsed);
    final ev = loop.takeEvents();
    if (ev != 0) {
      _feedback(ev);
      _fx.queue(ev);
    }
    _sistMeter = loop.meter.value;
    _milepaeler(loop);
    _puls(loop);
    _skript.stop();
    final naa = _naaMs;
    // Gamification plan Step 2 (GD2, design `qMaal`): the level follows the frame interval of the frames drawn.
    // A frame drawn early for a lane input (120 Hz: 8.3 ms) is left out of the ladder and the meter: the design, at
    // Safari's 60 Hz, never sees an interval under 16.7 ms, and short ones would hide a slow phone (review 2026-11-29).
    // The next paced frame is measured from it.
    if (sm != null && !frTidlig && _q?.maal(el, naa - _runT0Ms, naa) == true) _yt.levelDrops++;
    if (sm != null && !frTidlig) {
      _yt.ramme(el, _skript.elapsedMicroseconds / 1000 + LopetScene9.sistMalMs, naa, telles: naa - _runT0Ms > 2000);
    }
    _sistMalt = elapsed;
    if (_ytelsePaa && naa - _ytVist > 250) {
      // Design `ytelseVis`: the last 5 s, four lines, a quarter of a second apart.
      _ytVist = naa;
      _yt
        ..drawCalls = LopetScene9.sistTegnekall
        ..sprites = LopetScene9.sistFigurer;
      final lvl = _q?.level ?? LopetNivaa.low;
      final sz = MediaQuery.sizeOf(context);
      _perfTekst.value = _yt.tekst(naa,
          kvalitet: LopetCopy.kvalitet(lvl.key), auto: _q?.auto ?? true, lav: lvl == LopetNivaa.low, vs: lvl == LopetNivaa.low ? .5 : lvl.waterScale, dpr: LopetSea9.pxPerPt, w: sz.width, h: sz.height);
    }
    final til = _frysTil;
    if (til != null && !loop.done && loop.sim.tick >= til) {
      _ticker.stop();
      _frysHold();
      WidgetsBinding.instance.addPostFrameCallback((_) => HjemHarness.lopetHoldt(loop.sim.tick));
      return;
    }
    if (loop.done) {
      // The picture freezes, then the end of the run — within 0.9 s of the collision (spec §4.6, §12.1).
      _ticker.stop();
      _hudPump();
      _krasjTimer = Timer(const Duration(milliseconds: 740), () {
        _krasjTimer = null;
        _avslutt('kollisjon');
      });
    }
  }

  /// Fjordløpet v1.3 plan Step 5: the felt column of spec §12.1 for the events that exist so far (Step 6 adds the rest).
  void _feedback(int ev) {
    // Haptics plan Step 4: the haptics are played per tick by GameHaptics (FjordLoop.onTickEvents); this is the sound
    // and the picture.
    if (ev & FjordSim.evHit != 0) {
      _lyder.spill('treff');
      _hud.aeg(false);
    } else if (ev & FjordSim.evVest != 0) {
      _lyder.spill('vest');
      _flyt(LopetCopy.vestTok, const Color(0xFF7FF0CB));
    } else if (ev & (FjordSim.evNearMiss | FjordSim.evMeterFull) != 0) {
      _lyder.spill(ev & FjordSim.evMeterFull != 0 ? 'full' : 'naer');
      if (ev & FjordSim.evNearMiss != 0) {
        _flyt(LopetCopy.naerePaa, Colors.white);
        // A 3 % zoom for 0.2 s — not with reduce motion.
        if (!MediaQuery.of(context).disableAnimations) {
          _zoom.value = 1.03;
          _zoomTimer?.cancel();
          _zoomTimer = Timer(const Duration(milliseconds: 200), () => _zoom.value = 1);
        }
      }
    }
    if (ev & FjordSim.evCrate != 0) {
      if (ev & (FjordSim.evNearMiss | FjordSim.evMeterFull | FjordSim.evVest | FjordSim.evHit) == 0) _lyder.kasse(_hap.rad); // the same row as H02 (DH6)
      // The design's crate (`hendelse`): it flies to the gauge field it filled, or — the gauge already full — «+1 kasse».
      final m = _loop?.meter.value ?? 0;
      if (m > _sistMeter && m >= 1 && m <= _maalerFelt.length) {
        _hud.kasse(_baat.dx, _baat.dy - 24, _maalerFelt[m - 1]);
      } else {
        _flyt(LopetCopy.plussKasse, const Color(0xFFE7BE82));
      }
    }
  }

  /// Gates and «Din beste» passed (spec §12.1): one label each, shown once.
  void _milepaeler(FjordLoop loop) {
    final s = _s;
    if (s == null) return;
    final m = loop.sim.sailedM;
    // The steer hint: gone by the first obstacle (40 m); past 60 m the player has learned it — not shown again.
    if (_styrHint.value && m >= 45) _styrHint.value = false;
    if (m >= 60 && !_styrHintLaert()) unawaited(prefSetBool(_styrHintPref, true));
    while (_porterVist < s.milestones.length && _porterVist < 3 && m >= s.milestones[_porterVist]) {
      final p = s.pointsFor(s.milestones.sublist(0, _porterVist + 1));
      // The design's `portFeiring`: the gate's name and points fly to the distance; Ægil is glad.
      final gull = s.milestones[_porterVist] >= 1000;
      final w = (_feltKey.currentContext?.size?.width) ?? MediaQuery.sizeOf(context).width;
      _hud.ftFly(LopetCopy.portPoeng(LopetCopy.porter[_porterVist], p), gull ? const Color(0xFFF2C14E) : const Color(0xFF7FF0CB), w / 2, _baat.dy - 54, _poengMaal);
      _hud.aeg(true);
      _hap.play(const [HaptikkId.h06, HaptikkId.h07, HaptikkId.h08][_porterVist]);
      _lyder.spill('port');
      _porterVist++;
    }
    final best = _forBesteRun;
    if (!_rekordVist && best != null && best > 0 && m > best) {
      _rekordVist = true;
      _hud.pop(LopetCopy.nyRekordKort, const Color(0xFFF2C14E));
      _hap.play(HaptikkId.h10);
      _lyder.spill('rekord');
    }
    // Haptics plan Step 4: H11 when the rival ahead is passed, H12 when the week's best is (not H10 then: when the
    // week's best is the customer's own, the record above plays).
    final rival = s.rival;
    if (!_rivalForbi && rival != null && !rival.me && rival.distanceM > 0 && m > rival.distanceM) {
      _rivalForbi = true;
      _hap.play(HaptikkId.h11);
      _flyt(LopetCopy.forbi(rival.name), const Color(0xFFF5F3EF));
    }
    final uke = s.weekBestM;
    if (!_ukeForbi && uke != null && uke > 0 && m > uke) {
      _ukeForbi = true;
      if (uke != best) _hap.play(HaptikkId.h12);
    }
  }

  Widget _lydVibRad() => Container(
        key: const Key('lopet-lyd-vib'),
        padding: const EdgeInsets.fromLTRB(12, 8, 10, 10),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), color: Colors.white.withValues(alpha: .07), border: Border.all(color: Colors.white.withValues(alpha: .12))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(child: Text(LopetCopy.lydVib, style: BergenTokens.text(13.5, weight: FontWeight.w800, color: Colors.white))),
              Semantics(
                toggled: _lyd,
                label: LopetCopy.lyd,
                child: IconButton(
                  key: const Key('lopet-kai-lyd'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    setState(() => _settLyd(!_lyd));
                    _api.sound(_lyd);
                  },
                  icon: Icon(_lyd ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: Colors.white.withValues(alpha: .85), size: 22),
                ),
              ),
            ]),
            LopetVibrasjon(haptics: _hap, kompakt: true),
          ],
        ),
      );

  /// Haptics plan Step 5: «Sett seil» / «Seil igjen» — U01, or U09 when no run can start.
  void _seil(VoidCallback go) {
    final s = _s;
    if (s == null || s.noNewRun || LopetLager.ledige(s).isEmpty) {
      _hap.play(HaptikkId.u09);
      return;
    }
    _hap.play(HaptikkId.u01);
    go();
  }

  /// Haptics plan Step 7 (spec §11.2): the run's `perf` carries the phone's tier and the level in force.
  Map<String, String> _hapPerf() => {
        'haptics_tier': _hap.tier.name,
        'haptics_level': _hap.virkelig.name,
      };

  /// Gamification plan Step 1 (GD9): the run's frame interval, the display's rate and the levels.
  Map<String, Object> _ytJson() {
    _yt.levelEnd = _q?.level.key ?? 'low';
    return _yt.toJson();
  }

  /// 60 Hz on every screen (GD1): every n-th vsync, n = 2 at 120 Hz, 1 at 60 and 90 Hz (no judder), 2 at 144 Hz.
  static int _takt(double vsyncMs) => math.max(1, (16.667 / vsyncMs + .25).floor());

  /// Plays U04 now, or after the run.
  void _bank() {
    _bankVenter = false;
    _hap.play(HaptikkId.u04);
  }

  /// A state read (Step 5): the first «Budet er to minutter unna» knocks (DH9) — after the run if one is going; a new
  /// losgrad plays the fanfare (U11; DH10: no weekly-prize moment exists in the app yet).
  void _rundtHaptikk(LopetState s) {
    // It knocks when it turns true, not when the game opens with the courier already near.
    if (_sistLosgrad == null) _snartSett = s.noNewRun;
    if (s.noNewRun && !_snartSett) {
      _snartSett = true;
      if (_fase == _Fase.spill || _fase == _Fase.pause || _hap.spiller == HaptikkId.h13) {
        _bankVenter = true;
      } else {
        _bank();
      }
    }
    final g = s.losgrad;
    final sist = _sistLosgrad;
    _sistLosgrad = g;
    if (sist != null && g.isNotEmpty && g != sist && _fase != _Fase.spill) _hap.play(HaptikkId.u11);
  }

  /// Runs [f] once after this frame (a haptic for something the build just showed).
  Widget _naarVist(VoidCallback f) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) f();
    });
    return const SizedBox.shrink();
  }

  /// The pulse before «Din beste» (spec §4.3): from 60 m before the best not yet passed in this run — none in the
  /// week's first run (no best yet).
  void _puls(FjordLoop loop) {
    final best = _forBesteRun;
    if (best == null || best <= 0 || _rekordVist) {
      _hap.pulse(null);
      return;
    }
    _hap.pulse(best - loop.boatMm() / 1000);
  }

  /// Sound is off until the customer turns it on (spec §7); the sounds load the first time it is on.
  void _settLyd(bool on) {
    _lyd = on;
    _lyder.on = on;
    if (on) unawaited(_lyder.last());
  }


  /// Whether the player has steered past the first obstacle once (prefs missing in tests: treat as learned).
  bool _styrHintLaert() {
    try {
      return prefGetBoolOr(_styrHintPref, false);
    } catch (_) {
      return true;
    }
  }

  void _styr(int dir) {
    if (_fase != _Fase.spill) return;
    _styrHint.value = false;
    _loop?.input(dir);
    _hap.touch();
    _lyder.spill('bytte'); // H01 plays when the change is carried out (evLane, DH1)
  }

  void _pause(String grunn) {
    if (_fase != _Fase.spill || _krasjTimer != null) return;
    _ticker.stop();
    _perf.stop();
    _hap.hold(true); // stop, and nothing new while paused (spec §6)
    // Step 5: U03 when the player pauses, U04 the knock for «Du har en melding fra budet».
    if (grunn == 'manuell') _hap.preview(HaptikkId.u03);
    if (grunn == 'trenger' || grunn == 'kort') _hap.preview(HaptikkId.u04);
    _nedtelling?.cancel();
    setState(() {
      _fase = _Fase.pause;
      _pauseGrunn = grunn;
      _teller = null;
    });
    _hudPump();
  }

  /// 3 · 2 · 1, 800 ms each, then on — only while the app is in the foreground (spec §7).
  void _fortsett() {
    if (_fase != _Fase.pause) return;
    setState(() => _teller = 3);
    _hap.preview(HaptikkId.u02);
    _nedtelling?.cancel();
    _nedtelling = Timer.periodic(const Duration(milliseconds: 800), (t) {
      if (!mounted || _fase != _Fase.pause) {
        t.cancel();
        return;
      }
      if ((_teller ?? 1) <= 1) {
        t.cancel();
        setState(() {
          _teller = null;
          _pauseGrunn = null;
          _fase = _Fase.spill;
        });
        _loop?.resetClock();
        _perf.resume();
        _sistVsync = _sistMalt = null;
        _ticker.start();
        _hap.hold(false);
        _hap.play(HaptikkId.h14); // control starts again
      } else {
        setState(() => _teller = (_teller ?? 3) - 1);
        _lyder.spill('blip');
        _hap.preview(HaptikkId.u02);
      }
    });
  }

  /// Ends the run and keeps it: [grunn] kollisjon | ved_dora | forlatt. [vis] false when the screen is going away.
  Future<void> _avslutt(String grunn, {bool vis = true}) async {
    final loop = _loop;
    final s = _s;
    final token = _token;
    if (loop == null || s == null || token == null || _fase == _Fase.slutt) return;
    if (_ticker.isActive) _ticker.stop();
    _perf.stop();
    _nedtelling?.cancel();
    _krasjTimer?.cancel();
    _krasjTimer = null;
    final res = loop.sim.result();
    final forBeste = LopetLager.beste(s.week) ?? s.personalBestM;
    final rekord = forBeste != null && res.distanceM > forBeste;
    _token = null;
    _sluttToken = token;
    _sluttMaalServer = null;
    final poeng = s.pointsFor(res.gates, personalBest: rekord);
    if (poeng > _ordrePoeng) _ordrePoeng = poeng;
    final maal = _maalFor(s, res, forBeste);
    void sett() {
      _sluttS = s;
      _sluttMaal = maal;
      _res = res;
      _sluttGrunn = grunn;
      _sluttRekord = rekord;
      _sluttFraRekord = forBeste != null && res.distanceM < forBeste ? forBeste - res.distanceM : null;
      _sluttPoeng = _ordrePoeng;
      _fase = _Fase.slutt;
    }

    if (vis && mounted) {
      setState(sett);
    } else {
      sett();
    }
    // Step 5: U07 with the «Nytt merke» card (allowed in the silence after a collision); the knock that waited for
    // the run (DH9) — after a collision it waits for the next touch.
    if (vis && grunn != 'forlatt' && _nyttMerke(s, res) != null) _hap.play(HaptikkId.u07);
    if (_bankVenter && grunn != 'ved_dora' && grunn != 'kollisjon') _bank();
    // The shooter's runs are neither kept nor sent; the shooter waits for the end screen's marker.
    if (_h != null) {
      if (mounted) setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) => HjemHarness.lopetHoldt(res.ticks));
      SchedulerBinding.instance.scheduleFrame();
      return;
    }
    await LopetLager.lagre(token: token, s: s, inputs: loop.inputsJson(), result: res.toJson(), startedMs: _startetMs,
        perf: {if (_perf.frames > 0) ..._perf.toJson(_q?.level.key ?? 'low'), if (_perf.frames > 0) ..._ytJson(), ..._hapPerf()}, appVersion: _appVersion);
    if (mounted) setState(() {});
    // Points plan Step 8: the run goes to the server now if there is a network, else later from the outbox.
    unawaited(LopetUtboks.send());
    LopetPort.status.value = LopetInngang(orderId: s.orderId, runsLeft: _igjen);
  }

  /// The server answered a run from the outbox (spec §12, plan D6): for the run on the end card, its points pending
  /// and nearest goal replace the phone's own; for any run of this order, the order's points.
  void _svar(Map<String, dynamic> run, Map<String, dynamic>? svar) {
    final d = svar?['data'] is Map ? Map<String, dynamic>.from(svar!['data'] as Map) : svar;
    if (!mounted || d == null || d['state'] != 'verified') return;
    final poeng = (d['points_pending'] as num?)?.toInt();
    setState(() {
      if (poeng != null) _ordrePoeng = poeng;
      if (run['token'] == _sluttToken && _fase == _Fase.slutt) {
        if (poeng != null) _sluttPoeng = poeng;
        _sluttMaalServer = LopetCopy.maalFra(d['nearest_goal']) ?? _sluttMaalServer;
      }
    });
  }

  /// The end screen's third line (spec §4.6, plan D6): badges counted with this run.
  FjordGoal? _maalFor(LopetState s, FjordResult res, int? forBeste) {
    int plus(String metric) => switch (metric) {
          'crates' => res.crates,
          'near_misses' => res.nearMisses,
          'metres' => res.distanceM,
          _ => 0,
        };
    return FjordGoal.of(
      distanceM: res.distanceM,
      milestones: s.milestones,
      bestM: forBeste,
      rival: s.rival == null ? null : (s.rival!.place, s.rival!.name, s.rival!.distanceM),
      ladder: [for (final r in s.ladderTop) (r.place, r.name, r.distanceM, r.me)],
      badges: [for (final b in s.badges) (b.name, b.metric, b.target, b.progress + plus(b.metric), b.done)],
    );
  }

  String? _maalTekst(FjordGoal? g) => switch (g?.type) {
        'badge' => LopetCopy.maalMerke(g!.name, g.metric, g.remaining),
        'milestone' => LopetCopy.maalMilepael(LopetCopy.porter[g!.index.clamp(0, 2)], g.gapM),
        'best' => LopetCopy.maalBeste(g!.gapM),
        'rival' || 'top10' => LopetCopy.maalSeiler(g!.name, g.gapM),
        _ => null,
      };

  /// Back during a run pauses it; back again (or the arrow) leaves, and the run is kept (spec §12.3).
  void _tilbake() {
    if (_fase == _Fase.spill) {
      _pause('manuell');
      return;
    }
    if (_fase == _Fase.pause) {
      _avslutt('forlatt', vis: false).whenComplete(_forlat);
      return;
    }
    _forlat();
  }

  /// Leaves the screen. A direct pop: the run is already kept, and asking PopScope again before it has rebuilt would
  /// send the back press round in a loop.
  void _forlat() {
    if (!mounted) return;
    final nav = Navigator.of(context);
    if (nav.canPop()) nav.pop();
  }

  void _onSignal(LopetSignal sig) {
    if (sig == LopetSignal.varsel) {
      _lyder.stille();
      return;
    }
    if (sig == LopetSignal.vedDora) {
      _vedDora();
      _hent(stille: true);
    } else {
      _pause('trenger');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_fase != _Fase.pause) _hap.hold(false);
      return;
    }
    // Haptics plan Step 4 (TH9): in the background nothing plays — a pattern under way (H13 in the freeze) stops.
    _hap.hold(true);
    if (_fase == _Fase.pause && _nedtelling != null) {
      // The countdown never runs in the background: back to the pause screen.
      _nedtelling?.cancel();
      _nedtelling = null;
      setState(() => _teller = null);
    }
    _pause('bakgrunn');
  }

  /// The courier is at the door (spec §3, §7, T6): a run in progress ends at once and its distance counts. The end
  /// card shows the distance for a moment ([LopetScreen.tilSporingEtter]), then Sporing comes up with the code. The
  /// run is kept before the screen goes.
  void _vedDora() {
    if (_fase != _Fase.spill && _fase != _Fase.pause) return;
    // Step 5 (TH5): the knock-knock stops whatever is playing — it outranks everything.
    _hap.stop();
    _hap.preview(HaptikkId.u05);
    _bankVenter = false;
    unawaited(_avslutt('ved_dora').whenComplete(() {
      if (!mounted) return;
      _doraTimer?.cancel();
      _doraTimer = Timer(widget.tilSporingEtter, () {
        if (mounted && _fase == _Fase.slutt) _tilSporing();
      });
    }));
  }

  void _tilSporing() {
    if (_fase == _Fase.spill) _pause('manuell');
    final nav = Navigator.of(context);
    if (_fraSporing && nav.canPop()) {
      nav.pop();
      return;
    }
    final sporing = BergenRoutes.generate(RouteSettings(name: '/bergen/sporing', arguments: {'id': '$_orderId'}));
    if (sporing != null) {
      nav.pushReplacement<dynamic, dynamic>(sporing);
    } else if (nav.canPop()) {
      nav.pop();
    }
  }

  /// Pynt på båten (spec §5.7, Design 21 Nov plan Step 7): three places × three tiles from the catalogue; a tap on an
  /// unlocked one shows it on the boat at once (the server keeps the choice). Never affects play.
  void _pynt() {
    final s = _s;
    if (s == null) return;
    LopetArk.vis(context, (ctx) => LopetPyntArk(s: s, onVelg: (valgt) => _api.equip(valgt).then((_) => _hent(stille: true))), klar: true);
  }

  /// Gamification plan Step 6 (design «Fjordløpet · Vilkår»): the sheet frame (handle, title 21, the close key), 7 px dots
  /// #5CE0B8, the text 14/600 #EAF2F4 at 1.45. The text is edited in the panel (`game.vilkaar`); the sheet grows with it
  /// and scrolls (T3 GAM-B09).
  void _vilkaar() {
    final s = _s;
    LopetArk.vis(
      context,
      (ctx) => LopetArk(
        arkKey: const Key('lopet-vilkaar'),
        tittel: LopetCopy.vilkaar,
        // Gamification plan Step 1 (GD3): holding the title for 2 s switches the frame meter on or off.
        tittelWidget: GestureDetector(
          key: const Key('lopet-vilkaar-tittel'),
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) {
            _ytelseHold?.cancel();
            _ytelseHold = Timer(const Duration(seconds: 2), () async {
              final paa = await LopetYtelse.bytt();
              if (!mounted) return;
              _hap.preview(HaptikkId.u10); // the player's Vibrasjon setting decides (review 2026-11-29)
              setState(() => _ytelsePaa = paa);
              if (ctx.mounted) showBergenToast(ctx, LopetCopy.ytelse(paa));
            });
          },
          onTapUp: (_) => _ytelseHold?.cancel(),
          onTapCancel: () => _ytelseHold?.cancel(),
          child: Text(LopetCopy.vilkaar, style: LopetArk.tittelStil),
        ),
        children: [
          for (final l in (s?.vilkaar ?? const <String>[]))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(width: 7, height: 7, margin: const EdgeInsets.only(top: 7), decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF5CE0B8))),
                  const SizedBox(width: 10),
                  Expanded(child: Text(l, style: BergenTokens.text(14, weight: FontWeight.w600, color: const Color(0xFFEAF2F4), height: 1.45))),
                ],
              ),
            ),
        ],
      ),
    );
  }


  // ── UI ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // Gamification plan Step 2 (GD1): the quay idles at 30 fps, like the design's `tomgangStart`.
    final kai = _fase == _Fase.start && TickerMode.of(context);
    if (kai != BergenPerf.kaiTakt) WidgetsBinding.instance.addPostFrameCallback((_) => BergenPerf.settKai(mounted && _fase == _Fase.start && kai));
    final iLop = _fase == _Fase.spill || _fase == _Fase.pause;
    return PopScope(
      canPop: !iLop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _tilbake();
      },
      // Haptics plan Step 4: any touch ends the silence after a collision (spec §6).
      child: Listener(
      onPointerDown: (_) {
        _hap.touch();
        if (_bankVenter && _fase != _Fase.spill && _fase != _Fase.pause) _bank();
      },
      child: Scaffold(
      backgroundColor: const Color(0xFF0C2A38),
      body: Stack(
        children: [
          Positioned.fill(child: _feltLag()),
          if (!_laster && _fase == _Fase.start) Positioned.fill(child: _start()),
          SafeArea(
        // Design (9) 1:1 plan Step 4: the delivery strip floats over the scene, as the design's (46 px on the quay and
        // the end screen, the slim 28 px one in play).
        child: Stack(
          children: [
            Positioned.fill(
              child: _laster
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFF7FF0CB)))
                  : switch (_fase) {
                      _Fase.start => const SizedBox.shrink(), // edge to edge, under the safe area (above)
                      _Fase.spill || _Fase.pause => _spill(),
                      _Fase.slutt => _sluttOverFelt(),
                    },
            ),
            Positioned(
              left: iLop ? 8 : 12,
              right: iLop ? 8 : 12,
              top: iLop ? 6 : 12,
              child: ValueListenableBuilder<LopetState?>(
                valueListenable: _sVn,
                builder: (_, sv, __) => _Stripe(s: sv ?? _s, stengt: _stengt, smal: iLop, onTap: _tilSporing, onTilbake: _tilbake),
              ),
            ),
          ],
        ),
      ),
        ],
      ),
      ),
      ),
    );
  }

  /// The ladder once per screen: the prizes say how many places win from Premiehylla (never a number in the app).
  void _hentPremier() {
    if (_premieHentet) return;
    _premieHentet = true;
    LopetListeApi().ladder().then((d) {
      final p = ((d?['prizes'] as List?) ?? const []).whereType<Map>().where((p) => p['kind'] == 'voucher');
      final n = p.isEmpty || d?['prizes_enabled'] == false ? null : p.map((p) => (p['to'] as num?)?.toInt() ?? 0).reduce((a, b) => a > b ? a : b);
      if (mounted && n != null && n > 0) setState(() => _toppVinner = n);
    });
  }

  /// Design 21 Nov plan Step 7 (design `Fjordløpet · Start`): «Ukens led» with the week line and the losgrad pill,
  /// Sjøkortet, the NESTE MÅL and UKELISTEN tiles, the life rings, «Sett seil» and «Vilkår for Fjordløpet»; the
  /// badges live in the Ukeliste sheet and Pynt is the corner button on the scene.
  Widget _start() {
    final s = _s;
    if (s == null || _stengt) {
      return SafeArea(child: _Melding(key: const Key('lopet-stengt'), tekst: LopetCopy.stengt, knapp: LopetCopy.tilSporing, onTap: _tilSporing));
    }
    // Gamification plan Step 5: the quay is drawn edge to edge (the hill behind the status bar, as the design's frame);
    // everything on it keeps the safe area.
    final pad = MediaQuery.paddingOf(context);
    _hentPremier();
    final igjen = _igjen;
    final beste = LopetLager.beste(s.week) ?? s.personalBestM;
    final b = beste ?? 0;
    // Short screens (the iPhone SE) keep the quay as a band behind the title, so the start fits as before (T24).
    final kort = MediaQuery.sizeOf(context).height < 720;
    final liste = ListView(
      key: const Key('lopet-start'),
      padding: EdgeInsets.fromLTRB(14, 16, 14, 4 + pad.bottom),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(LopetCopy.ukensLed, style: BergenTokens.display(24, weight: FontWeight.w800, color: const Color(0xFFF5F3EF), letterSpacingEm: -0.025)),
                  const SizedBox(height: 4),
                  // Points plan Step 13 (game spec §5.3): the Platina boat sails under its own name.
                  Text([LopetCopy.kaiUke(s.week), if (s.weeksSailed > 0) LopetCopy.uker(s.weeksSailed), if ((s.boatName ?? '').isNotEmpty) s.boatName!].join(' · '),
                      style: BergenTokens.display(12.5, weight: FontWeight.w600, color: const Color(0xFFC9DADF))),
                ],
              ),
            ),
            const SizedBox(width: 12),
            LopetLosgrad(s: s),
          ],
        ),
        if (s.bonusGranted && !_bonusVist) _naarVist(() {
          // Step 5: U08 the first time the bonus chip is shown.
          _bonusVist = true;
          _hap.play(HaptikkId.u08);
        }),
        const SizedBox(height: 10),
        LopetKaiSjokort(s: s, besteM: b),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: LopetMaalFlis(s: s, besteM: b)),
              const SizedBox(width: 10),
              Expanded(child: LopetListeFlis(s: s, besteM: b, toppVinner: _toppVinner, onTap: () => LopetListe.vis(context, s: s))),
            ],
          ),
        ),
        const SizedBox(height: 18),
        LopetBoyer(antall: s.runsAllowed, igjen: igjen, vest: _nesteFullMaaler(s)),
        const SizedBox(height: 14),
        // Gamification plan Step 5 (design «Forsinket · ekstra seilas»): the gold card over the button.
        if (s.bonusGranted) ...[
          Container(
            key: const Key('lopet-bonus'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), color: const Color.fromRGBO(242, 193, 78, .16), border: Border.all(color: const Color.fromRGBO(242, 193, 78, .5))),
            child: Row(children: [
              const Icon(Icons.schedule_rounded, size: 18, color: Color(0xFFF2C14E)),
              const SizedBox(width: 10),
              Expanded(child: Text(LopetCopy.forsinket, style: BergenTokens.text(13, weight: FontWeight.w700, color: const Color(0xFFFFE3A3), height: 1.35))),
            ]),
          ),
          const SizedBox(height: 12),
        ],
        if (s.noNewRun) ...[
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => _hap.play(HaptikkId.u09),
            child: _Melding(key: const Key('lopet-snart'), tekst: LopetCopy.snartFremme, knapp: LopetCopy.tilSporing, onTap: _tilSporing),
          ),
        ] else if (igjen > 0)
          _OransjeKnapp(key: const Key('lopet-sett-seil'), label: LopetCopy.settSeil, onTap: () => _seil(_settSeilMedOvergang), hoyde: 58, storrelse: 17, ikon: null)
        else
          _Melding(key: const Key('lopet-neste'), tekst: LopetCopy.nesteSeilas, knapp: LopetCopy.tilSporing, onTap: _tilSporing),
        // Haptics plan Step 6 (DH4): the compact «Lyd · Vibrasjon» row — the sound switch back on the quay, with it.
        const SizedBox(height: 12),
        _lydVibRad(),
        const SizedBox(height: 4),
        Center(
          child: TextButton(
            key: const Key('lopet-vilkaar-knapp'),
            onPressed: _vilkaar,
            child: Text(LopetCopy.vilkaarLenke, style: BergenTokens.text(14, weight: FontWeight.w800, color: Colors.white.withValues(alpha: .86))),
          ),
        ),
      ],
    );
    // Design (9) 1:1 plan Step 4 (design «Fjordløpet · Start»): Home's Bryggen and Vågen with the boat moored, and over
    // it the sheet from 302 px (28 px corners, the dark-teal gradient, a light top edge). From «Sett seil» the picture
    // moves up into play in [LopetScreen.overgang] (≤ 0.6 s). A Transform, not a fade: no Opacity layer near the scene.
    final look = LopetLook.of(_mode);
    if (LopetScreen.hjemScene && !MediaQuery.disableAnimationsOf(context)) {
      _kaiTimer ??= Timer.periodic(const Duration(milliseconds: 33), (_) {
        if (_fase == _Fase.start) _kaiTikk.value++;
      });
    }
    // Short screens (the iPhone SE, T24) keep the quay as a band behind the strip and the sheet right under it. Else the
    // sheet at the design's 302 in the scene's scale (Home's scene is the 390 px design scaled to the width), so the
    // moored boat keeps its place above it.
    final arkTopp = kort ? 64.0 : math.min(302.0 * MediaQuery.sizeOf(context).width / 390, MediaQuery.sizeOf(context).height * .45); // a tablet's wide scale stays on screen
    return ClipRect(
      child: TweenAnimationBuilder<double>(
        key: const Key('lopet-kai'),
        tween: Tween<double>(begin: 0, end: _overgang ? 1 : 0),
        duration: LopetScreen.overgang,
        // Always the same ClipPath (a swap at the wave's start would remount the quay: its scene, the list's scroll).
        builder: (_, v, child) => ClipPath(clipper: _Bolge(v, DateTime.now().microsecondsSinceEpoch / 1e6 % 3600), child: child),
        child: Stack(
          children: [
            Positioned(left: 0, right: 0, top: 0, height: pad.top + arkTopp + 40, child: IgnorePointer(child: RepaintBoundary(child: _kaiScene(look, pad.top + arkTopp + 40, pad.top, kort)))),
            Positioned(
              left: 0,
              right: 0,
              top: pad.top + arkTopp,
              bottom: 0,
              child: DecoratedBox(
                key: const Key('lopet-start-ark'),
                decoration: const BoxDecoration(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1F5260), Color(0xFF173F4A)]),
                  border: Border(top: BorderSide(color: Color.fromRGBO(255, 255, 255, .2))),
                  boxShadow: [BoxShadow(color: Color.fromRGBO(4, 18, 26, .75), offset: Offset(0, -16), blurRadius: 30, spreadRadius: -14)],
                ),
                child: ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(28)), child: liste),
              ),
            ),
            if (!kort) Positioned(right: 14, top: pad.top + 72, child: LopetPyntKnapp(onTap: _pynt)),
          ],
        ),
      ),
    );
  }


  /// Home's scene (the same widget, as a window onto Vågen: no floats, raft or Fjordfiske pill), with the boat moored
  /// at the quay; in widget tests a plain sky-over-water stand-in.
  Widget _kaiScene(LopetLook look, double kaiH, [double topp = 0, bool kort = false]) {
    final atlas = _atlas, s = _s;
    final k = MediaQuery.sizeOf(context).width / 390; // LfFrame's scale
    // Short screens keep Home's own water line (the band behind the strip shows the city, not the hill).
    final vann = kort ? 127.0 : 200.0;
    final boat = Positioned.fill(
      key: const Key('lopet-kai-baat'),
      child: atlas == null || s == null
          ? const SizedBox()
          : CustomPaint(
              painter: LopetKaiBaat9(
                atlas: atlas,
                mode: _mode,
                level: _nivaa(s.boat),
                vimpel: _pyntId(s.equipped['pennant']),
                figur: _pyntId(s.equipped['figurehead']),
                rolig: MediaQuery.disableAnimationsOf(context),
                // The scene's water line on the screen (200 design px scaled, under the safe area) in the painter's scale.
                vannTopp: (vann * k + topp) / math.min(1.1, k),
                repaint: _kaiTikk,
              ),
            ),
    );
    if (!LopetScreen.hjemScene) {
      return Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              key: const Key('lopet-kai-scene'),
              decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [look.skyHi, look.skyLo, look.shal, look.deep], stops: const [0, .45, .55, 1])),
            ),
          ),
          boat,
        ],
      );
    }
    // Design (9) 1:1 plan Step 4: the design's quay is Home's scene with its 73 px offset (`uOff −73`): Bryggen from 73 to
    // 200, Vågen under it, and the hill above behind the strip. Gamification plan Step 5 (open item c): Home's scene with
    // its water line at 200 (`vannTopp`), so Bryggen's canvas is 200 high and the shader draws it 73 px lower, as the
    // design's; the moored boat lies on that waterline.
    final vaer = _hjemVaer();
    return Stack(
      children: [
        Positioned.fill(
          child: LfFrame(
            child: HjemHero(
              key: const Key('lopet-kai-scene'),
              vaer: vaer,
              floats: const [],
              onFloatAdd: (_) {},
              onFloatSink: (_) {},
              onFloatNever: (_) {},
              onPose: () {},
              onFjordfiske: () {},
              nappAvailable: false,
              vindu: true,
              utenAegil: true,
              vannTopp: vann + topp / k,
            ),
          ),
        ),
        boat,
      ],
    );
  }

  /// Home's weather for the scene: the same choice Home makes (the harness, else the hour).
  HjemVaer _hjemVaer() => switch (_mode) {
        LopetMode.dag => HjemVaer.sol,
        LopetMode.regn => HjemVaer.regn,
        LopetMode.kveld => (DateTime.now().hour >= 23 || DateTime.now().hour < 5) ? HjemVaer.natt : HjemVaer.solnedgang,
      };

  /// Points plan Step 12 (game spec §5.3, G-T15): one redningsvest per order — once a run of this order used it, the
  /// rest sail without it (kept on the phone per order; the server's state says the same once the run is verified).
  // Fjordløpet v1.3 plan Step 3 (D2): Gull/Platina start the order's first run — its first token — with a full meter;
  // the server replays each token with the same perk.
  String _perkFor(LopetState s, String token) => token == s.fullMeterToken ? 'full_meter' : 'none';

  bool _nesteFullMaaler(LopetState s) {
    final ledige = LopetLager.ledige(s);
    return ledige.isNotEmpty && ledige.first == s.fullMeterToken;
  }

  /// Gamification plan Step 4: the field fills the whole screen, under the status bar and the home indicator, as the
  /// design's (edge to edge); the HUD, the strip and the sheets stay inside the safe area. Over it, the design's texts
  /// and flights ([LopetHudFx]), repainted with the field. Behind the end of a run, the frozen field under the veil.
  Widget _feltLag() {
    final loop = _loop, s = _s, atlas = _atlas;
    // Gamification plan Step 7: during the quay's wave the run is drawn beneath it (design `ovStart`: the game under the
    // photographed quay), a fresh loop at its first tick, repainted with the quay's 30 fps tick.
    final forhand = _forhand;
    if (_fase == _Fase.start && _overgang && forhand != null && atlas != null && s != null) {
      return IgnorePointer(
        child: ValueListenableBuilder<int>(
          valueListenable: _kaiTikk,
          builder: (_, __, ___) => CustomPaint(size: Size.infinite, painter: _felt(forhand, atlas, s, false)),
        ),
      );
    }
    if (loop == null || s == null) return const SizedBox.shrink();
    if (_fase == _Fase.slutt) {
      return Stack(
        children: [
          if (atlas != null) Positioned.fill(child: IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: _felt(loop, atlas, s, true))))),
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.fromRGBO(8, 26, 33, .5), Color.fromRGBO(8, 26, 33, .84), Color.fromRGBO(8, 26, 33, .95)], stops: [0, .4, 1]),
                ),
              ),
            ),
          ),
        ],
      );
    }
    if (_fase != _Fase.spill && _fase != _Fase.pause) return const SizedBox.shrink();
    final rolig = MediaQuery.of(context).disableAnimations;
    final pad = MediaQuery.paddingOf(context);
    return KeyedSubtree(
     key: const Key('lopet-felt-lag'),
     child: Stack(
      key: _feltKey,
      children: [
        // The scene and the HUD are separate repaint boundaries (spec §12.2); the field reads raw pointers (§12.3).
        Positioned.fill(
          child: LopetInput(
            key: const Key('lopet-felt'),
            onDir: _styr,
            child: RepaintBoundary(
              child: ValueListenableBuilder<double>(
                valueListenable: _zoom,
                builder: (_, z, child) => Transform.scale(scale: z, child: child),
                child: atlas == null
                    ? const ColoredBox(color: Color(0xFF155A70))
                    : CustomPaint(painter: _felt(loop, atlas, s, rolig)),
              ),
            ),
          ),
        ),
        if (!LopetAB.noHud)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  key: const Key('lopet-hud-fx'),
                  // The design's pop at top 196 and Ægil at 98, from the top of its frame (the safe area here).
                  painter: LopetHudFxMaler(_hud, repaint: Listenable.merge([loop, _hudTikk]), popTop: pad.top + 196, aegTop: pad.top + 98, aegil: _aegGlad, sorry: _aegLei),
                ),
              ),
            ),
          ),
        // The pause's veil, edge to edge as the design's (`inset: 0`); the card is in the safe area.
        if (_fase == _Fase.pause) const Positioned.fill(child: IgnorePointer(child: ColoredBox(color: Color.fromRGBO(8, 26, 33, .66)))),
      ],
     ),
    );
  }

  Widget _spill() {
    final loop = _loop!;
    final s = _s!;
    return Stack(
      key: const Key('lopet-spill'),
      children: [
        if (!LopetAB.noHud)
        Positioned(
          left: 12,
          // Design: the HUD row at top 42, 8 px under the slim strip (top 6, 28 high).
          top: 42,
          right: 12,
          child: RepaintBoundary(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ValueListenableBuilder<int>(
                  valueListenable: loop.metres,
                  builder: (_, m, __) {
                    // Design (9) 1:1 plan Step 5 (design `nesteTx`): the record within 80 m in gold, else the next gate in
                    // pale mint.
                    String? neste;
                    var nesteFarge = const Color(0xFFD4FBEB);
                    final til = (_forBesteRun ?? 0) - m;
                    if (til > 0 && til <= 80) {
                      neste = LopetCopy.rekordOm(til);
                      nesteFarge = const Color(0xFFF2C14E);
                    } else {
                      for (var k = 0; k < s.milestones.length && k < 3; k++) {
                        if (m < s.milestones[k]) {
                          neste = LopetCopy.omMeter(LopetCopy.porter[k], s.milestones[k] - m);
                          break;
                        }
                      }
                      // Design `nesteTx`: past the last gate, open water (the line stays, so the gauge does not move).
                      neste ??= LopetCopy.aapentVann(LopetCopy.porter[math.min(2, s.milestones.length - 1).clamp(0, 2)]);
                    }
                    const skygge = [Shadow(color: Color.fromRGBO(4, 18, 26, .8), blurRadius: 12, offset: Offset(0, 2))];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // G1 H7: the blurred shadows cost ~4 ms of raster a frame (Impeller redraws a blur every frame). The
                        // texts change 9–24 times a second, so each is drawn from an image made once per change (_BaktTekst),
                        // not blurred again on every frame; the gauge, which changes rarely, is baked below.
                        KeyedSubtree(key: _meterKey, child: _BaktTekst(tekst: '${LopetCopy.tallTekst(m)} m', tekstKey: const Key('lopet-meter'), stil: BergenTokens.display(40, weight: FontWeight.w800, color: const Color(0xFFF5F3EF), letterSpacingEm: -.03).copyWith(height: 1.02, shadows: skygge, fontFeatures: const [FontFeature.tabularFigures()]))),
                        Padding(padding: const EdgeInsets.only(top: 2), child: _BaktTekst(tekst: neste, stil: BergenTokens.display(13, weight: FontWeight.w800, color: nesteFarge).copyWith(shadows: const [Shadow(color: Color.fromRGBO(4, 18, 26, .9), blurRadius: 6, offset: Offset(0, 1))]))),
                        const SizedBox(height: 6),
                        BergenBakt(margin: const EdgeInsets.all(12), child: _Maaler(key: _maalerKey, loop: loop)),
                      ],
                    );
                  },
                ),
                const Spacer(),
                Semantics(
                  button: true,
                  label: LopetCopy.pause,
                  child: GestureDetector(
                    key: const Key('lopet-pause-knapp'),
                    onTap: () => _pause('manuell'),
                    // Design: 48 px, rgba(10,33,40,.74), 1 px .2, inset 0 1.5px 0 .16, two bars (5 × 16, r1.5) in an 18 px icon.
                    child: const CustomPaint(size: Size(48, 48), painter: _PauseKnapp()),
                  ),
                ),
              ],
            ),
          ),
        ),
        // T3 Vivo: the first runs say how to steer (new players tapped one side into the first buoy).
        Positioned(
          left: 24,
          right: 24,
          bottom: 48 + MediaQuery.paddingOf(context).bottom,
          child: IgnorePointer(
            child: ValueListenableBuilder<bool>(
              valueListenable: _styrHint,
              // Shown or gone, no fade: nothing over the scene may be an opacity layer during play (T30, perf).
              builder: (_, on, __) => !on
                  ? const SizedBox.shrink()
                  : Center(
                  child: Container(
                    key: const Key('lopet-styr-hint'),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(color: const Color(0xCC0C2A38), borderRadius: BorderRadius.circular(99), border: Border.all(color: Colors.white24)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.touch_app_rounded, size: 18, color: Color(0xFF7FF0CB)),
                      const SizedBox(width: 6),
                      const Icon(Icons.chevron_left_rounded, size: 18, color: Colors.white70),
                      Flexible(child: Text(LopetCopy.styrHint, textAlign: TextAlign.center, style: BergenTokens.text(13.5, weight: FontWeight.w800, color: Colors.white))),
                      const Icon(Icons.chevron_right_rounded, size: 18, color: Colors.white70),
                    ]),
                  ),
                ),
            ),
          ),
        ),
        if (_ytelsePaa)
          Positioned(
            left: 8,
            bottom: 8,
            right: 8,
            child: IgnorePointer(
              child: Align(
                alignment: Alignment.bottomLeft,
                // Design «Ytelsesmåler»: rgba(10,33,40,.9), 1 px rgba(255,255,255,.18), radius 10, 7 × 9, 10.5 px 700 #D4FBEB.
                child: RepaintBoundary(
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: const Color.fromRGBO(10, 33, 40, .9), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color.fromRGBO(255, 255, 255, .18))),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                      child: ValueListenableBuilder<String>(
                        valueListenable: _perfTekst,
                        builder: (_, t, __) => Text(t.isEmpty ? 'Måler …' : t, key: const Key('lopet-perf'), softWrap: false,
                            style: BergenTokens.text(10.5, weight: FontWeight.w700, color: const Color(0xFFD4FBEB), height: 1.5).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (_fase == _Fase.pause) Positioned.fill(child: _pauseLag()),
      ],
    );
  }

  /// Design 21 Nov plan Step 8 (design `Fjordløpet · Pause`): the cause's title and line («Seilasen venter på deg ·
  /// Båten ligger stille til du er klar.», «… · Du var borte et øyeblikk …», «Du har en melding fra budet · Les den i
  /// sporingen, eller seil videre.»), «Fortsett om 3 · 2 · 1», the sound switch (moved here from the quay), «Fortsett».
  /// Gamification plan Step 5 (design «Fjordløpet · Pause»): the scrim rgba(8,26,33,.66), the 160° card with an inset
  /// highlight and a drop shadow, the «PAUSE» kicker, «Fortsett om» with three 50 px circles (the current one mint), the
  /// design's sound switch, a cream «Fortsett» and an outlined «Åpne sporing». The app's «Vibrasjon» row stays under
  /// the sound (haptics plan DH4, GD5).
  Widget _pauseLag() {
    final (tittel, under) = LopetCopy.pauseTekst(_pauseGrunn);
    final teller = _teller;
    return Container(
      key: const Key('lopet-pause'),
      color: Colors.transparent, // the veil is drawn edge to edge under the safe area (_feltLag); this takes the taps
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: _Inn(ms: 280, child: Container(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: const LinearGradient(
              begin: Alignment(-.34, -1), end: Alignment(.34, 1), colors: [Color(0xFF2A6272), Color(0xFF1E4F5C), Color(0xFF173E48)], stops: [0, .6, 1]),
          border: Border.all(color: Colors.white.withValues(alpha: .16)),
          boxShadow: const [BoxShadow(color: Color.fromRGBO(4, 18, 26, .95), blurRadius: 40, spreadRadius: -22, offset: Offset(0, 24))],
        ),
        foregroundDecoration: const _InsetTopp(.24, radius: 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(LopetCopy.pause.toUpperCase(), textAlign: TextAlign.center, style: BergenTokens.text(11, weight: FontWeight.w800, color: const Color(0xFFB9CDD4)).copyWith(letterSpacing: .88)),
            const SizedBox(height: 6),
            Text(tittel, key: const Key('lopet-pause-tekst'), textAlign: TextAlign.center, style: BergenTokens.display(21, weight: FontWeight.w800, color: Colors.white, letterSpacingEm: -.02)),
            const SizedBox(height: 6),
            Text(under, key: const Key('lopet-pause-under'), textAlign: TextAlign.center, style: BergenTokens.text(13.5, weight: FontWeight.w600, color: const Color(0xFFD5E3E7), height: 1.4)),
            if (teller != null) ...[
              const SizedBox(height: 16),
              Text(LopetCopy.fortsettOmKort, textAlign: TextAlign.center, style: BergenTokens.text(13.5, weight: FontWeight.w800, color: const Color(0xFFB9CDD4))),
              const SizedBox(height: 8),
              Semantics(
                label: LopetCopy.fortsettOm(teller),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final n in const [3, 2, 1]) ...[
                      if (n != 3) const SizedBox(width: 10),
                      Container(
                        key: n == teller ? Key('lopet-teller-$n') : null,
                        width: 50,
                        height: 50,
                        alignment: Alignment.center,
                        decoration: n == teller
                            ? const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF5CE0B8))
                            : BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: .08), border: Border.all(color: Colors.white.withValues(alpha: .18))),
                        child: Text('$n', style: BergenTokens.display(n == teller ? 22 : 20, weight: FontWeight.w800, color: n == teller ? const Color(0xFF0F3540) : const Color(0xFFB9CDD4))),
                      ),
                    ],
                  ],
                ),
              ),
            ] else ...[
              const SizedBox(height: 16),
              Semantics(
                toggled: _lyd,
                label: LopetCopy.lyd,
                child: GestureDetector(
                  key: const Key('lopet-lyd'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    setState(() => _settLyd(!_lyd));
                    _api.sound(_lyd);
                  },
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 50),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), color: const Color.fromRGBO(6, 26, 33, .35), border: Border.all(color: Colors.white.withValues(alpha: .1))),
                    child: Row(children: [
                      Icon(_lyd ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: const Color(0xFFF5F3EF), size: 18),
                      const SizedBox(width: 10),
                      Expanded(child: Text(LopetCopy.lyd, style: BergenTokens.text(14.5, weight: FontWeight.w800, color: Colors.white))),
                      _Bryter(paa: _lyd),
                    ]),
                  ),
                ),
              ),
              // Haptics plan Step 6 (DH4): «Vibrasjon» under «Lyd».
              const SizedBox(height: 12),
              LopetVibrasjon(haptics: _hap),
              const SizedBox(height: 18),
              _PauseKnappRad(
                key: const Key('lopet-fortsett'),
                label: LopetCopy.fortsett,
                onTap: _fortsett,
                krem: true,
              ),
              const SizedBox(height: 9),
              _PauseKnappRad(key: const Key('lopet-pause-sporing'), label: LopetCopy.apneSporing, onTap: _tilSporing),
              // Haptics plan Step 8: the lab, from the paused run, in LOPET_PERF builds only.
              if (_perfOverlay)
                TextButton(
                  key: const Key('lopet-haptikk-lab'),
                  onPressed: () => Navigator.of(context).pushNamed(HaptikkLab.rute),
                  child: const Text('Haptikk-lab', style: TextStyle(color: Colors.white70)),
                ),
            ],
          ],
        ),
      )),
    );
  }


  /// The badge this run finished (counted on the phone; the server says the same when the run is verified): the
  /// first one, its name, what it unlocks or its stars.
  (String, String)? _nyttMerke(LopetState s, FjordResult r) {
    int plus(String m) => switch (m) { 'crates' => r.crates, 'near_misses' => r.nearMisses, 'metres' => r.distanceM, _ => 0 };
    final nye = [for (final b in s.badges) if (!b.done && b.progress + plus(b.metric) >= b.target && plus(b.metric) > 0) b];
    if (nye.isEmpty) return null;
    final b = nye.first;
    final eid = s.cosmetics.where((c) => c.item == b.unlocks).firstOrNull;
    final pynt = s.katalog.where((v) => v.item == b.unlocks).firstOrNull?.name ?? eid?.name ?? '';
    return eid == null ? (LopetCopy.nyttMerke(b.name), LopetCopy.laaserOpp(pynt)) : (LopetCopy.nyStjerne(b.name), LopetCopy.stjerner(eid.stars + 1));
  }

  /// Design 21 Nov plan Step 8 (design `Fjordløpet · Slutt på seilas`): the metres counting up, what ended it (or
  /// the record, or «Budet er ved døra · du rakk 316 m»), the nearest goal in its mint pill, the order's points with
  /// the coin, the «Nytt merke» card, «Seil igjen · 2 igjen» with «Til kaien» / «Til sporing», and «Mer om seilasen»:
  /// the numbers (Kasser, Tid, Nære på, Vest), the week's badges as rings, Sjøkortet stopped where the run ended, the
  /// ladder link. Lines 1–5 stay in the spec's order and fit the smallest screen (T24).
  /// Gamification plan Step 5 (design «Fjordløpet · Slutt på seilas»): one scroll. The result fills the first screen
  /// (padding 70/16/4): the metres at 88 px, «Ny rekord» as a gold ribbon over slowly turning rays, or the cause; the
  /// nearest goal; the order's points; «Nytt merke»; then «Seil igjen» (60 px), «Til kaien» · «Til sporing» and the
  /// hint «Mer om seilasen ⌄». Below: two stat tiles, this week's badges, the run on the chart and the Ukeliste link.
  Widget _slutt() {
    final r = _res!;
    final s = _s;
    final igjen = _igjen;
    final vedDora = _sluttGrunn == 'ved_dora' || _stengt;
    final cause = r.endCause;
    final rolig = MediaQuery.disableAnimationsOf(context);
    final kort = MediaQuery.sizeOf(context).height < 720;
    final linje2 = vedDora
        ? LopetCopy.doraRakk(r.distanceM)
        : _sluttGrunn == 'kollisjon' && cause != null
            ? LopetCopy.aarsak('${cause['obstacle']}', s?.landmarkName(cause['landmark'] as String?), r.distanceM)
            : (_sluttFraRekord != null ? LopetCopy.fraRekorden(_sluttFraRekord!) : null);
    final linje3 = _sluttMaalServer ?? _maalTekst(_sluttMaal);
    final sb = _sluttS ?? s;
    final merke = sb == null ? null : _nyttMerke(sb, r);
    final plass = s?.ladderTop.where((x) => x.me).firstOrNull?.place ?? (s?.rival == null ? null : s!.rival!.place + 1);
    int plus(String m) => switch (m) { 'crates' => r.crates, 'near_misses' => r.nearMisses, 'metres' => r.distanceM, _ => 0 };
    const lenke = Color(0xFFD5E3E7);
    Widget tekstKnapp(Key key, String t, VoidCallback onTap) => GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(t, style: BergenTokens.text(13.5, weight: FontWeight.w800, color: lenke)),
          ),
        );

    final resultat = <Widget>[
      // 1 · the distance, counting up
      TweenAnimationBuilder<double>(
        tween: Tween(begin: rolig ? r.distanceM.toDouble() : 0, end: r.distanceM.toDouble()),
        duration: Duration(milliseconds: rolig ? 0 : 560),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => Text('${v.round()} m', key: const Key('lopet-slutt-meter'), textAlign: TextAlign.center,
            style: BergenTokens.display(88, weight: FontWeight.w800, color: Colors.white, letterSpacingEm: -.05)
                .copyWith(height: .95, fontFeatures: const [FontFeature.tabularFigures()], shadows: const [Shadow(color: Color.fromRGBO(4, 18, 26, .55), blurRadius: 18, offset: Offset(0, 4))])),
      ),
      // 2 · the record ribbon, or what ended it (or the door)
      if (_sluttRekord)
        _RekordBaand(key: const Key('lopet-slutt-rekord'), tekst: LopetCopy.nyRekordKort, rolig: rolig)
      else if (linje2 != null)
        Text(linje2, key: const Key('lopet-slutt-aarsak'), textAlign: TextAlign.center, style: BergenTokens.text(16.5, weight: FontWeight.w700, color: const Color(0xFFF5F3EF), height: 1.3)),
      // 3 · the nearest goal, one only
      if (linje3 != null)
        Container(
          key: const Key('lopet-slutt-maal'),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), color: const Color.fromRGBO(92, 224, 184, .12), border: Border.all(color: const Color.fromRGBO(127, 240, 203, .42))),
          foregroundDecoration: const _InsetTopp(.1, radius: 18, dy: 1),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.flag_outlined, size: 18, color: Color(0xFF7FF0CB)),
            const SizedBox(width: 10),
            Flexible(child: Text(linje3, style: BergenTokens.display(16, weight: FontWeight.w800, color: const Color(0xFFD4FBEB), height: 1.25))),
          ]),
        ),
      // 4 · the order's points so far, and when they are paid
      if (_sluttPoeng > 0)
        Row(mainAxisSize: MainAxisSize.min, children: [
          const AeMynt(size: 22, flip: false),
          const SizedBox(width: 8),
          Flexible(child: Text(LopetCopy.poengVedLevering(_sluttPoeng), key: const Key('lopet-slutt-poeng'), style: BergenTokens.text(13.5, weight: FontWeight.w700, color: const Color(0xFFFFE3A3), height: 1.3))),
        ]),
      if (merke != null && !kort)
        TweenAnimationBuilder<double>(
          key: const Key('lopet-slutt-merke'),
          tween: Tween(begin: rolig ? 1 : 0, end: 1),
          duration: Duration(milliseconds: rolig ? 0 : 700),
          builder: (_, v, child) {
            final u = ((v * 700 - 200) / 500).clamp(0.0, 1.0); // lopTall .5s, .2s late
            return Opacity(opacity: u, child: Transform.scale(scale: .7 + .3 * Curves.easeOutBack.transform(u), child: child));
          },
          child: Container(
            padding: const EdgeInsets.fromLTRB(9, 9, 14, 9),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), color: const Color.fromRGBO(242, 193, 78, .12), border: Border.all(color: const Color.fromRGBO(242, 193, 78, .45))),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(center: Alignment(-.32, -.44), radius: .8, colors: [Color(0xFFFFF3C9), Color(0xFFF7CF63), Color(0xFFE0A92C), Color(0xFFA97716)], stops: [0, .38, .7, 1]),
                  boxShadow: [BoxShadow(color: Color.fromRGBO(242, 193, 78, .5), blurRadius: 14)],
                ),
                child: const Icon(Icons.military_tech_rounded, size: 20, color: Color(0xFF5A3E08)),
              ),
              const SizedBox(width: 11),
              Flexible(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(merke.$1, style: BergenTokens.display(14.5, weight: FontWeight.w800, color: const Color(0xFFFFE3A3), height: 1.25)),
                  Text(merke.$2, style: BergenTokens.text(12, weight: FontWeight.w700, color: lenke)),
                ]),
              ),
            ]),
          ),
        ),
    ];

    final knapper = <Widget>[
      if (vedDora) ...[
        Column(key: const Key('lopet-slutt-dora'), children: [
          if (_stengt) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(LopetCopy.snartFremme, textAlign: TextAlign.center, style: BergenTokens.display(15.5, weight: FontWeight.w800, color: Colors.white))),
          _PauseKnappRad(label: LopetCopy.tilSporing, onTap: _tilSporing, krem: true),
        ]),
        Center(child: tekstKnapp(const Key('lopet-til-kaien'), LopetCopy.tilKaien, () => setState(() => _fase = _Fase.start))),
      ] else if (s != null && s.noNewRun)
        _Melding(tekst: LopetCopy.snartFremme, knapp: LopetCopy.tilSporing, onTap: _tilSporing)
      else if (igjen > 0)
        _OransjeKnapp(key: const Key('lopet-seil-igjen'), label: LopetCopy.seilIgjen(igjen), onTap: () => _seil(_settSeil))
      else
        _Melding(key: const Key('lopet-slutt-neste'), tekst: LopetCopy.nesteSeilas, knapp: LopetCopy.tilSporing, onTap: _tilSporing),
      if (!vedDora)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            tekstKnapp(const Key('lopet-til-kaien'), LopetCopy.tilKaien, () => setState(() => _fase = _Fase.start)),
            // T3 E01/E04: when the main action is already «Til sporing» (no run left, or none coming), not twice.
            if (igjen > 0 && !(s != null && s.noNewRun)) ...[
              const SizedBox(width: 18),
              tekstKnapp(const Key('lopet-slutt-til-sporing'), LopetCopy.tilSporing, _tilSporing),
            ],
          ]),
        ),
      // The hint: the details are below, in the same scroll.
      GestureDetector(
        key: const Key('lopet-mer-om'),
        behavior: HitTestBehavior.opaque,
        onTap: () {
          final c = _sluttScroll;
          if (c.hasClients) c.animateTo(math.min(c.position.maxScrollExtent, c.position.viewportDimension * .6), duration: const Duration(milliseconds: 360), curve: Curves.easeOutCubic);
        },
        child: SizedBox(
          height: 24,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(LopetCopy.merOm, style: BergenTokens.text(11.5, weight: FontWeight.w700, color: const Color(0xFFB9CDD4))),
            const SizedBox(width: 5),
            const Icon(Icons.expand_more_rounded, size: 13, color: Color(0xFFB9CDD4)),
          ]),
        ),
      ),
    ];

    final detaljer = <Widget>[
      Row(children: [
        Expanded(child: _Stat(ikon: Icons.inventory_2_outlined, tall: '${r.crates}', etikett: LopetCopy.kasser, farge: const Color(0xFFE7BE82))),
        const SizedBox(width: 6),
        Expanded(child: _Stat(ikon: Icons.schedule_rounded, tall: LopetCopy.sek((r.ticks / 60).round()), etikett: LopetCopy.tid, farge: const Color(0xFF7FF0CB))),
      ]),
      if (sb != null && sb.badges.isNotEmpty)
        Container(
          key: const Key('lopet-merker'),
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.fromRGBO(6, 26, 33, .42), Color.fromRGBO(6, 26, 33, .26)]),
            border: Border.all(color: Colors.white.withValues(alpha: .1)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Row(children: [
                Expanded(child: Text(LopetCopy.merkerUke.toUpperCase(), style: BergenTokens.text(10.5, weight: FontWeight.w800, color: const Color(0xFFB9CDD4)).copyWith(letterSpacing: .74))),
                Text(LopetCopy.listeAv(sb.badges.where((b) => b.done || b.progress + plus(b.metric) >= b.target).length, sb.badges.length),
                    style: BergenTokens.text(10.5, weight: FontWeight.w800, color: const Color(0xFFFFE3A3))),
              ]),
            ),
            const SizedBox(height: 8),
            LopetMerkeRader(badges: sb.badges, pluss: plus),
          ]),
        ),
      if (s != null) ...[
        LopetKaiSjokort(s: s, besteM: [LopetLager.beste(s.week) ?? 0, s.personalBestM ?? 0, r.distanceM].reduce((a, b) => a > b ? a : b), stoppM: r.distanceM),
        GestureDetector(
          key: const Key('lopet-slutt-liste'),
          behavior: HitTestBehavior.opaque,
          onTap: () => LopetListe.vis(context, s: s),
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: .1), Colors.white.withValues(alpha: .04)]),
              border: Border.all(color: Colors.white.withValues(alpha: .14)),
            ),
            child: Row(children: [
              const Icon(Icons.emoji_events_outlined, color: Color(0xFFF2C14E), size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(plass == null ? LopetCopy.ukeliste : LopetCopy.nrPaaListen(plass), style: BergenTokens.display(14, weight: FontWeight.w800, color: Colors.white)),
                  if (s.rival != null)
                    Text(LopetCopy.seilerForan(s.rival!.name, (s.rival!.distanceM - r.distanceM).clamp(1, 1 << 30)), maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: BergenTokens.text(12, weight: FontWeight.w700, color: lenke)),
                ]),
              ),
              Text(LopetCopy.seListen, style: BergenTokens.text(12.5, weight: FontWeight.w800, color: const Color(0xFF7FF0CB))),
              const Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF7FF0CB)),
            ]),
          ),
        ),
      ],
    ];

    return LayoutBuilder(
      builder: (ctx, c) => SingleChildScrollView(
        key: const Key('lopet-slutt'),
        controller: _sluttScroll,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxHeight),
            child: IntrinsicHeight(
             child: Padding(
              // Design 70 from the top; the end screen already sits 58 under it (the strip).
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                  child: Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      if (_sluttRekord) Positioned.fill(child: Align(alignment: const Alignment(0, -.24), child: _RekordStraaler(rolig: rolig))),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var k = 0; k < resultat.length; k++) ...[if (k > 0) const SizedBox(height: 14), resultat[k]],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                ...knapper,
              ]),
             ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var k = 0; k < detaljer.length; k++) ...[if (k > 0) const SizedBox(height: 10), detaljer[k]],
            ]),
          ),
        ]),
      ),
    );
  }

}

class _Stat extends StatelessWidget {
  const _Stat({required this.ikon, required this.tall, required this.etikett, this.farge = const Color(0xFFE7BE82)});
  final IconData ikon;
  final String tall;
  final String etikett;
  final Color farge;

  /// Gamification plan Step 5 (design «Statistikk»): r14, padding 7/8, rgba(6,26,33,.35) / .08, a 28 px r9 tinted icon
  /// box, the value 16/800, the label 10.5/700 #B9CDD4.
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), color: const Color.fromRGBO(6, 26, 33, .35), border: Border.all(color: Colors.white.withValues(alpha: .08))),
        child: Row(children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), color: farge.withValues(alpha: .16)),
            child: Icon(ikon, size: 15, color: farge),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(tall, style: BergenTokens.display(16, weight: FontWeight.w800, color: Colors.white, height: 1.05).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
              Text(etikett, maxLines: 1, softWrap: false, style: BergenTokens.text(10.5, weight: FontWeight.w700, color: const Color(0xFFB9CDD4))),
            ]),
          ),
        ]),
      );
}

/// The redningsvest meter (spec §4.4): one field per crate or near miss, a life ring when full.
class _Maaler extends StatelessWidget {
  const _Maaler({super.key, required this.loop});

  final FjordLoop loop;

  /// Design (9) 1:1 plan Step 5 (design «Måler»): a glass pill with the crate, the eight fields (mint with a glow when
  /// filled) and the life ring that lights when the meter is full.
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: loop.meter,
        builder: (_, m, __) {
          final full = loop.sim.full;
          return Container(
            key: const Key('lopet-maaler'),
            padding: const EdgeInsets.fromLTRB(9, 5, 7, 5),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), color: const Color.fromRGBO(10, 33, 40, .76), border: Border.all(color: const Color.fromRGBO(255, 255, 255, .18))),
            // Design: inset 0 1.5px 0 rgba(255,255,255,.1).
            foregroundDecoration: const _InsetTopp(.1),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CustomPaint(size: Size(13, 13), painter: _KasseIkon()),
                const SizedBox(width: 7),
                for (var i = 0; i < full; i++)
                  Container(
                    width: 13,
                    height: 10,
                    margin: EdgeInsets.only(right: i == full - 1 ? 0 : 3),
                    decoration: BoxDecoration(
                      color: i < m ? const Color(0xFF5CE0B8) : const Color.fromRGBO(255, 255, 255, .16),
                      borderRadius: BorderRadius.circular(3),
                      boxShadow: i < m ? const [BoxShadow(color: Color.fromRGBO(92, 224, 184, .85), blurRadius: 8)] : null,
                    ),
                  ),
                const SizedBox(width: 7),
                // Always there (dim until full), as the design.
                CustomPaint(key: m >= full ? const Key('lopet-livboye') : null, size: const Size(18, 18), painter: _Livring(paa: m >= full)),
              ],
            ),
          );
        },
      );
}

/// The crate in the meter (the design's icon: a box with two slats).
class _KasseIkon extends CustomPainter {
  const _KasseIkon();

  @override
  void paint(Canvas c, Size z) {
    final k = z.width / 24;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 * k
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFFE7BE82);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(4 * k, 4 * k, 16 * k, 16 * k), Radius.circular(2 * k)), p);
    c.drawLine(Offset(4 * k, 10 * k), Offset(20 * k, 10 * k), p);
    c.drawLine(Offset(4 * k, 15 * k), Offset(20 * k, 15 * k), p);
  }

  @override
  bool shouldRepaint(_KasseIkon old) => false;
}

/// The life ring (cream with four mint quarters), dim until the meter is full.
class _Livring extends CustomPainter {
  const _Livring({required this.paa});
  final bool paa;

  @override
  void paint(Canvas c, Size z) {
    final k = z.width / 32, o = Offset(16 * k, 16 * k), r = 10 * k, a = paa ? 1.0 : .36;
    c.drawCircle(o, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7 * k
      ..color = Color.fromRGBO(245, 243, 239, a));
    final mint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7 * k
      ..color = Color.fromRGBO(92, 224, 184, a);
    for (var i = 0; i < 4; i++) {
      c.drawArc(Rect.fromCircle(center: o, radius: r), (22.5 + 90 * i) * math.pi / 180, math.pi / 4, false, mint);
    }
  }

  @override
  bool shouldRepaint(_Livring old) => old.paa != paa;
}

/// The delivery strip (game spec §7): stage, window, the courier's minutes; a tap pauses and opens Sporing.
class _Stripe extends StatelessWidget {
  const _Stripe({required this.s, required this.stengt, required this.onTap, required this.onTilbake, this.smal = false});

  final LopetState? s;
  final bool stengt;
  final bool smal;
  final VoidCallback onTap;
  final VoidCallback onTilbake;

  static String _kl(Object? iso) {
    final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
    return d == null ? '' : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  /// Design (9) 1:1 plan Step 4: «Leveringsstripe» — a back chevron, the pulsing dot, «Tilberedes · 18:12–18:22» over the
  /// courier line, «Sporing» on the right; in play the slim one: the dot, the status, the courier line, «Sporing».
  @override
  Widget build(BuildContext context) {
    final d = s?.delivery ?? const {};
    final vindu = [_kl(d['promised_start']), _kl(d['promised_end'])].where((x) => x.isNotEmpty).join('–');
    final eta = d['courier_eta_minutes'];
    final status = [if ('${d['stage_label'] ?? ''}'.isNotEmpty) '${d['stage_label']}', if (vindu.isNotEmpty) vindu].join(' · ');
    // Only a plausible ETA (a stale or far-off courier position says nothing useful).
    final bud = eta is num && eta <= 120 ? LopetCopy.minUnna(eta.toInt()) : '';
    final tittel = status.isEmpty ? LopetCopy.navn : status;
    const mint = Color(0xFF7FF0CB);
    if (smal) {
      return GestureDetector(
        key: const Key('lopet-stripe'),
        onTap: onTap,
        child: Container(
          height: 28,
          padding: const EdgeInsets.fromLTRB(9, 0, 10, 0),
          decoration: BoxDecoration(color: const Color.fromRGBO(10, 33, 40, .74), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color.fromRGBO(255, 255, 255, .14))),
          child: Row(children: [
            Container(width: 7, height: 7, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF5CE0B8))),
            const SizedBox(width: 7),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: tittel, style: BergenTokens.display(11.5, weight: FontWeight.w800, color: const Color(0xFFF5F3EF))),
                  if (bud.isNotEmpty) TextSpan(text: ' · $bud'),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BergenTokens.display(11.5, weight: FontWeight.w700, color: const Color(0xFFD5E3E7)),
              ),
            ),
            const SizedBox(width: 7),
            Text(LopetCopy.sporingLenke, style: BergenTokens.display(11.5, weight: FontWeight.w800, color: mint)),
          ]),
        ),
      );
    }
    return GestureDetector(
      key: const Key('lopet-stripe'),
      onTap: onTap,
      child: Container(
        height: 46,
        padding: const EdgeInsets.fromLTRB(0, 0, 12, 0),
        decoration: BoxDecoration(
          color: const Color.fromRGBO(10, 33, 40, .78),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color.fromRGBO(255, 255, 255, .16)),
          boxShadow: const [BoxShadow(color: Color.fromRGBO(4, 18, 26, .9), offset: Offset(0, 10), blurRadius: 20, spreadRadius: -14)],
        ),
        // Gamification plan Step 6: the design's inset highlight. Its backdrop blur is left out on purpose: on Impeller a
        // BackdropFilter is a render pass every frame over the animated quay (the perf rule of spec T30).
        foregroundDecoration: const _InsetTopp(.1, radius: 16),
        child: Row(children: [
          Semantics(
            button: true,
            label: MaterialLocalizations.of(context).backButtonTooltip,
            child: GestureDetector(
              key: const Key('lopet-tilbake'),
              behavior: HitTestBehavior.opaque,
              onTap: onTilbake,
              child: const SizedBox(width: 34, height: 46, child: Icon(Icons.chevron_left_rounded, size: 24, color: Color(0xFFF5F3EF))),
            ),
          ),
          const _PulsPrikk(),
          const SizedBox(width: 9),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tittel, maxLines: 1, overflow: TextOverflow.ellipsis, style: BergenTokens.display(12.5, weight: FontWeight.w800, color: const Color(0xFFF5F3EF))),
              if (bud.isNotEmpty) Text(bud, maxLines: 1, overflow: TextOverflow.ellipsis, style: BergenTokens.display(11, weight: FontWeight.w600, color: const Color(0xFFB9CDD4))),
            ]),
          ),
          const SizedBox(width: 9),
          Text(LopetCopy.sporingLenke, style: BergenTokens.display(11.5, weight: FontWeight.w800, color: mint)),
        ]),
      ),
    );
  }
}

/// Sjøkortet in full screen (spec §5.2): the landmarks by name, the gates, and where each of this week's runs ended.
class LopetSjokortStor {
  /// The session's atlas (the landmarks' figures); set by the game screen while it has one.
  static LopetAtlas9? atlas;

  /// Design (9) 1:1 plan Step 4: «Fjordløpet · Sjøkortet» — title and week, the close button, the legend, and the
  /// vertical chart (the design's `tegnStorKart`, 2 200 px high) scrolled so the best distance sits at 58 %.
  static void vis(BuildContext context, LopetState s, int besteM) {
    const h = 2200.0;
    final ctrl = ScrollController();
    showDialog<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!ctrl.hasClients) return;
          final yb = LopetStorKart9Maler.bestY(s, besteM, h);
          ctrl.jumpTo((yb - ctrl.position.viewportDimension * .58).clamp(0.0, ctrl.position.maxScrollExtent));
        });
        Widget prikk(Color c) => Container(width: 9, height: 9, decoration: BoxDecoration(shape: BoxShape.circle, color: c));
        final legend = BergenTokens.text(12, weight: FontWeight.w700, color: const Color(0xFFD5E3E7));
        final rv = s.rival != null && !s.rival!.me ? s.rival : null;
        return Dialog.fullscreen(
          backgroundColor: const Color(0xFF123A45),
          child: Column(
            key: const Key('lopet-sjokort-stor'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 14, 8),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(LopetCopy.sjokort, style: BergenTokens.display(21, weight: FontWeight.w800, color: const Color(0xFFF5F3EF))),
                      Text(LopetCopy.kaiUke(s.week), style: BergenTokens.text(12.5, weight: FontWeight.w600, color: const Color(0xFFB9CDD4))),
                    ]),
                  ),
                  Semantics(
                    button: true,
                    label: LopetCopy.kartLukk,
                    child: GestureDetector(
                      onTap: () => Navigator.of(ctx).pop(),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color.fromRGBO(255, 255, 255, .1)),
                        child: const Icon(Icons.close_rounded, size: 18, color: Color(0xFFF5F3EF)),
                      ),
                    ),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                child: Wrap(spacing: 14, runSpacing: 6, children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [prikk(const Color(0xFF5CE0B8)), const SizedBox(width: 6), Text(LopetCopy.dinBeste, style: legend)]),
                  if (rv != null) Row(mainAxisSize: MainAxisSize.min, children: [prikk(const Color(0xFFF5F3EF)), const SizedBox(width: 6), Text(rv.name, style: legend)]),
                  Row(mainAxisSize: MainAxisSize.min, children: [prikk(const Color(0xFFF2C14E)), const SizedBox(width: 6), Text(LopetCopy.ukensBeste, style: legend)]),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF23201D), border: Border.all(color: const Color(0xFFF5F3EF), width: 1.5)),
                      child: const Icon(Icons.close_rounded, size: 9, color: Color(0xFFF5F3EF)),
                    ),
                    const SizedBox(width: 6),
                    Text(LopetCopy.herGikkDetGalt, style: legend),
                  ]),
                ]),
              ),
              Expanded(
                child: DecoratedBox(
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color.fromRGBO(255, 255, 255, .1)))),
                  child: SingleChildScrollView(
                    controller: ctrl,
                    child: CustomPaint(size: const Size(double.infinity, h), painter: LopetStorKart9Maler(s: s, bestM: besteM, atlas: atlas)),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}


class _Melding extends StatelessWidget {
  const _Melding({super.key, required this.tekst, required this.knapp, required this.onTap});

  final String tekst;
  final String knapp;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text(tekst, textAlign: TextAlign.center, style: BergenTokens.text(15, weight: FontWeight.w800, color: Colors.white)),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.white38), shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12)),
            child: Text(knapp, style: BergenTokens.text(14, weight: FontWeight.w800, color: Colors.white)),
          ),
        ],
      );
}

/// Design 21 Nov plan Step 9: the Bølge front — the quay is cut along a sine wave that rises from the bottom over
/// the transition, the water (play) showing below it.
/// Gamification plan Step 7 (design `ovSteg`): the wave front of the quay → run transition. Over 0.6 s (ease-in-out
/// cubic) the front rises from h + 40 to −70; the quay keeps only what is above it, with the front's two waves
/// (14 px · sin(x·.018 + 5t) + 7 px · sin(x·.043 − 3.7t)); the run is drawn beneath.
class _Bolge extends CustomClipper<Path> {
  _Bolge(this.v, this.t);

  /// The transition's progress 0–1 (linear time).
  final double v;

  /// The clock in seconds (the waves move).
  final double t;

  @override
  Path getClip(Size size) {
    if (v <= 0) return Path()..addRect(Offset.zero & size);
    final u = v.clamp(0.0, 1.0);
    final e = u < .5 ? 4 * u * u * u : 1 - math.pow(-2 * u + 2, 3) / 2;
    final yF = size.height + 40 - (size.height + 110) * e;
    final p = Path()..moveTo(0, 0)..lineTo(size.width, 0);
    for (var i = 12; i >= 0; i--) {
      final x = size.width * i / 12;
      p.lineTo(x, math.max(0, yF + 14 * math.sin(x * .018 + t * 5) + 7 * math.sin(x * .043 - t * 3.7)));
    }
    return p..close();
  }

  @override
  bool shouldReclip(_Bolge old) => old.v != v || old.t != t;
}

/// Gamification plan Step 0: the shooter's session (HjemHarness.lopet), answered from the harness file.
class _LopetHarnessApi extends LopetApi {
  _LopetHarnessApi(this.json);

  final Map<String, dynamic> json;

  @override
  Future<LopetState?> state(int orderId) async => LopetState.fromJson(json);

  @override
  Future<bool> equip(Map<String, String?> equipped) async => true;

  @override
  Future<void> sound(bool on) async {}
}

/// Gamification plan Step 4: the design's pause key (48 px glass circle, 1 px border .2, an inset top highlight .16 and
/// two bars 5 × 16 r1.5 at x 5 and 14 of a 24 px box drawn 18 px).
class _PauseKnapp extends CustomPainter {
  const _PauseKnapp();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.shortestSide / 2;
    canvas.drawCircle(c, r, Paint()..color = const Color.fromRGBO(10, 33, 40, .74));
    final sirkel = Path()..addOval(Rect.fromCircle(center: c, radius: r));
    canvas.drawPath(Path.combine(PathOperation.difference, sirkel, sirkel.shift(const Offset(0, 1.5))), Paint()..color = const Color.fromRGBO(255, 255, 255, .16));
    canvas.drawCircle(c, r - .5, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color.fromRGBO(255, 255, 255, .2));
    const k = 18 / 24;
    final o = c - const Offset(9, 9);
    final p = Paint()..color = const Color(0xFFF5F3EF);
    for (final x in const [5.0, 14.0]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(o.dx + x * k, o.dy + 4 * k, 5 * k, 16 * k), const Radius.circular(1.5 * k)), p);
    }
  }

  @override
  bool shouldRepaint(_PauseKnapp old) => false;
}

/// An inset top highlight (CSS `inset 0 1.5px 0 rgba(255,255,255,a)`) for a pill.
class _InsetTopp extends Decoration {
  const _InsetTopp(this.a, {this.radius, this.dy = 1.5});

  final double a;

  /// The highlight's height (CSS `inset 0 <dy>px 0`).
  final double dy;

  /// The corner radius; null for a pill.
  final double? radius;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _InsetToppMaler(a, radius, dy);
}

class _InsetToppMaler extends BoxPainter {
  _InsetToppMaler(this.a, this.radius, this.dy);

  final double a;
  final double? radius;
  final double dy;

  Rect? _sist;
  Path? _sti;
  late final Paint _p = Paint()..color = Color.fromRGBO(255, 255, 255, a);

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null) return;
    final r = offset & size;
    if (r != _sist) {
      // The path once per size (the HUD repaints with every metre).
      final p = Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(radius ?? size.height / 2)));
      _sti = Path.combine(PathOperation.difference, p, p.shift(Offset(0, dy)));
      _sist = r;
    }
    canvas.drawPath(_sti!, _p);
  }
}

/// The design's switch (46 × 28): on mint with the white knob right, off .16 with a 1 px .22 border and the knob left.
class _Bryter extends StatelessWidget {
  const _Bryter({required this.paa});

  final bool paa;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 46,
        height: 28,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: paa ? const Color(0xFF5CE0B8) : Colors.white.withValues(alpha: .16),
          border: paa ? null : Border.all(color: Colors.white.withValues(alpha: .22)),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 160),
          alignment: paa ? Alignment.centerRight : Alignment.centerLeft,
          child: Padding(
            padding: EdgeInsets.all(paa ? 3 : 2),
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: paa ? Colors.white : const Color(0xFFF5F3EF),
                boxShadow: const [BoxShadow(color: Color.fromRGBO(4, 18, 26, .4), blurRadius: 3, offset: Offset(0, 1))],
              ),
            ),
          ),
        ),
      );
}

/// The pause card's buttons: cream «Fortsett» (h54, shadow 0 3 0 #B9CDD4, 16/800 #173E48, presses 2 px down) or the
/// outlined one (min-h 48, .08 / .18, 14/800).
class _PauseKnappRad extends StatefulWidget {
  const _PauseKnappRad({super.key, required this.label, required this.onTap, this.krem = false});

  final String label;
  final VoidCallback onTap;
  final bool krem;

  @override
  State<_PauseKnappRad> createState() => _PauseKnappRadState();
}

class _PauseKnappRadState extends State<_PauseKnappRad> {
  bool _ned = false;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: widget.label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _ned = true),
          onTapUp: (_) => setState(() => _ned = false),
          onTapCancel: () => setState(() => _ned = false),
          onTap: widget.onTap,
          child: AnimatedSlide(
            duration: const Duration(milliseconds: 140),
            offset: Offset(0, widget.krem && _ned ? 2 / 54 : 0),
            child: Container(
              height: widget.krem ? 54 : null,
              constraints: widget.krem ? null : const BoxConstraints(minHeight: 48),
              alignment: Alignment.center,
              decoration: widget.krem
                  ? BoxDecoration(borderRadius: BorderRadius.circular(999), color: const Color(0xFFF5F3EF), boxShadow: const [BoxShadow(color: Color(0xFFB9CDD4), offset: Offset(0, 3))])
                  : BoxDecoration(borderRadius: BorderRadius.circular(999), color: Colors.white.withValues(alpha: .08), border: Border.all(color: Colors.white.withValues(alpha: .18))),
              child: Text(widget.label,
                  style: BergenTokens.display(widget.krem ? 16 : 14, weight: FontWeight.w800, color: widget.krem ? const Color(0xFF173E48) : const Color(0xFFF5F3EF))),
            ),
          ),
        ),
      );
}

/// Gamification plan Step 5 (design «Ny rekord» on the end screen): the gold ribbon (#FFE58F → #F2C14E 58 % → #D9A12A,
/// notched ends at 6 %), a star and 15/800 #3A2A08, popping in (lopTall .5 s).
class _RekordBaand extends StatelessWidget {
  const _RekordBaand({super.key, required this.tekst, required this.rolig});

  final String tekst;
  final bool rolig;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: rolig ? 1 : 0, end: 1),
        duration: Duration(milliseconds: rolig ? 0 : 500),
        curve: Curves.easeOut,
        builder: (_, u, child) => Opacity(opacity: u.clamp(0.0, 1.0), child: Transform.scale(scale: .6 + .4 * Curves.easeOutBack.transform(u), child: child)),
        child: ClipPath(
          clipper: const _BaandKlipp(),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 7),
            decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFE58F), Color(0xFFF2C14E), Color(0xFFD9A12A)], stops: [0, .58, 1]),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.star_rounded, size: 14, color: Color(0xFF3A2A08)),
              const SizedBox(width: 7),
              Text(tekst, style: BergenTokens.display(15, weight: FontWeight.w800, color: const Color(0xFF3A2A08)).copyWith(letterSpacing: .3)),
            ]),
          ),
        ),
      );
}

class _BaandKlipp extends CustomClipper<Path> {
  const _BaandKlipp();

  @override
  Path getClip(Size s) => Path()
    ..moveTo(0, 0)
    ..lineTo(s.width, 0)
    ..lineTo(s.width * .94, s.height / 2)
    ..lineTo(s.width, s.height)
    ..lineTo(0, s.height)
    ..lineTo(s.width * .06, s.height / 2)
    ..close();

  @override
  bool shouldReclip(_BaandKlipp old) => false;
}

/// The design's turning rays behind a record (360 px, gold .22 rays 8° of every 22°, faded out from 14 % to 62 % of the
/// radius, one turn in 26 s). Drawn at 30 fps (a slow decoration: the heat rule's status motion), still with Reduce Motion.
class _RekordStraaler extends StatefulWidget {
  const _RekordStraaler({required this.rolig});

  final bool rolig;

  @override
  State<_RekordStraaler> createState() => _RekordStraalerState();
}

class _RekordStraalerState extends State<_RekordStraaler> {
  final ValueNotifier<double> _vinkel = ValueNotifier(0);
  Timer? _t;
  final Stopwatch _sw = Stopwatch()..start();

  @override
  void initState() {
    super.initState();
    if (!widget.rolig) _t = Timer.periodic(const Duration(milliseconds: 33), (_) => _vinkel.value = _sw.elapsedMilliseconds / 26000 * 2 * math.pi);
  }

  @override
  void dispose() {
    _t?.cancel();
    _vinkel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(child: CustomPaint(size: const Size(360, 360), painter: _StraaleMaler(_vinkel))),
      );
}

class _StraaleMaler extends CustomPainter {
  _StraaleMaler(this.vinkel) : super(repaint: vinkel);

  final ValueNotifier<double> vinkel;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.saveLayer(rect, Paint());
    final p = Paint()..color = const Color.fromRGBO(242, 193, 78, .22);
    final a0 = vinkel.value - math.pi / 2;
    for (var k = 0; k < 17; k++) {
      final a = a0 + k * 22 * math.pi / 180;
      canvas.drawPath(Path()..moveTo(c.dx, c.dy)..arcTo(rect, a, 8 * math.pi / 180, false)..close(), p);
    }
    canvas.drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = const RadialGradient(colors: [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)], stops: [0, .14, .62]).createShader(rect));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StraaleMaler old) => old.vinkel != vinkel;
}

/// The design's orange «Seil igjen» (h60, #F9A273 → #F26D3D 56 % → #DD5A25, inset .4, a 4 px #B8431A edge and a shadow,
/// 17.5/800, a 18 px refresh icon; pressed 3 px down).
class _OransjeKnapp extends StatefulWidget {
  const _OransjeKnapp({super.key, required this.label, required this.onTap, this.hoyde = 60, this.storrelse = 17.5, this.ikon = Icons.refresh_rounded});

  final String label;
  final VoidCallback onTap;

  /// The quay's «Sett seil» is 58 px with 17 px text and no icon (design «Fjordløpet · Start»).
  final double hoyde, storrelse;
  final IconData? ikon;

  @override
  State<_OransjeKnapp> createState() => _OransjeKnappState();
}

class _OransjeKnappState extends State<_OransjeKnapp> {
  bool _ned = false;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: widget.label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _ned = true),
          onTapUp: (_) => setState(() => _ned = false),
          onTapCancel: () => setState(() => _ned = false),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: widget.hoyde,
            transform: Matrix4.translationValues(0, _ned ? 3 : 0, 0),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFF9A273), Color(0xFFF26D3D), Color(0xFFDD5A25)], stops: [0, .56, 1]),
              boxShadow: _ned
                  ? const [BoxShadow(color: Color(0xFFB8431A), offset: Offset(0, 1))]
                  : const [BoxShadow(color: Color(0xFFB8431A), offset: Offset(0, 4)), BoxShadow(color: Color.fromRGBO(4, 18, 26, .9), offset: Offset(0, 14), blurRadius: 22, spreadRadius: -12)],
            ),
            foregroundDecoration: const _InsetTopp(.4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (widget.ikon != null) ...[Icon(widget.ikon, color: Colors.white, size: 18), const SizedBox(width: 10)],
              Flexible(child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: BergenTokens.display(widget.storrelse, weight: FontWeight.w800, color: Colors.white))),
            ]),
          ),
        ),
      );
}

/// The strip's status dot (design `lopPuls`: opacity .45 ↔ 1 in 1.8 s). The alpha is in the dot's colour (no opacity
/// layer) and it moves at 30 fps (the heat rule's status motion); still with Reduce Motion.
class _PulsPrikk extends StatefulWidget {
  const _PulsPrikk();

  @override
  State<_PulsPrikk> createState() => _PulsPrikkState();
}

class _PulsPrikkState extends State<_PulsPrikk> {
  final ValueNotifier<double> _a = ValueNotifier(1);
  final Stopwatch _sw = Stopwatch()..start();
  Timer? _t;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final rolig = MediaQuery.disableAnimationsOf(context);
    // Still with Reduce Motion, and in widget tests (no endless frames; as the quay's other loops, LopetScreen.hjemScene).
    if (rolig || !LopetScreen.hjemScene) {
      _t?.cancel();
      _t = null;
      _a.value = 1;
    } else {
      _t ??= Timer.periodic(const Duration(milliseconds: 33), (_) {
        final u = (_sw.elapsedMilliseconds % 1800) / 1800;
        _a.value = .45 + .55 * (.5 - .5 * math.cos(u * 2 * math.pi));
      });
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: CustomPaint(size: const Size(8, 8), painter: _PrikkMaler(_a)));
}

class _PrikkMaler extends CustomPainter {
  _PrikkMaler(this.a) : super(repaint: a);
  final ValueNotifier<double> a;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawCircle(size.center(Offset.zero), size.width / 2, Paint()..color = Color.fromRGBO(92, 224, 184, a.value));

  @override
  bool shouldRepaint(_PrikkMaler old) => old.a != a;
}

/// The design's `lopInn` (opacity 0 → 1, 14 px up → 0, ease-out): the end screen (.26 s) and the pause card (.28 s).
/// Not during play (no opacity layer over the running field, T30); still with Reduce Motion.
class _Inn extends StatelessWidget {
  const _Inn({required this.ms, required this.child});

  final int ms;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final rolig = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: rolig ? 1 : 0, end: 1),
      duration: Duration(milliseconds: rolig ? 0 : ms),
      curve: Curves.easeOut,
      // The same tree all along (a swap at the end would remount the child and restart its own animations); at
      // opacity 1 RenderOpacity paints straight through, no layer.
      builder: (_, u, c) => Opacity(opacity: u, child: Transform.translate(offset: Offset(0, 14 * (1 - u)), child: c)),
      child: child,
    );
  }
}

/// G1 H7: a text with a blurred shadow, drawn from an image made once per change of the text, its style or the pixel
/// ratio — Impeller has no raster cache and would blur the shadow again on every frame. The [Text] stays (transparent)
/// for layout, semantics and tests; the image holds the same glyphs at the device's pixels with a margin for the blur.
class _BaktTekst extends StatefulWidget {
  const _BaktTekst({required this.tekst, required this.stil, this.tekstKey});

  final String tekst;
  final TextStyle stil;
  final Key? tekstKey;

  @override
  State<_BaktTekst> createState() => _BaktTekstState();
}

class _BaktTekstState extends State<_BaktTekst> {
  ui.Image? _bilde;
  String? _nokkel;
  double _marg = 0;

  ui.Image? _lag(double dpr, TextScaler skala) {
    final st = widget.stil;
    final key = '${widget.tekst}|${st.hashCode}|$dpr|${skala.scale(100)}';
    if (key == _nokkel && _bilde != null) return _bilde;
    // The same text scaler as the Text it stands behind (the player's text size), so the glyphs land where it lays out.
    final tp = TextPainter(text: TextSpan(text: widget.tekst, style: st), textDirection: TextDirection.ltr, maxLines: 1, textScaler: skala)..layout();
    var m = 2.0;
    for (final sh in st.shadows ?? const <Shadow>[]) {
      m = math.max(m, sh.blurRadius * 2 + math.max(sh.offset.dx.abs(), sh.offset.dy.abs()) + 2);
    }
    final w = tp.width + 2 * m, h = tp.height + 2 * m;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..scale(dpr);
    tp.paint(c, Offset(m, m));
    tp.dispose();
    final bilde = rec.endRecording();
    final ny = bilde.toImageSync(math.max(1, (w * dpr).ceil()), math.max(1, (h * dpr).ceil()));
    bilde.dispose();
    _bilde?.dispose(); // the last frame's display list keeps its own reference
    _bilde = ny;
    _nokkel = key;
    _marg = m;
    return ny;
  }

  @override
  void dispose() {
    _bilde?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final img = _lag(dpr, MediaQuery.textScalerOf(context));
    return CustomPaint(
      painter: img == null ? null : _BaktTekstMaler(img, _marg, dpr),
      child: Text(widget.tekst, key: widget.tekstKey, maxLines: 1, style: widget.stil.copyWith(color: const Color(0x00000000), shadows: const [])),
    );
  }
}

class _BaktTekstMaler extends CustomPainter {
  _BaktTekstMaler(this.img, this.marg, this.dpr);

  final ui.Image img;
  final double marg, dpr;

  @override
  void paint(Canvas canvas, Size size) {
    final w = img.width / dpr, h = img.height / dpr;
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH(-marg, -marg, w, h), Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(_BaktTekstMaler old) => old.img != img || old.marg != marg || old.dpr != dpr;
}
