import 'dart:async';

import 'package:flutter/widgets.dart';

import 'insights.dart';

/// The impression rule (spec §3.5, TI9) as pure logic: an item counts when at least half of its card has been on the
/// screen for `impression_ms`, once per item, list and session. Counted items are held in memory and become events when
/// the user leaves the screen ([drain]).
class ImpressionCounter {
  ImpressionCounter({required this.minMs});

  final int minMs;
  final Map<String, _Seen> _open = <String, _Seen>{};

  /// list|type|id already sent in this session.
  final Set<String> _sent = <String>{};

  static String key(String list, String itemType, String itemId) => '$list|$itemType|$itemId';

  /// The item's visible share now (0–1).
  void observe({required String list, required String itemType, required String itemId, required int position, required double fraction, required DateTime now}) {
    final String k = key(list, itemType, itemId);
    if (_sent.contains(k)) return;
    final _Seen s = _open.putIfAbsent(k, () => _Seen(list, itemType, itemId, position));
    s.position = position;
    if (fraction >= 0.5) {
      s.since ??= now;
    } else if (s.since != null) {
      s.totalMs += now.difference(s.since!).inMilliseconds;
      s.since = null;
    }
  }

  /// Closes the open intervals and returns the items that qualified, once per session. Items that did not qualify are
  /// forgotten (they start again on the next screen).
  List<Map<String, Object?>> drain(DateTime now) {
    final List<Map<String, Object?>> out = <Map<String, Object?>>[];
    for (final MapEntry<String, _Seen> e in _open.entries) {
      final _Seen s = e.value;
      final int ms = s.totalMs + (s.since == null ? 0 : now.difference(s.since!).inMilliseconds);
      if (ms >= minMs) {
        _sent.add(e.key);
        out.add(<String, Object?>{'list': s.list, 'item_type': s.itemType, 'item_id': s.itemId, 'position': s.position, 'visible_ms': ms});
      }
    }
    _open.clear();
    return out;
  }

  /// A new session counts every item again.
  void newSession() {
    _open.clear();
    _sent.clear();
  }
}

class _Seen {
  _Seen(this.list, this.itemType, this.itemId, this.position);
  final String list;
  final String itemType;
  final String itemId;
  int position;
  DateTime? since;
  int totalMs = 0;
}

/// Measures the registered cards every 250 ms while the app is in the foreground and a card is on a current route, and
/// feeds [ImpressionCounter]. No timer runs when no card is registered.
class InsightsImpressionTracker {
  InsightsImpressionTracker(this._c);

  final Insights _c;
  late final ImpressionCounter counter = ImpressionCounter(minMs: _c.config.impressionMs);
  final Set<_InsightsImpressionState> _cards = <_InsightsImpressionState>{};
  Timer? _timer;
  bool _paused = false;
  String _session = '';

  void _add(_InsightsImpressionState s) {
    _cards.add(s);
    _ensureTimer();
  }

  void _remove(_InsightsImpressionState s) {
    _cards.remove(s);
    if (_cards.isEmpty) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _ensureTimer() {
    if (_paused || _timer != null || _cards.isEmpty || !_c.enabled) return;
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => measure());
  }

  /// One measurement of every registered card (public for tests).
  void measure() {
    if (_c.consent != true) return;
    if (_c.sessionId != _session) {
      _session = _c.sessionId;
      counter.newSession();
    }
    final DateTime now = DateTime.now();
    for (final _InsightsImpressionState s in _cards.toList()) {
      final double f = s.visibleFraction();
      counter.observe(list: s.widget.list, itemType: s.widget.itemType, itemId: s.widget.itemId, position: s.widget.position, fraction: f, now: now);
    }
  }

  /// The user left the screen (or the app): qualified impressions become `impression` events.
  void drain(DateTime now) {
    if (_c.consent != true) {
      counter.drain(now);
      return;
    }
    for (final Map<String, Object?> p in counter.drain(now)) {
      _c.track('impression', p);
    }
  }

  void pause() {
    _paused = true;
    _timer?.cancel();
    _timer = null;
  }

  void resume() {
    _paused = false;
    _ensureTimer();
  }

  void reset() => counter.newSession();
}

/// Wraps a card that can be shown in a list (home rail, category, search, feed). Spec §3.4: list, item type and id,
/// position, time visible.
class InsightsImpression extends StatefulWidget {
  const InsightsImpression({super.key, required this.list, required this.itemType, required this.itemId, required this.position, required this.child, this.active = true});

  /// `home_rail` · `category` · `search` · `feed` (plus the rail's own key, e.g. `home_rail:stores`).
  final String list;

  /// `store` · `product` · `post` · `offer` · `surprise_bag`.
  final String itemType;
  final String itemId;
  final int position;
  final Widget child;

  /// False while the card is on screen but not facing the customer (the back cards of the home rail's turntable): it
  /// does not count then. The widget stays in the tree, so the card is never rebuilt for it.
  final bool active;

  @override
  State<InsightsImpression> createState() => _InsightsImpressionState();
}

class _InsightsImpressionState extends State<InsightsImpression> {
  @override
  void initState() {
    super.initState();
    Insights.i.impressions._add(this);
  }

  @override
  void dispose() {
    Insights.i.impressions._remove(this);
    super.dispose();
  }

  /// The share of the card that is on the screen and inside its scroll view, 0 when its route is covered or its tab is
  /// off stage.
  double visibleFraction() {
    if (!mounted || !widget.active) return 0;
    final ModalRoute<Object?>? route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return 0;
    if (!TickerMode.valuesOf(context).enabled) return 0;
    final RenderObject? ro = context.findRenderObject();
    if (ro is! RenderBox || !ro.attached || !ro.hasSize || ro.size.isEmpty) return 0;
    Rect card = ro.localToGlobal(Offset.zero) & ro.size;
    final Size screen = MediaQuery.maybeSizeOf(context) ?? Size.zero;
    Rect visible = Offset.zero & screen;
    final ScrollableState? scroll = Scrollable.maybeOf(context);
    final RenderObject? sro = scroll?.context.findRenderObject();
    if (sro is RenderBox && sro.attached && sro.hasSize) visible = visible.intersect(sro.localToGlobal(Offset.zero) & sro.size);
    final Rect inter = card.intersect(visible);
    if (inter.width <= 0 || inter.height <= 0) return 0;
    return (inter.width * inter.height) / (card.width * card.height);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
