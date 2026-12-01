import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:google_maps_flutter_android/google_maps_flutter_android.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

/// Perf plan Step 7 (C8): what `main()` used to wait for before the first frame and the first frame does not need.
///
/// Each piece is a [SenStart]: it runs once, at its first use or shortly after the first frame, whichever comes
/// first; everyone who needs it awaits the same run; an error is caught and never reaches the caller.
///
///  * [Oppstart.stripe] — Stripe's settings. Every payment path awaits it (`useServerStripeKey`,
///    `kasseStripeNextAction`); the Stripe SDK also applies pending settings itself before any call.
///  * [Oppstart.kart] — the Google Maps renderer on Android. `AeKart` awaits it; a Sporing route starts it.
///  * [Oppstart.tidssoner] — the time zone table (synchronous and large): read at the first `tz.` use.
///  * the push set-up (`PushNotificationService.klargjor`) is started by [Oppstart.etterForsteBilde].
class SenStart {
  SenStart(this.navn, this._run, {this.proevIgjen = false});

  final String navn;
  Future<void> Function() _run;

  /// A failed run is tried again by the next caller (Stripe: the next payment); otherwise once is once.
  final bool proevIgjen;

  Future<void>? _f;
  bool _ferdig = false;
  bool _feilet = false;

  /// How many times the work has started (tests).
  @visibleForTesting
  int antall = 0;

  /// The work has run to its end (with or without an error).
  bool get ferdig => _ferdig;

  /// The last run ended in an error.
  bool get feilet => _feilet;

  /// Starts the work if nobody has, and completes when it is done. Never throws.
  Future<void> klar() {
    final f = _f;
    if (f != null && !(_feilet && proevIgjen)) return f;
    _feilet = false;
    _ferdig = false;
    return _f = _kjor();
  }

  Future<void> _kjor() async {
    antall++;
    try {
      await _run();
    } catch (e) {
      _feilet = true;
      debugPrint('Oppstart: $navn failed: $e');
    }
    _ferdig = true;
  }

  /// Tests: a fresh guard, optionally with other work.
  @visibleForTesting
  void nullstill([Future<void> Function()? run]) {
    _f = null;
    _ferdig = false;
    _feilet = false;
    antall = 0;
    if (run != null) _run = run;
  }
}

abstract final class Oppstart {
  /// Stripe's settings (the publishable key, the merchant id and the url scheme are set in `main()`, in memory;
  /// this sends them to the native SDK).
  static final SenStart stripe = SenStart('stripe', () => Stripe.instance.applySettings(), proevIgjen: true);

  /// The newest Maps renderer on Android. Must be asked for before the first map is created.
  static final SenStart kart = SenStart('kart', () async {
    final GoogleMapsFlutterPlatform maps = GoogleMapsFlutterPlatform.instance;
    if (maps is GoogleMapsFlutterAndroid) {
      await maps.initializeWithRenderer(AndroidMapRenderer.latest);
    }
  });

  static bool _tidssonerLest = false;

  /// The time zone table, read once at the first use. Synchronous: call it right before any `tz.` call.
  static void tidssoner() {
    if (_tidssonerLest) return;
    _tidssonerLest = true;
    try {
      tzdata.initializeTimeZones();
    } catch (e) {
      _tidssonerLest = false;
      debugPrint('Oppstart: tidssoner failed: $e');
    }
  }

  @visibleForTesting
  static bool get tidssonerLest => _tidssonerLest;

  @visibleForTesting
  static void nullstillTidssoner() => _tidssonerLest = false;

  /// How long after the first frame Stripe and Maps are warmed when nothing has asked for them: past the splash
  /// and Hjem's first paint, so the native work never competes with them.
  static const Duration varmOpp = Duration(seconds: 4);

  static bool _planlagt = false;
  static Timer? _varmTimer;

  /// Call before `runApp`: after the first frame [push] starts (the push set-up, in its old order), and
  /// [varmOpp] later Stripe and Maps are prepared so the first payment and the first map do not wait.
  static void etterForsteBilde({required Future<void> Function() push}) {
    if (_planlagt) return;
    _planlagt = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      unawaited(_trygt('push', push));
      _varmTimer = Timer(varmOpp, () {
        unawaited(kart.klar());
        unawaited(stripe.klar());
      });
    });
  }

  static Future<void> _trygt(String navn, Future<void> Function() run) async {
    try {
      await run();
    } catch (e) {
      debugPrint('Oppstart: $navn failed: $e');
    }
  }

  @visibleForTesting
  static void nullstillPlan() {
    _planlagt = false;
    _varmTimer?.cancel();
    _varmTimer = null;
  }
}
