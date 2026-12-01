import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/ops/dispatch_v1.dart';
import '../../../networking/ops/ops_customer_api.dart';
import '../../common/home/bergen/bergen_kit.dart';
import '../kit/ae_primitiver.dart';
import '../kit/bergen_css.dart';
import '../kit/bergen_kit.dart';
import '../sporing/sporing_copy.dart';
import 'kasse_copy.dart';
import 'kurv_screen.dart' show KurvScreen;

/// Dispatch v1 (spec v2.2 §8.5, Annex A.1; CONTRACT §1.3): «Finner bud» — the step between «Betalt» and Sporing
/// while a courier is being found for a paid order (`state = booking`; the store does not have the order yet).
///
/// It polls the tracking every 2 s: `booked` / `placed` (the courier said yes) → Sporing; cancelled with
/// `no_courier_before_store` → «Vi fant ikke bud» ([AvlystScreen]). It never lasts longer than the order's
/// `booking_deadline_at` (booking start + 90 s): past it and a small grace it reads the tracking once more and then
/// hands over to Sporing whatever it says. «Avbryt bestillingen» posts `cancel_booking`; 200 or 409 `TOO_LATE`
/// (the store already has it) both go on to Sporing, which shows the order as it now is.
///
/// No design file: the Bergen fjord screen with the texts of spec §15.2, word for word.
class FinnerBudScreen extends StatefulWidget {
  const FinnerBudScreen({super.key, required this.orderId, this.butikk, this.frist, this.customerApi, this.manus, this.naa});

  final int orderId;

  /// The store's name for the line; read from the tracking when not given.
  final String? butikk;

  /// `dispatch.booking_deadline_at` when the caller has it.
  final DateTime? frist;
  final OpsCustomerApi? customerApi;

  /// Debug harness (`finnerBud`): a scripted outcome instead of the network.
  final FinnerBudManus? manus;

  /// The clock (tests).
  final DateTime Function()? naa;

  static const Duration pollEvery = Duration(seconds: 2);

  /// Test seam: the Sporing route this screen hands over to (null: the app's `/bergen/sporing/{id}`).
  @visibleForTesting
  static Route<void> Function(int orderId)? sporingRute;

  /// «Never more than 90 s» (A.2), counted from the screen when the order carries no deadline.
  static const Duration maks = Duration(seconds: 90);

  /// After the deadline: one more read this long after it, then Sporing.
  static const Duration grace = Duration(seconds: 4);

  /// True while «Finner bud» belongs on screen for this tracking answer: in booking and before the deadline (plus the
  /// grace). Sporing asks this to hand a booking order over (an order opened from the list or a push).
  static bool vises(DispatchBooking b, {DateTime? naa}) {
    if (!b.isBooking) return false;
    final frist = b.dispatch?.bookingDeadlineAt ?? b.dispatch?.bookingStartedAt?.add(maks);
    if (frist == null) return true;
    return (naa ?? DateTime.now()).isBefore(frist.add(grace));
  }

  /// The route Betalt and Sporing push (no transition of its own: Betalt slides its water off it).
  static Route<void> rute({required int orderId, String? butikk, DateTime? frist, FinnerBudManus? manus}) => PageRouteBuilder<void>(
    settings: RouteSettings(name: '/bergen/finner-bud/$orderId'),
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (_, __, ___) => FinnerBudScreen(orderId: orderId, butikk: butikk, frist: frist, manus: manus),
  );

  @override
  State<FinnerBudScreen> createState() => _FinnerBudScreenState();
}

/// The `finnerBud` harness key's script: after [etter], [utfall] — `booked` (on to Sporing) or `avlyst` (the
/// call-off screen); null keeps the screen in booking.
class FinnerBudManus {
  const FinnerBudManus({this.utfall, this.etter = const Duration(seconds: 4)});

  final String? utfall;
  final Duration etter;
}

class _FinnerBudScreenState extends State<FinnerBudScreen> {
  Timer? _poll;
  Timer? _fristT;
  String? _butikk;
  DateTime? _frist;
  late final DateTime _start = _naa();
  bool _ferdig = false;
  bool _avbryter = false;
  bool _sjekker = false;

  OpsCustomerApi get _api => widget.customerApi ?? OpsCustomerApi();
  DateTime _naa() => (widget.naa ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _butikk = widget.butikk;
    _frist = widget.frist;
    final manus = widget.manus;
    if (manus != null) {
      if (manus.utfall != null) {
        _poll = Timer(manus.etter, () => manus.utfall == 'avlyst' ? _tilAvlyst() : _tilSporing());
      }
      return;
    }
    _settFrist();
    _sjekk();
    _poll = Timer.periodic(FinnerBudScreen.pollEvery, (_) => _sjekk());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _fristT?.cancel();
    super.dispose();
  }

  /// The hard stop: the deadline (or 90 s from here) plus the grace — then one last read, then Sporing.
  void _settFrist() {
    _fristT?.cancel();
    final frist = (_frist ?? _start.add(FinnerBudScreen.maks)).add(FinnerBudScreen.grace);
    final vent = frist.difference(_naa());
    _fristT = Timer(vent.isNegative ? Duration.zero : vent, () async {
      _poll?.cancel();
      await _sjekk(siste: true);
      if (mounted && !_ferdig) _tilSporing();
    });
  }

  Future<void> _sjekk({bool siste = false}) async {
    if (_ferdig || (_sjekker && !siste)) return;
    _sjekker = true;
    try {
      final json = await _api.tracking(widget.orderId);
      if (!mounted || _ferdig) return;
      final b = DispatchBooking.fromTracking(json);
      if (_butikk == null && b.storeName != null && b.storeName!.isNotEmpty) setState(() => _butikk = b.storeName);
      final frist = b.dispatch?.bookingDeadlineAt;
      if (frist != null && frist != _frist) {
        _frist = frist;
        _settFrist();
      }
      if (b.isCalledOff) {
        _tilAvlyst();
      } else if (!b.isBooking) {
        _tilSporing();
      }
    } catch (_) {
      // Offline for a moment: the next tick reads again; the deadline still ends the screen.
    } finally {
      _sjekker = false;
    }
  }

  void _tilSporing() {
    if (_ferdig || !mounted) return;
    _ferdig = true;
    _poll?.cancel();
    _fristT?.cancel();
    final side = FinnerBudScreen.sporingRute?.call(widget.orderId) ??
        BergenRoutes.generate(RouteSettings(name: '/bergen/sporing/${widget.orderId}', arguments: const {'fersk': '1'}));
    if (side == null) {
      Navigator.of(context).maybePop();
      return;
    }
    Navigator.of(context).pushReplacement(side);
  }

  void _tilAvlyst() {
    if (_ferdig || !mounted) return;
    _ferdig = true;
    _poll?.cancel();
    _fristT?.cancel();
    Navigator.of(context).pushReplacement(AvlystScreen.rute(orderId: widget.orderId));
  }

  Future<void> _avbryt() async {
    if (_avbryter || _ferdig) return;
    setState(() => _avbryter = true);
    if (widget.manus != null) {
      _tilSporing();
      return;
    }
    try {
      final r = await _api.cancelBooking(widget.orderId);
      if (!mounted) return;
      // 200: called off; 409 TOO_LATE: the store has it. Sporing shows which.
      if (r.status == 200 || r.status == 409) {
        _tilSporing();
        return;
      }
    } catch (_) {
      // Fall through to the toast.
    }
    if (!mounted) return;
    setState(() => _avbryter = false);
    showBergenToast(context, BergenRoutes.provIgjen);
  }

  @override
  Widget build(BuildContext context) {
    final butikk = (_butikk ?? '').trim();
    return DispatchSkjerm(
      key: const Key('dsp_finner_bud'),
      ikon: const _Leter(),
      tittel: KasseCopy.dsp_finner_tittel,
      linje: KasseCopy.dsp_finner_linje(butikk.isEmpty ? SporingCopy.a1_sporing_Butikken : butikk),
      lenke: (key: const Key('dsp_finner_avbryt'), label: KasseCopy.dsp_avbryt_bestillingen, onTap: _avbryter ? null : _avbryt),
    );
  }
}

/// Dispatch v1 (Annex A.1, «booking · no courier said yes»): «Vi fant ikke bud» — the order is called off and the
/// customer is not charged. «Prøv igjen» opens Kassen (the server has put the basket back); «Hent selv» opens Kassen
/// in pickup.
class AvlystScreen extends StatelessWidget {
  const AvlystScreen({super.key, required this.orderId});

  final int orderId;

  static Route<void> rute({required int orderId}) => PageRouteBuilder<void>(
    settings: RouteSettings(name: '/bergen/avlyst/$orderId'),
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (_, __, ___) => AvlystScreen(orderId: orderId),
  );

  void _tilKassen(BuildContext context, {required bool henting}) {
    KurvScreen.apneHenting = henting;
    final kurv = BergenRoutes.generate(const RouteSettings(name: '/bergen/kurv'));
    if (kurv == null) {
      Navigator.of(context).maybePop();
      return;
    }
    Navigator.of(context).pushReplacement(kurv);
  }

  @override
  Widget build(BuildContext context) {
    return DispatchSkjerm(
      key: const Key('dsp_avlyst'),
      ikon: const _Avlyst(),
      tittel: KasseCopy.dsp_avlyst_tittel,
      linje: KasseCopy.dsp_avlyst_linje,
      knapp: (key: const Key('dsp_avlyst_prov_igjen'), label: KasseCopy.dsp_prov_igjen, onTap: () => _tilKassen(context, henting: false)),
      lenke: (key: const Key('dsp_avlyst_hent_selv'), label: KasseCopy.dsp_hent_selv, onTap: () => _tilKassen(context, henting: true)),
    );
  }
}

typedef DispatchHandling = ({Key key, String label, VoidCallback? onTap});

/// The fjord screen both steps share: the mark in a glass ring, the title, the line, an optional orange pill and a
/// text link at the foot.
class DispatchSkjerm extends StatelessWidget {
  const DispatchSkjerm({super.key, required this.ikon, required this.tittel, required this.linje, this.knapp, this.lenke});

  final Widget ikon;
  final String tittel;
  final String linje;
  final DispatchHandling? knapp;
  final DispatchHandling? lenke;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final mq = MediaQuery.of(context);
    // The fjord scene is dark in Mørk and Lys alike: the status bar keeps light icons (as Ægil's screen).
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFF1E4F5C),
        body: DecoratedBox(
          decoration: const BoxDecoration(gradient: kBergenScreenGradient),
          child: Padding(
            padding: EdgeInsets.fromLTRB(24 * s, mq.padding.top + 24 * s, 24 * s, mq.padding.bottom + 24 * s),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(flex: 3),
                Center(child: ikon),
                SizedBox(height: 28 * s),
                Text(tittel, textAlign: TextAlign.center, style: bDisplay(context, 26, letterSpacingEm: -.03, height: 1.1)),
                SizedBox(height: 12 * s),
                Text(linje, textAlign: TextAlign.center, style: bText(context, 14.5, weight: FontWeight.w600, height: 1.45, color: rgba(255, 255, 255, .8))),
                const Spacer(flex: 4),
                if (knapp case final k?) ...[
                  AeKnappPille(key: k.key, label: k.label, onPressed: k.onTap),
                  SizedBox(height: 14 * s),
                ],
                if (lenke case final l?)
                  Center(
                    child: Semantics(
                      button: true,
                      child: GestureDetector(
                        key: l.key,
                        behavior: HitTestBehavior.opaque,
                        onTap: l.onTap,
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 16 * s, vertical: 12 * s),
                          child: Text(
                            l.label,
                            style: bText(
                              context,
                              14,
                              weight: FontWeight.w800,
                              color: rgba(255, 255, 255, l.onTap == null ? .4 : .92),
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
    );
  }
}

/// The ring while a courier is being found: a mint spinner in a glass disc (still under reduced motion).
class _Leter extends StatelessWidget {
  const _Leter();

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final rolig = MediaQuery.disableAnimationsOf(context);
    return _Skive(
      child: SizedBox(
        width: 44 * s,
        height: 44 * s,
        child: CircularProgressIndicator(strokeWidth: 3.2 * s, value: rolig ? .7 : null, color: const Color(0xFF5CE0B8), backgroundColor: rgba(255, 255, 255, .14)),
      ),
    );
  }
}

/// The call-off mark: the cross in the same disc.
class _Avlyst extends StatelessWidget {
  const _Avlyst();

  @override
  Widget build(BuildContext context) => _Skive(child: Icon(Icons.close_rounded, size: 40 * context.bs, color: const Color(0xFFF2C14E)));
}

class _Skive extends StatelessWidget {
  const _Skive({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return Container(
      width: 104 * s,
      height: 104 * s,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: rgba(255, 255, 255, .1),
        border: Border.all(color: rgba(255, 255, 255, .22)),
        boxShadow: [BoxShadow(color: rgba(4, 18, 26, .55), offset: Offset(0, 14 * s), blurRadius: 26 * s, spreadRadius: -12 * s)],
      ),
      child: child,
    );
  }
}
