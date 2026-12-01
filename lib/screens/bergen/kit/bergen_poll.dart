import 'dart:async';

import 'package:flutter/widgets.dart';

/// Perf plan Step 7 (C9): a poll that rests while the app is in the background.
///
/// Used like `Timer.periodic`: [hent] runs every [hvert] and [cancel] ends it. While the app is not in the
/// foreground (`AppLifecycleState` other than `resumed`: the screen is off, another app is in front, the app
/// switcher is open) the timer is stopped, so nothing is fetched for a screen nobody sees. Back in the
/// foreground [hent] runs once at once — what was missed shows without waiting a whole interval — and the
/// timer goes on at the same pace. The interval and what the person sees are unchanged.
class BergenPoll with WidgetsBindingObserver {
  BergenPoll(this.hvert, this.hent) {
    WidgetsBinding.instance.addObserver(this);
    final s = WidgetsBinding.instance.lifecycleState;
    // No state yet (start-up, tests) counts as the foreground.
    if (s == null || s == AppLifecycleState.resumed) _start();
  }

  final Duration hvert;
  final FutureOr<void> Function() hent;

  Timer? _t;
  bool _avsluttet = false;

  /// Not cancelled (as `Timer.isActive`): it may be resting in the background.
  bool get isActive => !_avsluttet;

  /// Resting: the app is in the background and nothing is fetched.
  bool get hviler => !_avsluttet && _t == null;

  void _start() {
    _t?.cancel();
    _t = Timer.periodic(hvert, (_) => hent());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_avsluttet) return;
    if (state == AppLifecycleState.resumed) {
      if (_t != null) return;
      // Start the timer first: [hent] may cancel this poll.
      _start();
      hent();
    } else {
      _t?.cancel();
      _t = null;
    }
  }

  void cancel() {
    if (_avsluttet) return;
    _avsluttet = true;
    _t?.cancel();
    _t = null;
    WidgetsBinding.instance.removeObserver(this);
  }
}
