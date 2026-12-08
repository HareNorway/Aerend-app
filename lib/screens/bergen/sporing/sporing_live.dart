import 'package:flutter/material.dart';

import '../../../data/ops/dispatch_v1.dart';
import '../../../data/ops/tracking_models.dart';
import '../../../data/ops/tracking_snapshot.dart';
import '../../common/auth/launch/lf_css.dart';
import 'sporing_bits.dart';
import 'sporing_copy.dart';
import 'sporing_tid.dart';

/// Live Tracking Step 6 (v1.1 §4.5, §5, §14; MSA §4, §5.3): what the snapshot says on the tracking screen — the pill,
/// the time block, the minute pill and its chips, the stepper's names and Ægil's line. Every text comes from the
/// snapshot, the server's clock ([naa]) and the calm clock; nothing here keeps a timer or a state of its own beyond
/// [SpRoligKlokke].
class SpLive {
  SpLive({required this.t, required this.s, required this.naa, required this.rolig, this.ingen, this.sisteFix});

  final OpsTracking t;
  final TrackingSnapshot s;

  /// The newest live position's fix (`tracking.position` on the socket), when one came after the snapshot's. Phone
  /// test 2026-12-08: a snapshot is applied only when its `seq` rises, and on the way it does not (seq 72 for the whole
  /// ride of order 783), so its `position` stayed the one from the pickup — 20 s later Ægil was dimmed and the time
  /// read «ca.» for the rest of the ride while the positions kept coming and he kept moving.
  final DateTime? sisteFix;

  /// Dispatch v3 Step 7: no courier by step 12 (the new window, the card, «Ny tid»); null = as v1.1.
  final SpIngenBud? ingen;

  /// The server's clock now.
  final DateTime naa;
  final SpRoligKlokke rolig;

  /// The stepper's stage for the snapshot (delivery orders; a pickup keeps the server's own stage).
  static int steg(TrackingSnapshot s, {int fallback = 0}) => switch (s.customerStatus) {
    TrackingSnapshot.placed => 0,
    TrackingSnapshot.preparing => 1,
    TrackingSnapshot.onTheWay || TrackingSnapshot.atDoor => 2,
    TrackingSnapshot.delivered => 3,
    _ => fallback,
  };

  bool get _hent => t.isPickup;
  bool get vedDora => s.isAtDoor && !_hent;
  bool get likeVed => s.isOnTheWay && s.near && !_hent;
  bool get paaVei => s.isOnTheWay && !_hent;

  /// «Budet melder at det er framme» (arrival by override past `tracking.arrival_far_m`).
  bool get langtUnna => vedDora && s.arrivedFar;

  /// How old the newest position is: from its fix, or from the pickup when none has come (MSA §4).
  Duration? get alder {
    if (!paaVei || !s.isLive) return null;
    final snapFix = s.position?.fixTs;
    final nyeste = sisteFix != null && (snapFix == null || sisteFix!.isAfter(snapFix)) ? sisteFix : snapFix;
    final fra = nyeste ?? s.times.pickedUpAt;
    if (fra == null) return null;
    final a = naa.difference(fra);
    return a.isNegative ? Duration.zero : a;
  }

  /// No position for `tracking.stale_after_s` (20 s): Ægil dimmed, «ca.» in the time, the chip (D10).
  bool get gammel => (alder?.inSeconds ?? 0) >= s.config.staleAfterS;

  /// No position for `tracking.lost_after_s` (120 s): Ægil's line about lost contact.
  bool get tapt => (alder?.inSeconds ?? 0) >= s.config.lostAfterS;

  // ── the pill ────────────────────────────────────────────────────────────

  /// «Like ved» and «Ved døra» are not stages (MSA §4): they change the pill, not the stepper's place.
  String pille(String serverLabel) {
    if (vedDora) return SporingCopy.live_stage_door;
    if (likeVed) return SporingCopy.live_stage_near;
    if (paaVei) return SporingCopy.stages(false)[2];
    return serverLabel;
  }

  /// The stepper: the third step reads «Ved døra» at the door (v1.1 §4.5).
  List<String> stegNavn() {
    final navn = [...SporingCopy.stages(_hent)];
    if (vedDora) navn[2] = SporingCopy.live_stage_door;
    return navn;
  }

  // ── the time block ──────────────────────────────────────────────────────

  /// The calm clock time for a point (null before pickup and at the door).
  DateTime? get klokke => paaVei && s.eta.isPoint ? rolig.oppdater(s.eta.at, naa) : null;

  /// The label over the time: «KOMMER», or the address at the door (MSA §4). Null: the screen's own.
  String? etaLabel() {
    if (vedDora) return (s.address?.label ?? '').toUpperCase();
    if (paaVei || (!_hent && s.customerStatus == TrackingSnapshot.preparing) || (!_hent && s.customerStatus == TrackingSnapshot.placed)) {
      return SporingCopy.a1_sporing_kommer;
    }
    return null;
  }

  /// The time: «18:15», «ca. 18:19», the window «11:02–11:16», «BUDET ER HER», «Budet melder at det er framme».
  /// Null: the screen's own (delivered, pickup, cancelled).
  String? etaTid() {
    if (vedDora) return langtUnna ? SporingCopy.live_time_override : SporingCopy.live_time_door;
    final k = klokke;
    if (paaVei && k != null) return gammel ? SporingCopy.live_time_ca(SpTid.klokke(k)) : SpTid.klokke(k);
    final e = s.eta;
    // Dispatch v3 Step 7 (guide §5, §11): the new window the customer was given — it stays when a courier takes the trip.
    final nv = ingen?.vindu;
    if (!_hent && nv != null && (s.customerStatus == TrackingSnapshot.preparing || s.customerStatus == TrackingSnapshot.placed)) {
      final v = rolig.vindu(nv.fra, nv.til);
      return SpTid.vindu(v.fra, v.til);
    }
    if (!_hent && e.isWindow && (s.customerStatus == TrackingSnapshot.preparing || s.customerStatus == TrackingSnapshot.placed)) {
      // Dispatch v1.1 (guide §11): never before the latest window the customer saw.
      final v = rolig.vindu(e.from!, e.to!);
      return SpTid.vindu(v.fra, v.til);
    }
    return null;
  }

  /// 40 dp; «BUDET ER HER» 27, the far-away text 17, an old position 34 (step plan §3.2).
  double? etaStorrelse() {
    if (vedDora) return langtUnna ? 17 : 27;
    if (paaVei && gammel) return 34;
    return null;
  }

  // ── the minute row ──────────────────────────────────────────────────────

  /// «om 6 min», «om ca. 6 min», «under 1 min», «straks»; null at the door, delivered, cancelled, pickup.
  String? minutter() {
    if (_hent || vedDora || s.isDelivered || s.isCancelled) return null;
    final k = klokke;
    final SpMinutter m;
    final nv = ingen?.vindu;
    if (paaVei && k != null) {
      m = SpTid.punktMinutter(k, naa, gammel: gammel);
    } else if (nv != null && !paaVei) {
      final v = rolig.vindu(nv.fra, nv.til);
      m = SpTid.vinduMinutter(v.fra, v.til, naa);
    } else if (s.eta.isWindow) {
      final v = rolig.vindu(s.eta.from!, s.eta.to!);
      m = SpTid.vinduMinutter(v.fra, v.til, naa);
    } else {
      return null;
    }
    return switch (m.tekst) {
      SpMinTekst.om => SporingCopy.live_min_om(m.n),
      SpMinTekst.omCa => SporingCopy.live_min_ca(m.n),
      SpMinTekst.under1 => SporingCopy.live_min_under,
      SpMinTekst.straks => SporingCopy.live_min_straks,
    };
  }

  /// The box's «ca. N min» (MSA §7.1): the same minutes as the minute pill, from the calm clock.
  int? boksMinutter() {
    final k = klokke;
    if (!paaVei || k == null) return null;
    return SpTid.punktMinutter(k, naa, gammel: gammel).n;
  }

  /// «Sist oppdatert for 35 s siden» while the position is old (MSA §4).
  String? alderChip() {
    if (!gammel) return null;
    final a = SpAlder.tekst(alder!);
    return SporingCopy.live_stale(s: a.s, min: a.min);
  }

  /// «Ett stopp før deg» (v1.1 §8.6), on the way and not old.
  String? stoppChip() => paaVei && s.stopsBefore > 0 && !gammel ? SporingCopy.live_stop_chip : null;

  /// «Ny tid 11:14» for `tracking.later_line_s` after the time moved `tracking.later_line_min` later.
  String? nyTid() {
    final n = rolig.nyTid(naa);
    return n == null ? null : SporingCopy.live_new_time(SpTid.klokke(n));
  }

  // ── Ægil's line ─────────────────────────────────────────────────────────

  /// Ægil's line from the snapshot (v1.1 §14, MSA §4, §16). [fallback]: the screen's own line for the stages the
  /// snapshot does not word (the kitchen, delivered, cancelled).
  String linje(String fallback) {
    final butikk = s.store?.name ?? t.store?.name ?? '';
    final adresse = s.address?.label ?? '';
    if (vedDora) return langtUnna ? SporingCopy.live_line_override : SporingCopy.live_line_at_door(adresse);
    if (dispatchLinje(butikk) case final l?) return l;
    if (s.customerStatus == TrackingSnapshot.preparing && !_hent) {
      return switch (s.courierProgress) {
        'en_route_pickup' => SporingCopy.live_line_to_store(butikk),
        'at_pickup' => SporingCopy.live_line_at_store(butikk),
        _ => fallback,
      };
    }
    if (!paaVei) return fallback;
    if (!s.isLive) return SporingCopy.live_line_status;
    if (tapt) return SporingCopy.live_line_lost;
    if (likeVed) return SporingCopy.live_line_near;
    final k = klokke;
    final ord = SporingCopy.live_min_words(k == null ? 0 : SpTid.linjeMinutter(k, naa));
    if (s.stopsBefore > 0) return SporingCopy.live_line_stop_first(ord);
    if (s.position?.moving == false) return SporingCopy.live_line_waiting(ord, adresse);
    return SporingCopy.live_line_on_way(s.courier?.vehicleKind, butikk, ord, adresse);
  }

  /// Dispatch v1 (Annex A.1, CONTRACT §1.3): Ægil's line before pickup for an order paid in courier_first — held,
  /// a courier booked who has not left, a courier who fell away. Null: not such an order, or a state the old lines
  /// word (`en_route_pickup`, `at_pickup`, after pickup). Nothing here says a courier is on the way (D25).
  String? dispatchLinje(String butikk) {
    final d = s.dispatch;
    if (d == null || _hent || s.isCancelled || paaVei || s.isDelivered) return null;
    final fremdrift = s.courierProgress ?? 'none';
    final klar = s.state == 'ready';
    if (d.held && d.kitchenStartAt != null) return SporingCopy.dsp_held(butikk, DispatchTid.klokke(d.kitchenStartAt!));
    // Dispatch v3 Step 7 (guide §5): no courier yet at step 12.
    if (ingen?.aktiv == true) return SporingCopy.dsp_ingen_bud_aegil;
    // v3 Step 9 (guide §9): a scheduled order has no missing-courier line.
    if (d.handedBack && !d.scheduled && fremdrift == 'none') return klar ? SporingCopy.dsp_nytt_bud_klar : SporingCopy.dsp_nytt_bud(butikk);
    if (fremdrift == 'assigned') {
      if (klar) return SporingCopy.dsp_klar_bud_klart;
      return s.customerStatus == TrackingSnapshot.preparing ? SporingCopy.dsp_bud_klart(butikk) : SporingCopy.dsp_har_bestillingen(butikk);
    }
    return null;
  }

  /// «Maten er klar» (Annex A.1): the courier fell away and the food is ready. Dispatch v3 Step 7 (guide §5, §11): also
  /// with the new time, and it stays when a courier takes the trip («Maten er klar» never goes back).
  String? matenKlarChip() {
    final d = s.dispatch;
    if (d == null || _hent || s.state != 'ready' || paaVei || d.scheduled) return null;
    final falt = d.handedBack && (s.courierProgress ?? 'none') == 'none';
    if (!falt && ingen?.nyTid != true) return null;
    return SporingCopy.dsp_chip_maten_klar;
  }

  /// Dispatch v3 Step 7 (guide §5): the chip «Ny tid» beside the time block while the new window is shown.
  String? nyTidChip() => !_hent && !paaVei && !vedDora && !s.isDelivered && !s.isCancelled && ingen?.nyTid == true ? SporingCopy.dsp_chip_ny_tid : null;

  /// Changes when a text on the screen that the clock drives changes — the 1 Hz ticker redraws only then.
  String get tikkNokkel => '${minutter()}|${alderChip()}|${nyTid()}|$tapt|$gammel|${klokke?.millisecondsSinceEpoch}';
}

/// The minute row's dark chips (step plan §3.2): 24 high, rgba(10,32,42,.6), 10.5 dp w800, popping in with
/// `etaPopp` .5 s (.3,1.4,.5,1). «Ett stopp før deg» carries a 6 dp gull dot, «Sist oppdatert…» an 11 dp clock.
class SpLiveChip extends StatelessWidget {
  const SpLiveChip({super.key, required this.tekst, this.prikk, this.klokke = false});

  final String tekst;
  final Color? prikk;
  final bool klokke;

  @override
  Widget build(BuildContext context) => SpEtaPopp(
    child: Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: rgba(10, 32, 42, .6),
        boxShadow: [BoxShadow(color: rgba(4, 20, 28, .5), offset: const Offset(0, 4), blurRadius: 8, spreadRadius: -4)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (prikk != null) ...[
            Container(width: 6, height: 6, decoration: BoxDecoration(shape: BoxShape.circle, color: prikk)),
            const SizedBox(width: 5),
          ],
          if (klokke) ...[
            const Icon(Icons.schedule_rounded, size: 11, color: Color(0xFFBFD8DF)),
            const SizedBox(width: 4),
          ],
          Text(tekst, style: inter(10.5, weight: FontWeight.w800, color: Colors.white)),
        ],
      ),
    ),
  );
}

/// Dispatch v3 Step 7 (CONTRACT-V3 §3.2; customer guide §5 «No courier yet», §10, §11): what Sporing reads from
/// `dispatch.no_courier` and `dispatch.collected` — from the v2 snapshot or the old payload alike. Absent fields: nothing
/// here is on, and the screen is v1.1's.
class SpIngenBud {
  SpIngenBud._(this.ordre, this.d, this.state, this.fremdrift, this.hent);

  /// [raw] is the tracking answer (snapshot or old payload); [hent] the order is a pickup (also after «Jeg henter selv»).
  /// The new window is remembered for the order ([SpIngenBudMinne]): it stays when a courier takes the trip.
  factory SpIngenBud.fra(int ordre, Map<String, dynamic> raw, {required bool hent}) {
    final d = TrackingDispatch.fromJson(raw['dispatch']);
    final s = SpIngenBud._(ordre, d, '${raw['state'] ?? ''}', raw['courier_progress']?.toString(), hent);
    final n = d?.noCourier;
    if (n != null && !hent && s._iButikken) SpIngenBudMinne._vindu[ordre] = (fra: n.windowFrom, til: n.windowTo);
    return s;
  }

  static const Set<String> _butikkStates = {'placed', 'accepted', 'seen', 'ready'};

  final int ordre;
  final TrackingDispatch? d;
  final String state;
  final String? fremdrift;
  final bool hent;

  bool get _iButikken => _butikkStates.contains(state);
  bool get klar => state == 'ready';

  /// No courier holds the trip at step 12: Ægil's line, the kitchen bubble and the card.
  bool get aktiv => !hent && _iButikken && d?.noCourier != null && (fremdrift ?? 'none') == 'none';

  /// The card «Vi har ikke funnet et bud ennå» — until «Greit» on this device.
  bool get kort => aktiv && !SpIngenBudMinne.lukket.contains(ordre);

  /// «Jeg henter selv» on the card (`can_collect`); never a cancel (D28).
  bool get kanHente => kort && d!.noCourier!.canCollect;

  /// The new window while the food is in the store: the server's, else the one this order showed before.
  ({DateTime fra, DateTime til})? get vindu {
    if (hent || !_iButikken) return null;
    final n = d?.noCourier;
    // Review K2: the server's kept window after a courier's yes (it survives a restart), else what this run showed.
    return n != null ? (fra: n.windowFrom, til: n.windowTo) : (d?.newWindow ?? SpIngenBudMinne._vindu[ordre]);
  }

  /// «Ny tid» stays beside the time block, also after a courier took the trip (guide §11).
  bool get nyTid => vindu != null;

  /// The kitchen bubble: «Maten lages. Vi leter fortsatt etter et bud.» / «Maten er klar. Nå venter vi bare på et bud.»
  /// — and the second once a courier on its way to the store took the trip after the new time. Null = today's bubble.
  String? get boble {
    if (aktiv) return klar ? SporingCopy.dsp_kjokken_venter : SporingCopy.dsp_kjokken_leter;
    if (nyTid && klar && fremdrift == 'en_route_pickup') return SporingCopy.dsp_kjokken_venter;
    return null;
  }

  /// The customer chose «Jeg henter selv».
  bool get hentetSelv => d?.collected == true;
}

/// Dispatch v3 Step 7: per order, for the app's run — the new window the customer saw (it stays, guide §11) and the
/// card closed with «Greit» (on this device).
abstract final class SpIngenBudMinne {
  static final Map<int, ({DateTime fra, DateTime til})> _vindu = {};
  static final Set<int> lukket = {};

  /// Tests.
  static void glem() {
    _vindu.clear();
    lukket.clear();
  }
}

/// The gull dot of «Ett stopp før deg».
const Color kSpGull = Color(0xFFF2C14E);

