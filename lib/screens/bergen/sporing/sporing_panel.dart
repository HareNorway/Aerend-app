
import '../lopet/lopet_copy.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kDebugMode;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../data/ops/betaling_merke.dart';
import '../../../data/ops/bud_for_kjokken.dart';
import '../../../data/ops/fee_quote.dart';
import '../../../data/ops/tracking_models.dart';
import '../../../main.dart' show languages;
import '../../common/auth/launch/lf_css.dart';
import '../../common/auth/launch/lf_motion.dart';
import '../../common/auth/launch/lf_widgets.dart';
import '../../common/home/bergen/bergen_kit.dart' show bergenSvg;
import '../ai/ai_bits.dart';
import 'leveringskode_card.dart';
import 'sp_lopet_flis.dart';
import 'sporing_bits.dart';
import 'sp_loop.dart';
import 'sporing_copy.dart';
import '../../../networking/ops/cus_api.dart' show CusIssue;
import '../hjelp/noe_galt_sheet.dart' show IssueSakRad, NoeGaltRad;
import 'takk_ark.dart' show CusTakkCopy;
import '../aegil/aegil_bits.dart' show AeGevir;
import '../hjem/hjem_harness.dart' show HjemHarness;
import '../aegil/aegil_verktoy.dart' show AeVerktoyCopy;
import '../kit/ae_mynt.dart' show AeMynt;
import '../kit/bergen_perf.dart';
import '../kasse/fee_breakdown_sheet.dart';
import '../onboarding/onb_maal.dart';
import '../kasse/kasse_copy.dart' show KasseCopy;
import '../../../networking/ops/ops_kasse_api.dart' show OpsKasseApi;
import '../../../utils/shared_pref_utill.dart' show prefGetInt;
import 'package:aerend_customer/screens/bergen/kit/css_decoration.dart';

// ── Sporing · the bottom panel and the Bestillingsdetaljer sheet ────────────
// Prototype L7098–7277 (panel) and L7007–7097 (sheet).

/// One order line for the Detaljer sheet.
class SpLinje {
  const SpLinje({required this.navn, required this.antall, required this.sum, this.valg = '', this.tillegg = ''});

  final String navn;
  final int antall;
  final double sum;
  final String valg;
  final String tillegg;
}

/// What the sheet prints about the order, from `ops.customer.orders` and
/// the store record.
class SpOrdre {
  const SpOrdre({
    this.linjer = const [],
    this.total = 0,
    this.adresse = '',
    this.bestilt,
    this.betalt = true,
    this.butikk = '',
    this.butikkAdresse = '',
    this.logo,
    this.ordreNr = '',
    this.kode = '',
    this.dorNotat = '',
    this.betaling = 0,
    this.levering = 0,
    this.tips = 0,
    this.avgift,
  });

  final List<SpLinje> linjer;
  final double total;
  final String adresse;
  final DateTime? bestilt;
  final bool betalt;
  final String butikk;
  final String butikkAdresse;
  final String? logo;
  final String ordreNr;
  final String kode;
  final String dorNotat;

  /// The API's `payment_type` the order was paid with: 1 kort, 2 Apple / Google Pay, 3 Vipps; 0 unknown.
  final int betaling;

  /// `delivery_cost` and `tip` of the order row (kr).
  final double levering;
  final double tips;

  /// `service_fee` («Avgifter» on the Kassen receipt) when the API sends it; null on older servers.
  final double? avgift;

  /// The lines' sum (kr).
  double get varesum => linjer.fold(0.0, (a, l) => a + l.sum);

  int get antall => linjer.fold(0, (a, l) => a + l.antall);

  /// `Pizza margherita · Pad thai`.
  String get vareLinje => linjer.map((l) => l.navn).join(' · ');

  /// `1× Classic` lines.
  List<String> get korteLinjer => linjer.map((l) => '${l.antall}× ${l.navn}').toList();

  static SpOrdre fraJson(Map<String, dynamic> j, {String? butikkAdresse, String? logo}) {
    final rows = j['items'];
    final linjer = <SpLinje>[];
    if (rows is List) {
      for (final r in rows) {
        if (r is! Map) continue;
        final navn = '${r['name'] ?? r['product_name'] ?? ''}';
        if (navn.isEmpty) continue;
        final antall = ((r['quantity'] ?? r['num_of_items'] ?? r['qty'] ?? 1) as num).toInt();
        final pris = ((r['unit_price'] ?? r['price'] ?? r['price_for_one'] ?? 0) as num).toDouble();
        linjer.add(SpLinje(navn: navn, antall: antall, sum: pris * antall, valg: '${r['options'] ?? r['valg'] ?? ''}'));
      }
    }
    return SpOrdre(
      linjer: linjer,
      total: ((j['total_pay'] ?? j['total'] ?? 0) as num).toDouble(),
      adresse: '${j['delivery_address'] ?? ''}',
      bestilt: DateTime.tryParse('${j['ordered_at'] ?? ''}')?.toLocal(),
      betalt: j['paid'] != false,
      butikk: '${j['store_name'] ?? j['store']?['name'] ?? ''}',
      butikkAdresse: butikkAdresse ?? '${j['store']?['address'] ?? ''}',
      logo: logo,
      ordreNr: '${j['order_no'] ?? j['order_id'] ?? ''}',
      kode: '${j['code'] ?? ''}',
      betaling: _betaling(j),
      levering: ((j['delivery_cost'] ?? 0) as num).toDouble(),
      tips: ((j['tip'] ?? 0) as num).toDouble(),
      avgift: (j['service_fee'] as num?)?.toDouble(),
    );
  }

  /// Card orders are stored with `payment_type 1`, `payment_provider 'other'` and a Stripe `pi_` intent, so
  /// the provider alone does not tell Vipps. Without payment fields on the row (today's `ops.customer.orders`
  /// has none) the type Kassen remembered when it placed the order on this device.
  static int _betaling(Map<String, dynamic> j) {
    // The server's own answer first (`card` / `vipps` / `cash`): on the order row type 2 is a Stripe card and
    // type 1 is card only with a Stripe intent (else the legacy cash), so the raw type alone misleads.
    switch ('${j['payment_method'] ?? ''}') {
      case 'card':
        return 1;
      case 'vipps':
        return 3;
      case 'cash':
        return 0;
    }
    final type = int.tryParse('${j['payment_type'] ?? ''}') ?? 0;
    final provider = '${j['payment_provider'] ?? ''}'.toLowerCase();
    final intent = '${j['payment_intent'] ?? ''}';
    if (provider == 'vipps' || type == 3) return 3;
    if (provider == 'stripe' || type == 2 || intent.startsWith('pi_')) return 1;
    final id = int.tryParse('${j['order_id'] ?? ''}') ?? 0;
    return id > 0 ? prefGetInt(OpsKasseApi.paymentTypeKey(id)) : 0;
  }

  /// «Vipps», «Kort», «Apple Pay» / «Google Pay»; «Betaling» when unknown.
  String get betalingNavn => switch (betaling) {
    3 => 'Vipps',
    2 => defaultTargetPlatform == TargetPlatform.iOS ? 'Apple Pay' : 'Google Pay',
    1 => languages.ops_kasse_kort,
    _ => SporingCopy.a1_sporing_betaling,
  };

  /// «Betalt med Vipps» / «Betalt med kort» / «Betalt».
  String get betaltMed => betaling == 0 ? SporingCopy.a1_sporing_betalt_ord : SporingCopy.a1_sporing_betalt_med(betalingNavn);
}

/// The dark bottom panel: the slot (vervebillett / Leveringskode /
/// Ægil-veileder), the four stages, Sammendrag · Detaljer, and «Avslutt
/// bestillingen» or the Fjordfiske · chat · ring row.
class SpPanel extends StatelessWidget {
  const SpPanel({
    super.key,
    required this.tracking,
    required this.linje,
    required this.offline,
    required this.slotKode,
    required this.slotVerv,
    required this.onSammendrag,
    required this.onDetaljer,
    required this.onAvslutt,
    required this.onFjordfiske,
    required this.onVisVeien,
    required this.onChat,
    required this.onRing,
    required this.onLukkVerv,
    required this.onDelBillett,
    required this.onKopierBillett,
    this.vervKode = '',
    this.vervGi = 200,
    this.vervFaa = 200,
    this.bunn = 0,
    this.poengNeste,
    this.takkNavn,
    this.takkSendt = false,
    this.onTakk,
    this.issue,
    this.onNoeGalt,
    this.noeGaltUnder,
    this.onIkkeLost,
    this.pilleOppe = false,
    this.maksHoyde,
    this.rull,
    this.onApne,
    this.stegNavn,
    this.kartUnder = false,
    this.budFase,
    this.onAvbrytBestilling,
  });

  /// Dispatch v1.1 (customer guide §5, [BudForKjokken]): the courier phase before «Bekreftet». Finding and the call-off
  /// reach no step and have no «Neste: …» (D10: the points rules give no points for «Bekreftet»).
  final BudFase? budFase;

  /// «Avbryt bestillingen» under the stepper while finding or holding (back to Kassen with the basket).
  final VoidCallback? onAvbrytBestilling;

  /// Heat review 2026-12-01 (fix D): the live map lies under the panel. Its backdrop blur is then switched off — a
  /// full-width Gaussian pass over a map texture that changes many times a second, behind a background that is
  /// already 92–96 % opaque. The filter stays in the tree (disabled), so nothing is re-parented when the map comes
  /// or goes.
  final bool kartUnder;

  /// Live Tracking Step 6 (v1.1 §4.5): the four step names when the snapshot says otherwise — the third reads «Ved
  /// døra» at the door. Null: [SporingCopy.stages].
  final List<String>? stegNavn;

  /// Bug-8b (TestFlight feedback 2026-11-14): how far the courier's pill (42 high) sits into the panel when it rides on
  /// its top edge at Levert — half of it.
  static const double pilleSete = 21;

  final OpsTracking tracking;
  final String linje;
  final bool offline;
  final bool slotKode, slotVerv;
  final String vervKode;
  final int vervGi;
  final int vervFaa;
  final VoidCallback onSammendrag, onDetaljer, onAvslutt, onFjordfiske, onVisVeien, onChat, onRing, onLukkVerv, onDelBillett, onKopierBillett;

  /// Extra padding under the panel (the safe area).
  final double bunn;

  /// Points per stage for «Neste: X · +N poeng»: the order's real total
  /// split over the stages (`splitPointsByStage`). Null: no numbers.
  final List<int>? poengNeste;

  /// «Takk til {navn}» over «Avslutt bestillingen» once a courier has
  /// delivered (Customer Step 2); null hides it.
  final String? takkNavn;
  final bool takkSendt;
  final VoidCallback? onTakk;

  /// Customer Step 10 (design C2.1): the case on the delivered order and the
  /// quiet «Noe galt med bestillingen?» row inside the issue window; null
  /// hides each.
  final CusIssue? issue;
  final VoidCallback? onNoeGalt;
  final String? noeGaltUnder;
  final VoidCallback? onIkkeLost;

  /// The courier's pill sits on the panel's top edge ([pilleSete]): the grab bar under it is left out (its space stays,
  /// so the pill clears the slot below).
  final bool pilleOppe;

  /// TestFlight 6 feedback (Levert «all blocked by the module»): the most the panel may take, safe area included,
  /// so the scene's key part stays in view on every screen. Past it the body scrolls under a fixed grab bar.
  /// Null: the panel takes its content's height.
  final double? maksHoyde;
  final ScrollController? rull;

  /// The grab bar dragged (true = up, open; false = down, back to the scene's line) or tapped (null: toggle).
  final ValueChanged<bool?>? onApne;

  /// The panel's own frame around the body: top padding, grab bar, its gap (12 + 5 + 12); 20 under it.
  static const double ramme = 29, rammeUnder = 20;

  static const Color _fyll1 = Color(0xFFE95C2C);
  static const Color _fyll2 = Color(0xFFF58A55);

  @override
  Widget build(BuildContext context) {
    final t = tracking;
    final s = t.stage.clamp(0, 3);
    final hent = t.isPickup;
    final navn = stegNavn ?? SporingCopy.stages(hent);
    final hentKlar = hent && s == 2;
    final kode = t.deliveryCode;
    // The screen's one blur layer: `backdrop-filter: blur(30px)` on the panel.
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        enabled: BergenPerf.blurOn(context) && !kartUnder,
        filter: BergenPerf.blur(context, 15, 15),
        child: CssBox(
          radius: const BorderRadius.vertical(top: Radius.circular(28)),
          padding: EdgeInsets.fromLTRB(16, 12, 16, 20 + bunn),
          border: Border(top: BorderSide(color: rgba(255, 255, 255, .22))),
          bg: [
            CssLinear(180, [rgba(42, 98, 114, .92), rgba(23, 62, 72, .96)]),
          ],
          shadows: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .28)), CssShadow(0, -20, 46, -20, rgba(4, 18, 26, .8))],
          child: _PanelKropp(
            maks: maksHoyde == null ? null : (maksHoyde! - ramme - rammeUnder - bunn).clamp(0.0, double.infinity),
            rull: rull,
            onApne: onApne,
            grep: pilleOppe
                ? const SizedBox(height: 5)
                : Center(
                    child: Container(
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(color: rgba(255, 255, 255, .3), borderRadius: BorderRadius.circular(3)),
                    ),
                  ),
            children: [
              if (slotVerv) ...[
                _Vervebillett(kode: vervKode, gi: vervGi, faa: vervFaa, onLukk: onLukkVerv, onDel: onDelBillett, onKopier: onKopierBillett),
                const SizedBox(height: 14),
              ] else if (slotKode && kode != null) ...[
                OnbMaal(id: 'leveringskode', radius: 22, child: LeveringskodeCard(code: kode, offline: offline, tracking: t)),
                const SizedBox(height: 14),
              ] else ...[
                _Veileder(
                  tracking: t,
                  linje: linje,
                  navn: navn,
                  poeng: poengNeste,
                  visHint: budFase != BudFase.finner && budFase != BudFase.ikke,
                ),
                const SizedBox(height: 14),
              ],
              // Cancelled (the API answers stage 0): no stage is under way. Dispatch v1.1: nor while a courier is found.
              _Stadier(
                key: const Key('a1_sporing_stepper'),
                steg: t.isCancelled || budFase == BudFase.finner || budFase == BudFase.ikke ? -1 : s,
                navn: navn,
                henting: hent,
              ),
              if (onAvbrytBestilling != null) ...[
                const SizedBox(height: 14),
                Center(child: SpAvbrytLenke(onTap: onAvbrytBestilling!)),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: _Nokkel(
                      key: const Key('a1_sporing_sammendrag'),
                      tile: kSpTileVarm,
                      ikon: kSpIkonPose,
                      ikonFarge: const Color(0xFF6E4212),
                      tekst: SporingCopy.a1_sporing_sammendrag,
                      onTap: onSammendrag,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: _Nokkel(
                      key: const Key('a1_sporing_detaljer'),
                      tile: kSpTileTeal,
                      ikon: kSpIkonKvittering,
                      ikonFarge: kSpPaperInk,
                      tekst: SporingCopy.a1_sporing_detaljer,
                      onTap: onDetaljer,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 11),
              if (s == 3) ...[
                // Design 21 Nov plan Step 5 (A4, game spec §8): the «Fjordløpet: du nådde Bøye 2 · +9 poeng» row under the
                // two keys — what the order's runs came to (the gold coin, the nearest goal and the week's place under
                // it), then «Avslutt bestillingen». Never opens the game.
                if (t.raw['game'] is Map && (t.raw['game'] as Map)['best_m'] != null) ...[
                  _LopetLevert(game: t.raw['game'] as Map),
                  const SizedBox(height: 10),
                ],
                if (issue case final i?) ...[IssueSakRad(issue: i, onIkkeLost: onIkkeLost), const SizedBox(height: 8)],
                // Bug-8b (TestFlight feedback 2026-11-14): the delivered panel grew past the design («Noe galt», «Takk»)
                // and covered the house. «Noe galt» is one line here (its sheet says the rest), and «Takk» shares the
                // row with «Avslutt bestillingen».
                // V1-SPO-15: the 2 Dec design ends the delivered panel in «Avslutt bestillingen» under the two keys; the
                // app's own «Noe galt» row stood between them and pushed it past the panel's line (scrolled out of
                // sight). «Noe galt» follows it now — under the fade, the grab bar or a scroll away.
                if (takkNavn case final n? when onTakk != null)
                  Row(
                    children: [
                      Expanded(flex: 5, child: _TakkPille(navn: n, sendt: takkSendt, onTap: onTakk!)),
                      const SizedBox(width: 10),
                      Expanded(flex: 7, child: _Avslutt(onTap: onAvslutt)),
                    ],
                  )
                else
                  _Avslutt(onTap: onAvslutt),
                if (onNoeGalt != null) ...[const SizedBox(height: 10), NoeGaltRad(onTap: onNoeGalt!, under: noeGaltUnder, kompakt: true)],
              ] else
                Builder(builder: (context) {
                  // The game tile is 70 high (design): the chat and call keys stretch with it, as the design's flex row does.
                  final g0 = t.raw['game'];
                  final double keyH = !hentKlar && g0 is Map && g0['open'] == true ? 70 : 54;
                  return Row(
                  children: [
                    Expanded(
                      child: hentKlar
                          ? _BredNokkel(
                              key: const Key('a1_sporing_vis_veien'),
                              ikon: spIkon(kSpIkonPin, size: 17, color: const Color(0xFF1B4A57), extra: kSpIkonPinExtra),
                              tittel: SporingCopy.a1_sporing_vis_veien_knapp,
                              under: (t.store?.address ?? '').split(',').first.trim(),
                              pil: true,
                              onTap: onVisVeien,
                            )
                          : (() {
                              // Points plan Step 7 (game spec §8): «Fjordløpet · mens du venter» with the runs left while
                              // the order's session is open (the order snapshot's `game`); Fjordfiske otherwise.
                              final g = t.raw['game'];
                              final lop = g is Map && g['open'] == true;
                              // Device report 2026-11-30: the design's «Fjordløpet · flis», not the plain key.
                              if (lop) {
                                return SpLopetFlis(key: const Key('a1_sporing_lopet'), runsLeft: (g['runs_left'] as num?)?.toInt() ?? 0, onTap: onFjordfiske);
                              }
                              return _BredNokkel(
                                key: const Key('a1_sporing_fjordfiske'),
                                ikon: bergenSvg('sveipstakk', width: 20, height: 18),
                                tittel: SporingCopy.a1_sporing_fjordfiske,
                                under: SporingCopy.a1_sporing_mens_du_venter_kort,
                                onTap: onFjordfiske,
                              );
                            })(),
                    ),
                    const SizedBox(width: 11),
                    if (!hent)
                      SpGlass(
                        key: const Key('a1_sporing_chat'),
                        width: 54,
                        height: keyH,
                        onTap: onChat,
                        semantics: SporingCopy.a1_sporing_chat_bud,
                        child: Center(child: spIkon(kSpIkonChat, size: 18, width: 2)),
                      )
                    else if (!hentKlar)
                      SpGlass(
                        key: const Key('a1_sporing_vis_veien'),
                        width: 54,
                        height: keyH,
                        onTap: onVisVeien,
                        semantics: SporingCopy.a1_sporing_vis_veien_knapp,
                        child: Center(child: spIkon(kSpIkonPin, size: 18, width: 2, extra: kSpIkonPinExtra)),
                      ),
                    if (!hent || !hentKlar) const SizedBox(width: 11),
                    Semantics(
                      button: true,
                      label: SporingCopy.a1_sporing_ring_butikken,
                      child: LfPress(
                        key: const Key('a1_sporing_ring'),
                        onTap: onRing,
                        dy: 2.5,
                        child: CssBox(
                          width: 54,
                          height: keyH,
                          radius: BorderRadius.circular(16),
                          bg: const [
                            CssLinear(180, [Color(0xFFF9A273), Color(0xFFF26D3D), Color(0xFFDD5A25)], [0, .56, 1]),
                          ],
                          shadows: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .4)), const CssShadow(0, 3, 0, 0, Color(0xFFC4491A)), CssShadow(0, 12, 18, -9, rgba(200, 70, 25, .9))],
                          child: Center(child: spIkon(kSpIkonTelefon, size: 17, width: 2)),
                        ),
                      ),
                    ),
                  ],
                );
                }),
            ],
          ),
        ),
      ),
    );
  }
}

/// The panel's grab bar over its body. With [maks] the body is a scroll view no taller than that (a fade at its foot
/// while more is below); the grab zone opens / closes the panel ([onApne]) by drag or tap.
class _PanelKropp extends StatefulWidget {
  const _PanelKropp({required this.grep, required this.children, this.maks, this.rull, this.onApne});

  final Widget grep;
  final List<Widget> children;
  final double? maks;
  final ScrollController? rull;
  final ValueChanged<bool?>? onApne;

  @override
  State<_PanelKropp> createState() => _PanelKroppState();
}

class _PanelKroppState extends State<_PanelKropp> {
  double _dy = 0;
  bool _mer = false;

  bool _sjekk(ScrollMetrics m) {
    final mer = m.extentAfter > .5;
    if (mer != _mer) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() => _mer = mer) : null);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final kropp = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children);
    final maks = widget.maks;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          key: const Key('a1_sporing_panel_grep'),
          behavior: HitTestBehavior.opaque,
          onTap: widget.onApne == null ? null : () => widget.onApne!(null),
          onVerticalDragStart: (_) => _dy = 0,
          onVerticalDragUpdate: (d) => _dy += d.delta.dy,
          onVerticalDragEnd: (d) {
            final v = d.primaryVelocity ?? 0;
            if (_dy < -10 || v < -250) widget.onApne?.call(true);
            if (_dy > 10 || v > 250) widget.onApne?.call(false);
          },
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [widget.grep, const SizedBox(height: 12)]),
        ),
        if (maks == null)
          kropp
        else
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maks),
            child: Stack(
              children: [
                NotificationListener<ScrollMetricsNotification>(
                  onNotification: (n) => _sjekk(n.metrics),
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (n) => _sjekk(n.metrics),
                    child: SingleChildScrollView(
                      key: const Key('a1_sporing_panel_rull'),
                      controller: widget.rull,
                      physics: const ClampingScrollPhysics(),
                      // Scroll perf (owner 2026-12-22): the content is one layer; a scroll frame moves it, nothing repaints.
                      child: RepaintBoundary(child: kropp),
                    ),
                  ),
                ),
                if (_mer)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 28,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [rgba(23, 62, 72, 0), rgba(23, 62, 72, .96)]),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// **Ægil-veileder**: the avatar with the gold ring glowing, «Ægil · følger
/// ærendet ditt», the line and the «Neste: …» chip.
class _Veileder extends StatelessWidget {
  const _Veileder({required this.tracking, required this.linje, required this.navn, required this.poeng, this.visHint = true});

  final OpsTracking tracking;
  final String linje;
  final List<String> navn;
  final List<int>? poeng;

  /// Dispatch v1.1: no «Neste: …» while a courier is found or after the call-off.
  final bool visHint;

  @override
  Widget build(BuildContext context) {
    final t = tracking;
    final s = t.stage.clamp(0, 3);
    final bilde = s == 3
        ? 'popup'
        : s == 2 && !t.isPickup && !t.isPartner
        ? ((t.courier?.onBike ?? true) ? 'bike' : 'van')
        : s == 0
        ? 'wait'
        : 'front';
    final hint = t.findingCourier
        ? SporingCopy.a1_sporing_finner_bud_hint
        : s == 3
        ? (poeng == null ? SporingCopy.a1_sporing_fullfort : SporingCopy.a1_sporing_fullfort_poeng(poeng!.fold(0, (a, b) => a + b)))
        : (poeng == null ? SporingCopy.a1_sporing_neste(navn[s + 1]) : SporingCopy.a1_sporing_neste_poeng(navn[s + 1], poeng![s + 1]));
    return CssBox(
      key: const Key('a1_sporing_veileder'),
      radius: BorderRadius.circular(18),
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
      border: Border.all(color: rgba(255, 255, 255, .18)),
      bg: [
        CssLinear(180, [rgba(255, 255, 255, .12), rgba(255, 255, 255, .05)]),
      ],
      shadows: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .25)), CssShadow(0, 10, 18, -12, rgba(4, 18, 26, .8))],
      child: Row(
        children: [
          SpLoop(
            builder: (context, t, child) {
              // guideGlod 2.6s
              final p = (t / 2600) % 1.0;
              final a = kf(p, const [0, .5, 1], const [.35, .7, .35], cssEaseInOut);
              final b = kf(p, const [0, .5, 1], const [.25, .55, .25], cssEaseInOut);
              final r = kf(p, const [0, .5, 1], const [12, 22, 12], cssEaseInOut);
              return DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: rgba(92, 224, 184, a), spreadRadius: 1),
                    BoxShadow(color: rgba(92, 224, 184, b), blurRadius: r),
                  ],
                ),
                child: child,
              );
            },
            child: Container(
              width: 48,
              height: 48,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(center: Alignment(0, -.4), colors: [Color(0xFF2A6272), Color(0xFF173E48)], stops: [0, .8]),
                boxShadow: [
                  BoxShadow(color: rgba(255, 255, 255, .3), offset: const Offset(0, 1.5), blurStyle: BlurStyle.inner),
                  const BoxShadow(color: Color(0xFFF2C14E), spreadRadius: 2),
                  BoxShadow(color: rgba(4, 18, 26, .8), offset: const Offset(0, 4), blurRadius: 8, spreadRadius: -3),
                ],
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 24 - (bilde == 'bike' || bilde == 'van' ? 26 : 25),
                    bottom: bilde == 'bike' || bilde == 'van' ? -2 : -3,
                    child: aegil(bilde, w: bilde == 'bike' || bilde == 'van' ? 52 : 50),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text(SporingCopy.a1_sporing_aegil, style: jakarta(11, em: -.01)),
                    const SizedBox(width: 6),
                    Text(
                      SporingCopy.a1_sporing_folger.toUpperCase(),
                      style: inter(9.5, weight: FontWeight.w800, em: .08, color: kSpMintLight),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                SpBobleInn(
                  key: ValueKey(linje),
                  child: Text(
                    linje,
                    key: const Key('a1_sporing_linje'),
                    style: inter(12, weight: FontWeight.w700, height: 1.35, color: kSpSub),
                  ),
                ),
                // Cancelled: no «Neste: …» — nothing comes next.
                if (!t.isCancelled && visHint) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.fromLTRB(6, 3, 9, 3),
                    decoration: BoxDecoration(
                      color: rgba(92, 224, 184, .14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: rgba(92, 224, 184, .4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const CssDecoration(
                            shape: BoxShape.circle,
                            color: kSpMint,
                            boxShadow: [BoxShadow(color: kSpMint, blurRadius: 6)],
                          ),
                        ),
                        const SizedBox(width: 5),
                        // «Jeg finner et bud til deg nå — …» is a sentence, not a step name: it wraps instead of
                        // overflowing the pill (seen when a ready order has no courier yet).
                        Flexible(
                          child: Text(
                            hint,
                            key: const Key('a1_sporing_neste_hint'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: inter(10, weight: FontWeight.w800, color: kSpMintLight),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// **Sporing · stadier**: the bar, the fill and four nodes with labels.
class _Stadier extends StatelessWidget {
  const _Stadier({super.key, required this.steg, required this.navn, required this.henting});

  final int steg;
  final List<String> navn;
  final bool henting;

  @override
  Widget build(BuildContext context) {
    final s = steg;
    final labels = [navn[0], navn[1], henting ? SporingCopy.a1_sporing_klar_knapp : navn[2], navn[3]];
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final fyll =
            (w * .75) *
            (s <= 0
                ? 0
                : s >= 3
                ? 1
                : s / 3);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: w * .125,
              right: w * .125,
              top: 9,
              height: 6,
              child: CssBox(
                radius: BorderRadius.circular(99),
                bg: [CssSolid(rgba(0, 0, 0, .3))],
                shadows: [CssShadow.inset(0, 1.5, 3, 0, rgba(0, 0, 0, .5)), CssShadow.inset(0, -1, 0, 0, rgba(255, 255, 255, .14))],
              ),
            ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 700),
              curve: const Cubic(.3, .9, .3, 1),
              left: w * .125,
              top: 9,
              height: 6,
              width: fyll,
              child: CssBox(
                radius: BorderRadius.circular(99),
                bg: const [
                  CssLinear(90, [SpPanel._fyll1, SpPanel._fyll2, kSpMint], [0, .4, 1]),
                ],
                shadows: [CssShadow.inset(0, 1, 0, 0, rgba(255, 255, 255, .45)), CssShadow(0, 0, 10, 0, rgba(92, 224, 184, .35))],
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < 4; i++)
                  Expanded(
                    child: Column(
                      children: [
                        _Node(ferdig: s > i, naa: s == i),
                        const SizedBox(height: 9),
                        Text(
                          labels[i],
                          key: Key('a1_sporing_stadie_$i'),
                          maxLines: 1,
                          overflow: TextOverflow.visible,
                          softWrap: false,
                          textAlign: TextAlign.center,
                          style: inter(
                            10.5,
                            weight: FontWeight.w800,
                            color: s == i
                                ? const Color(0xFFFFB27A)
                                : s > i
                                ? kSpMintLight
                                : rgba(255, 255, 255, .55),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _Node extends StatelessWidget {
  const _Node({required this.ferdig, required this.naa});

  final bool ferdig, naa;

  @override
  Widget build(BuildContext context) {
    final bg = ferdig
        ? const CssLinear(180, [Color(0xFF5CE0B8), Color(0xFF2FB893)])
        : naa
        ? const CssLinear(180, [Color(0xFFF58A55), Color(0xFFE95C2C)])
        : const CssLinear(180, [Color(0xFF2A6272), Color(0xFF173E48)]);
    final sh = ferdig
        ? [
            CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .6)),
            CssShadow(0, 0, 0, 3.5, rgba(15, 45, 55, .7)),
            CssShadow(0, 2, 0, 0, rgba(20, 90, 70, .8)),
            CssShadow(0, 6, 9, -5, rgba(6, 40, 30, .8)),
          ]
        : naa
        ? [
            CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .5)),
            CssShadow(0, 0, 0, 4, rgba(15, 45, 55, .75)),
            CssShadow(0, 2, 0, 0, rgba(150, 55, 20, .9)),
            CssShadow(0, 8, 12, -5, rgba(200, 80, 35, .85)),
            CssShadow(0, 0, 0, 8, rgba(242, 109, 61, .24)),
          ]
        : [
            CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .22)),
            CssShadow(0, 0, 0, 2, rgba(255, 255, 255, .28)),
            CssShadow(0, 0, 0, 4, rgba(15, 45, 55, .7)),
            CssShadow(0, 1.5, 0, 0, rgba(0, 0, 0, .3)),
          ];
    return CssBox(
      width: 24,
      height: 24,
      radius: BorderRadius.circular(99),
      bg: [bg],
      shadows: sh,
      child: ferdig ? Center(child: spIkon(kSpIkonHake, size: 12, color: const Color(0xFF0F3A32), width: 3.2)) : null,
    );
  }
}

/// Dispatch v1.1 (customer guide §5, the prototype's `spAvbrytVis`): «Avbryt bestillingen» — the 44-tall glass pill
/// under the stepper (`0 22px`, white 14/800 on `180deg white .2 → .07`, a .26 white rim).
class SpAvbrytLenke extends StatelessWidget {
  const SpAvbrytLenke({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: LfPress(
      key: const Key('dsp_sporing_avbryt'),
      onTap: onTap,
      dy: 2,
      child: CssBox(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        radius: BorderRadius.circular(999),
        border: Border.all(color: rgba(255, 255, 255, .26)),
        bg: [
          CssLinear(180, [rgba(255, 255, 255, .2), rgba(255, 255, 255, .07)]),
        ],
        shadows: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .28)), CssShadow(0, 12, 18, -12, rgba(4, 18, 26, .8))],
        child: Center(
          widthFactor: 1,
          child: Text(KasseCopy.dsp_avbryt_bestillingen, style: inter(14, weight: FontWeight.w800)),
        ),
      ),
    ),
  );
}

/// A Sammendrag / Detaljer key (46 tall, radius 16).
class _Nokkel extends StatelessWidget {
  const _Nokkel({super.key, required this.tile, required this.ikon, required this.ikonFarge, required this.tekst, required this.onTap});

  final List<Color> tile;
  final String ikon;
  final Color ikonFarge;
  final String tekst;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SpGlass(
    height: 46,
    onTap: onTap,
    semantics: tekst,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SpTile(
          size: 28,
          radius: 9,
          colors: tile,
          inner: tile == kSpTileTeal ? rgba(20, 60, 72, .3) : rgba(90, 60, 20, .3),
          child: spIkon(ikon, size: 14, color: ikonFarge, width: 2.4),
        ),
        const SizedBox(width: 9),
        Flexible(
          child: Text(
            tekst,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: inter(12.5, weight: FontWeight.w800),
          ),
        ),
      ],
    ),
  );
}

/// The Fjordfiske / Vis veien key with its tile and two lines.
class _BredNokkel extends StatelessWidget {
  const _BredNokkel({super.key, required this.ikon, required this.tittel, required this.under, required this.onTap, this.pil = false});

  final Widget ikon;
  final String tittel, under;
  final VoidCallback onTap;
  final bool pil;

  @override
  Widget build(BuildContext context) => SpGlass(
    onTap: onTap,
    semantics: tittel,
    padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
    child: Row(
      children: [
        CssBox(
          width: 34,
          height: 34,
          radius: BorderRadius.circular(12),
          bg: const [
            CssLinear(180, [Color(0xFFEAF2F4), Color(0xFFD2E1E5)]),
          ],
          shadows: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .95)), CssShadow.inset(0, -2, 4, 0, rgba(30, 79, 92, .18))],
          child: Center(child: ikon),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tittel, maxLines: 1, softWrap: false, style: inter(11.5, weight: FontWeight.w800, em: -.01)),
              Text(
                under,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: inter(9.5, weight: FontWeight.w700, color: rgba(255, 255, 255, .62)),
              ),
            ],
          ),
        ),
        if (pil) spIkon(kSpIkonPil, size: 14, color: kSpMintLight, width: 2.8),
      ],
    ),
  );
}

/// «Takk til {navn}»: the old Levert screen's glass pill (L7432, 44 high,
/// `rgba(245,243,239,.16)`); after sending it reads «Takk sendt til {navn}».
class _TakkPille extends StatelessWidget {
  const _TakkPille({required this.navn, required this.sendt, required this.onTap});

  final String navn;
  final bool sendt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pille = Container(
      key: const Key('cus-sporing-takk'),
      // Bug-8b: beside «Avslutt bestillingen» now — its height and pill shape.
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: rgba(245, 243, 239, .16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: rgba(245, 243, 239, .3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (sendt) ...[spIkon(kSpIkonHake, size: 14, color: const Color(0xFF7FF0CB), width: 2.8), const SizedBox(width: 7)],
          Flexible(
            child: Text(
              sendt ? CusTakkCopy.cus_takk_sendt_kort(navn) : CusTakkCopy.cus_takk_til(navn),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: inter(12.5, weight: FontWeight.w800, color: const Color(0xFFF5F3EF)),
            ),
          ),
        ],
      ),
    );
    if (sendt) return Opacity(opacity: .75, child: pille);
    return LfPress(onTap: onTap, dy: 0, scale: .985, child: pille);
  }
}

/// «Avslutt bestillingen» — the floating orange pill (`stigOpp` in,
/// `aeKnSvev` forever).
class _Avslutt extends StatelessWidget {
  const _Avslutt({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LfOnce(
    ms: 700,
    builder: (context, t, child) {
      final p = cssKlistre.transform(kfP(t, 200, 500));
      return Opacity(
        opacity: p.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, 26 * (1 - p)), child: child),
      );
    },
    child: SpSvev(
      phase: 1600,
      child: Semantics(
        button: true,
        label: SporingCopy.a1_sporing_avslutt_bestillingen,
        child: LfPress(
          key: const Key('a1_sporing_avslutt'),
          onTap: onTap,
          dy: 2,
          child: CssBox(
            height: 54,
            radius: BorderRadius.circular(999),
            bg: const [
              CssLinear(180, [Color(0xFFF68450), Color(0xFFE65A28)]),
            ],
            shadows: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .4)), CssShadow.inset(0, -3, 6, 0, rgba(150, 40, 10, .3))],
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                spIkon(kSpIkonHake, size: 18, width: 2.6),
                const SizedBox(width: 10),
                // Beside «Takk» it has ~200 px: the label shrinks a little rather than break (Bug-8b).
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(SporingCopy.a1_sporing_avslutt_bestillingen, maxLines: 1, style: jakarta(15, em: -.01)),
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

/// **Levert · vervebillett** (L7100): the ticket, «VERV EN VENN», Del /
/// Kopier — shown in the slot right after a purchase.
class _Vervebillett extends StatelessWidget {
  const _Vervebillett({required this.kode, this.gi = 200, this.faa = 200, required this.onLukk, required this.onDel, required this.onKopier});

  final String kode;
  final int gi, faa;
  final VoidCallback onLukk, onDel, onKopier;

  @override
  Widget build(BuildContext context) => SpBobleInn(
    dur: 450,
    child: CssBox(
      key: const Key('a1_sporing_verv'),
      radius: BorderRadius.circular(20),
      // Bug-8a (TestFlight feedback 2026-11-14, «the module goes too high»): 8 px slimmer than the first cut (padding
      // 10, gap 10, keys 40) — at Bekreftet it stands where the design's Ægil card does, ~50 px taller.
      padding: const EdgeInsets.all(10),
      border: Border.all(color: rgba(255, 255, 255, .2)),
      bg: [
        CssLinear(180, [rgba(255, 255, 255, .14), rgba(255, 255, 255, .06)]),
      ],
      shadows: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .25)), CssShadow(0, 10, 18, -12, rgba(4, 18, 26, .8))],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 2),
                child: Transform.rotate(
                  angle: rad(-4),
                  child: SizedBox(
                    width: 108,
                    height: 50,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: CssBox(
                            radius: BorderRadius.circular(9),
                            bg: const [CssSolid(Color(0xFFFBF7EE))],
                            shadows: [const CssShadow(0, 0, 0, 2, Color(0xFFFFFFFF)), CssShadow(0, 3, 0, 0, rgba(180, 170, 150, .9)), CssShadow(0, 8, 14, -8, rgba(0, 8, 12, .7))],
                          ),
                        ),
                        Positioned(
                          left: 0,
                          top: 0,
                          bottom: 0,
                          width: 24,
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border(right: BorderSide(color: rgba(35, 32, 29, .3), width: 1.5)),
                            ),
                            child: Center(child: spMerkeFlat(w: 14, h: 12)),
                          ),
                        ),
                        Positioned(
                          left: 30,
                          right: 5,
                          top: 9,
                          child: Text(
                            'ÆREND-BILLETT',
                            maxLines: 1,
                            style: inter(7, weight: FontWeight.w800, em: .06, color: const Color(0xFF8C847C)),
                          ),
                        ),
                        Positioned(
                          left: 30,
                          right: 5,
                          top: 21,
                          child: Text(kode, maxLines: 1, style: jakarta(12.5, em: -.01, height: 1.2, color: kSpInk)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'VERV EN VENN',
                      style: inter(10, weight: FontWeight.w800, em: .08, color: kSpMintLight),
                    ),
                    const SizedBox(height: 2),
                    Text('Gi $gi · få $faa poeng', style: jakarta(15, em: -.015, height: 1.15)),
                    const SizedBox(height: 3),
                    Text(
                      'Dere får poengene når vennens første ordre er levert.',
                      style: inter(11, weight: FontWeight.w600, height: 1.35, color: kSpSub),
                    ),
                  ],
                ),
              ),
              Align(
                alignment: Alignment.topCenter,
                child: LfPress(
                  onTap: onLukk,
                  scale: .9,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: rgba(255, 255, 255, .14),
                      border: Border.all(color: rgba(255, 255, 255, .22)),
                    ),
                    child: Center(child: spIkon(kSpIkonKryss, size: 10, width: 3)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: LfPress(
                  onTap: onDel,
                  dy: 2,
                  child: CssBox(
                    height: 40,
                    radius: BorderRadius.circular(999),
                    bg: const [
                      CssLinear(180, [Color(0xFFF58A55), Color(0xFFE95C2C)]),
                    ],
                    shadows: [CssShadow.inset(0, 1, 0, 0, rgba(255, 255, 255, .35)), CssShadow(0, 3, 0, 0, rgba(150, 60, 15, .85)), CssShadow(0, 10, 16, -6, rgba(120, 50, 10, .75))],
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        spIkon(kSpIkonDel, size: 15, width: 2.4),
                        const SizedBox(width: 8),
                        Text('Del billetten', style: inter(13, weight: FontWeight.w800)),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              LfPress(
                onTap: onKopier,
                scale: .95,
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: rgba(255, 255, 255, .12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: rgba(255, 255, 255, .25)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      spIkon(kSpIkonKopier, size: 14, width: 2.2, extra: kSpIkonKopierExtra),
                      const SizedBox(width: 6),
                      Text('Kopier', style: inter(12.5, weight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

// ── Bestillingsdetaljer ─────────────────────────────────────────────────────

/// Which sheet: the short summary or the full details.
enum SpArk { sammendrag, detaljer }

// The 21 Oct sheet's icons (L7116–7170).
const String _kIkonKlokke = 'M4 15h16M5.5 15a6.5 6.5 0 0 1 13 0M12 6.5V8.5M3 18h18';
const String _kIkonKvittering = 'M6 3h12v18l-3-2-3 2-3-2-3 2zM9 8h6M9 12h6M9 16h3';
const String _kIkonKvitteringKort = 'M6 3h12v18l-3-2-3 2-3-2-3 2zM9 8h6M9 12h6';
const String _kIkonPin = 'M12 21s-6.5-6-6.5-11a6.5 6.5 0 0 1 13 0c0 5-6.5 11-6.5 11zM12 12.5a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5z';
const String _kIkonPose = 'M6 8h12l-1.2 12H7.2zM9 8V6.5a3 3 0 0 1 6 0V8';
const String _kIkonHus = 'M4 11l8-7 8 7M6 9.5V20h12V9.5';
const String _kIkonPil = 'M9 6l6 6-6 6';
const String _kIkonHake = 'M5 12l5 5L20 7';
const Color _kMint = Color(0xFF7FF0CB);
const Color _kMintDyp = Color(0xFF5CE0B8);
const List<FontFeature> _kTab = [FontFeature.tabularFigures()];

/// Chrome's `line-height: normal` box for the design's fonts (ascent and
/// descent rounded apart, as Blink does): Inter 0.96875 / 0.2412, Plus
/// Jakarta Sans 1.02 / 0.27. Flutter's own metrics run ~2 px taller per
/// line, which stacks up in the sheet's cards.
double spLinje(double size, {bool jakarta = false}) =>
    ((size * (jakarta ? 1.02 : .96875)).roundToDouble() + (size * (jakarta ? .27 : .2412)).roundToDouble()) / size;

/// **Bestillingsdetaljer** (21 Oct L7116–7170, `spArk`): the dark teal glass
/// sheet over the screen — Ordresammendrag (58 %: Leveres til / Bestilling /
/// Betalt med Vipps, Klar) or Bestillingsdetaljer (80 %: Ordrestatus, Din
/// bestilling, Betaling, Butikken with «Ring butikken», the info grid,
/// Kontakt kundeservice). The sheet comes up with `arkOpp` (.42 s), its
/// height eases between the two (.45 s), the cards come in with `kortStag`.
/// Lives inside the screen's Stack so everything stays in design px.
class SpDetaljerArk extends StatelessWidget {
  const SpDetaljerArk({
    super.key,
    required this.ark,
    required this.tracking,
    required this.ordre,
    required this.height,
    required this.onLukk,
    required this.onDetaljer,
    required this.onKvittering,
    required this.onKundeservice,
    required this.onRingButikk,
    this.onSporAegil,
    this.statusNavn,
    this.betalingMerke = BetalingMerke.ingen,
  });

  /// Dispatch v1.1 (guide §6): the server's payment badge — «Reservert» / «Betalt» / «Ikke belastet»
  /// ([SporingCopy.betaling]).
  final BetalingMerke betalingMerke;

  /// Dispatch v1.1 (customer guide §6): «Ordrestatus» always reads the Tracking pill («Finner bud», «Avlyst», else the
  /// step's name). Null: the step's name, as before.
  final String? statusNavn;

  final SpArk ark;
  final OpsTracking tracking;
  final SpOrdre? ordre;

  /// The screen height in design px.
  final double height;
  final VoidCallback onLukk, onDetaljer, onKvittering, onKundeservice, onRingButikk;

  /// Customer Step 5: «Spør Ægil» about this order (not in the design).
  final VoidCallback? onSporAegil;

  /// Debug: `sporingRull` scrolls the sheet once its cards have landed (they
  /// stagger in, so an initial offset would stop short).
  static ScrollController? _harnessRull() {
    final y = kDebugMode ? HjemHarness.sporingRull : null;
    if (y == null) return null;
    final c = ScrollController();
    Future<void>.delayed(const Duration(milliseconds: 1500), () {
      if (c.hasClients) c.jumpTo(y.clamp(0, c.position.maxScrollExtent).toDouble());
    });
    return c;
  }

  @override
  Widget build(BuildContext context) {
    final detaljer = ark == SpArk.detaljer;
    final t = tracking;
    final o = ordre ?? const SpOrdre();
    final hent = t.isPickup;
    final navn = SporingCopy.stages(hent);
    final kode = t.code ?? o.kode;
    final butikk = t.store?.name ?? o.butikk;
    final bestilt = o.bestilt;
    final dato = bestilt == null ? '' : '${bestilt.day.toString().padLeft(2, '0')}.${bestilt.month.toString().padLeft(2, '0')}.${bestilt.year}';
    final klokke = bestilt == null ? '' : spKlokke(bestilt);
    final adr = hent ? '$butikk · ${t.store?.address ?? o.butikkAdresse}' : (o.adresse.isEmpty ? '' : '${o.adresse.split(',').first.trim()} · ${SporingCopy.a1_sporing_hjem_etikett}');
    final adrSub = hent ? SporingCopy.a1_sporing_du_henter(butikk) : (o.dorNotat.isEmpty ? SporingCopy.a1_sporing_ring_paa : o.dorNotat);
    final total = spKr(o.total);
    const mnd = ['jan', 'feb', 'mar', 'apr', 'mai', 'jun', 'jul', 'aug', 'sep', 'okt', 'nov', 'des'];
    final over = detaljer
        ? [butikk, if (bestilt != null) '${bestilt.day}. ${mnd[bestilt.month - 1]} kl. $klokke'].join(' · ')
        : SporingCopy.a1_sporing_ordre_over(kode, hent ? SporingCopy.a1_sporing_henting_ord : SporingCopy.a1_sporing_levering_ord);
    // 58 % / 80 % of the frame the sheet sits in (design px), not the device.
    return LayoutBuilder(
      builder: (context, c) {
        final hoyde = c.maxHeight.isFinite ? c.maxHeight : height;
        return Stack(
      key: const Key('a1_sporing_ark'),
      children: [
        Positioned.fill(
          child: LfOnce(
            ms: 240,
            builder: (context, t, child) => Opacity(opacity: kfP(t, 0, 240), child: child),
            child: GestureDetector(
              key: const Key('a1_sporing_ark_lukk'),
              behavior: HitTestBehavior.opaque,
              onTap: onLukk,
              child: ClipRect(
                child: BackdropFilter(
                  enabled: BergenPerf.blurOn(context),
                  filter: BergenPerf.blur(context, 1.5, 1.5),
                  child: ColoredBox(color: rgba(6, 20, 28, .5)),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: LfOnce(
            ms: 420,
            builder: (context, t, child) {
              final p = const Cubic(.2, .9, .3, 1).transform(kfP(t, 0, 420));
              return Opacity(
                opacity: .6 + .4 * p,
                child: Transform.translate(offset: Offset(0, 26 * (1 - p)), child: child),
              );
            },
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: hoyde * (detaljer ? .8 : .58)),
              duration: BergenPerf.oneShot(context, 450),
              curve: const Cubic(.22, 1, .36, 1),
              builder: (context, maks, child) => ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maks),
                child: child,
              ),
              child: CssBox(
                key: const Key('cus-sporing-ark-mork'),
                radius: const BorderRadius.vertical(top: Radius.circular(28)),
                clip: true,
                bg: [
                  CssRadial([rgba(127, 240, 203, .12), rgba(127, 240, 203, 0)], stops: const [0, .6], rx: .9, ry: .4, cx: .2, cy: 0),
                  const CssLinear(180, [Color(0xFF22596A), Color(0xFF1A4652), Color(0xFF122F3A)], [0, .45, 1]),
                ],
                shadows: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .3)), CssShadow.inset(0, 0, 0, 1, rgba(255, 255, 255, .08)), CssShadow(0, -30, 60, -20, rgba(8, 24, 32, .6))],
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
                      child: Column(
                        children: [
                          Container(
                            width: 40,
                            height: 5,
                            decoration: BoxDecoration(color: rgba(255, 255, 255, .28), borderRadius: BorderRadius.circular(999)),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              _Flis(
                                mint: true,
                                child: spIkon(detaljer ? _kIkonKvittering : _kIkonKlokke, size: detaljer ? 19 : 20, color: _kMint),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(children: [
                                      Flexible(child: Text(
                                        over.toUpperCase(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: inter(10, weight: FontWeight.w800, em: .1, color: _kMint, height: spLinje(10)),
                                      )),
                                      // Customer Step 14: «Via {AI}» (design `aiKilde`, 6544).
                                      if (t.via != null) ...[const SizedBox(width: 6), AiViaChip(t.via!.name)],
                                    ]),
                                    const SizedBox(height: 3),
                                    Text(detaljer ? SporingCopy.a1_sporing_bestillingsdetaljer : SporingCopy.a1_sporing_ordresammendrag, style: jakarta(21, em: -.03, height: 1.1)),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              _GlassRund(key: const Key('a1_sporing_ark_x'), onTap: onLukk, child: spIkon(kSpIkonKryss, size: 14, width: 2.8)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        controller: _harnessRull(),
                        padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
                        // Scroll perf (owner 2026-12-22): the content is one layer; a scroll frame moves it, nothing repaints.
                        child: RepaintBoundary(child: detaljer ? _detaljer(t, o, navn, kode, butikk, adr, dato, klokke, total) : _sammendrag(t, o, adr, adrSub, klokke, total)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
      },
    );
  }

  Widget _sammendrag(OpsTracking t, SpOrdre o, String adr, String adrSub, String klokke, String total) => Column(
    key: const Key('cus-sporing-sammendrag'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      _Stag(
        delay: 50,
        child: _Kort(
          tile: _Flis(child: spIkon(_kIkonPin, size: 19)),
          eyebrow: t.isPickup ? SporingCopy.a1_sporing_hentes_hos_stor : SporingCopy.a1_sporing_leveres_til,
          tittel: adr,
          under: adrSub,
        ),
      ),
      const SizedBox(height: 9),
      _Stag(
        delay: 100,
        child: _Kort(
          key: const Key('cus-sporing-ark-bestilling'),
          onTap: onDetaljer,
          tile: _Flis(child: spIkon(_kIkonPose, size: 19)),
          eyebrow: SporingCopy.a1_sporing_bestilling_stor,
          tittel: o.vareLinje,
          under: '${SporingCopy.a1_sporing_varer(o.antall)} · $total',
          hale: _Chip(tekst: SporingCopy.a1_sporing_se_alt, pil: true),
        ),
      ),
      const SizedBox(height: 9),
      _Stag(
        delay: 150,
        child: _Kort(
          tile: _betalingTile(o.betaling),
          // Dispatch v1.1 (guide §6): the heading and the badge follow the one payment rule.
          eyebrow: SporingCopy.betaling(betalingMerke, navn: o.betaling == 0 ? null : o.betalingNavn, klokke: klokke).overskrift,
          tittel: total,
          underWidget: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: _BetaltPille(SporingCopy.betaling(betalingMerke, navn: o.betaling == 0 ? null : o.betalingNavn, klokke: klokke).sammendrag, key: const Key('dsp_sporing_betalt_sammendrag')),
          ),
          hale: _Chip(key: const Key('a1_sporing_ark_kvittering'), tekst: SporingCopy.a1_sporing_kvittering, ikon: _kIkonKvitteringKort, onTap: onKvittering),
        ),
      ),
      const SizedBox(height: 15),
      _Stag(
        delay: 220,
        child: LfPress(
          key: const Key('a1_sporing_ark_klar'),
          onTap: onLukk,
          dy: 3,
          child: CssBox(
            height: 52,
            radius: BorderRadius.circular(999),
            bg: const [
              CssLinear(180, [Color(0xFFF9A273), Color(0xFFF26D3D), Color(0xFFDD5A25)], [0, .56, 1]),
            ],
            shadows: [
              CssShadow(0, 0, 0, 1, rgba(255, 255, 255, .45)),
              CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .4)),
              const CssShadow(0, 3, 0, 0, Color(0xFFC4491A)),
              CssShadow(0, 5, 0, 0, rgba(120, 45, 15, .22)),
              CssShadow(0, 14, 18, -10, rgba(200, 70, 25, .8)),
            ],
            child: Center(child: Text(SporingCopy.a1_sporing_klar_knapp, style: jakarta(15, height: spLinje(15, jakarta: true)))),
          ),
        ),
      ),
    ],
  );

  Widget _detaljer(OpsTracking t, SpOrdre o, List<String> navn, String kode, String butikk, String adr, String dato, String klokke, String total) {
    final s = t.stage.clamp(0, 3);
    final ordreNr = kode.isNotEmpty ? kode : o.ordreNr;
    final modus = t.isPickup ? SporingCopy.a1_sporing_henting_ord : SporingCopy.a1_sporing_levering_ord;
    return Column(
      key: const Key('cus-sporing-detaljer'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Customer Step 10: «Utført av Ærend AI» — what an agent did on this order (contract §5, Agents Step 8).
        if (t.effects.isNotEmpty) ...[
          _Stag(delay: 20, child: _Effekter(effekter: t.effects)),
          const SizedBox(height: 10),
        ],
        // Ordrestatus
        _Stag(
          delay: 40,
          child: _Glass(
            radius: 22,
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  right: -54,
                  top: -63,
                  width: 170,
                  height: 150,
                  child: IgnorePointer(
                    child: CssBox(
                      bg: [
                        CssRadial.closestSide([rgba(92, 224, 184, .26), rgba(92, 224, 184, 0)]),
                      ],
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _Eyebrow(SporingCopy.a1_sporing_ordrestatus),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  const _PulsPrikk(),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(statusNavn ?? (t.isCancelled ? SporingCopy.a1_sporing_avbestilt : navn[s]), key: const Key('dsp_sporing_ordrestatus'), maxLines: 1, overflow: TextOverflow.ellipsis, style: jakarta(17, em: -.02, height: spLinje(17, jakarta: true))),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          height: 26,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: rgba(6, 22, 30, .35),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: rgba(255, 255, 255, .14)),
                          ),
                          child: Text(
                            ordreNr,
                            style: inter(11, weight: FontWeight.w800, height: spLinje(11)).copyWith(fontFeatures: _kTab),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: SizedBox(
                        height: 8,
                        child: Stack(
                          children: [
                            Positioned.fill(child: ColoredBox(color: rgba(255, 255, 255, .1))),
                            Positioned.fill(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: FractionallySizedBox(
                                  widthFactor:
                                      (.75 *
                                              (s <= 0
                                                  ? 0
                                                  : s >= 3
                                                  ? 1
                                                  : s / 3))
                                          .clamp(0.001, 1.0),
                                  heightFactor: 1,
                                  child: DecoratedBox(
                                    decoration: CssDecoration(
                                      borderRadius: BorderRadius.circular(999),
                                      gradient: const LinearGradient(colors: [_kMint, _kMintDyp]),
                                      boxShadow: [BoxShadow(color: rgba(92, 224, 184, .6), blurRadius: 10)],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 11),
                    Row(
                      children: [
                        spIkon(_kIkonHus, size: 14, color: _kMint),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${modus[0].toUpperCase()}${modus.substring(1)} · $adr',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: inter(12, weight: FontWeight.w700, color: const Color(0xFFDCE9EC), height: spLinje(12)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        // Din bestilling
        _Stag(
          delay: 100,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Seksjon(SporingCopy.a1_sporing_din_bestilling, hoyre: SporingCopy.a1_sporing_varer(o.antall)),
              const SizedBox(height: 9),
              _Glass(
                radius: 22,
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
                child: Column(
                  children: [
                    for (final l in o.linjer)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          border: Border(bottom: BorderSide(color: rgba(255, 255, 255, .1))),
                        ),
                        child: Row(
                          children: [
                            Container(
                              constraints: const BoxConstraints(minWidth: 32),
                              height: 28,
                              padding: const EdgeInsets.symmetric(horizontal: 7),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: rgba(92, 224, 184, .16),
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(color: rgba(92, 224, 184, .4)),
                              ),
                              child: Text(
                                '${l.antall}×',
                                style: inter(12, weight: FontWeight.w800, color: _kMint, height: spLinje(12)).copyWith(fontFeatures: _kTab),
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l.navn,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: inter(13.5, weight: FontWeight.w800, height: spLinje(13.5)),
                                  ),
                                  if (l.valg.isNotEmpty) ...[
                                    const SizedBox(height: 1),
                                    Text(
                                      l.valg,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: inter(11.5, weight: FontWeight.w600, color: rgba(255, 255, 255, .62), height: spLinje(11.5)),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  spKr(l.sum),
                                  style: inter(13.5, weight: FontWeight.w800, height: spLinje(13.5)).copyWith(fontFeatures: _kTab),
                                ),
                                if (l.tillegg.isNotEmpty)
                                  Text(
                                    l.tillegg,
                                    style: inter(11, weight: FontWeight.w600, color: rgba(255, 255, 255, .5), height: spLinje(11)).copyWith(fontFeatures: _kTab),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    // Customer v2 Step 1: «Levering ›» — the fee the order was charged, in the engine's lines
                    // (`fee_breakdown`; absent when the engine was off), the same sheet as Kassen. NEW UI.
                    if (FeeQuoteView.fromBreakdown(t.raw['fee_breakdown']) case final fb?)
                      Builder(builder: (context) => GestureDetector(
                        key: const Key('a1_sporing_levering'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => visLeveringsprisArk(context, fb, selfDeliveryStore: t.egenButikk),
                        child: Padding(
                          padding: const EdgeInsets.only(top: 9),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(languages.fee_breakdown_row, style: inter(13.5, weight: FontWeight.w800, height: spLinje(13.5))),
                                    if (fb.flex)
                                      Text(languages.flex_window_title, style: inter(11, weight: FontWeight.w600, color: rgba(255, 255, 255, .5), height: spLinje(11))),
                                  ],
                                ),
                              ),
                              Text(
                                KasseCopy.kr(fb.totalKr),
                                style: inter(13.5, weight: FontWeight.w800, height: spLinje(13.5)).copyWith(fontFeatures: _kTab),
                              ),
                            ],
                          ),
                        ),
                      )),
                    // The rest of the total (Kassen's receipt): delivery without the engine's lines, the service
                    // fees («Avgifter» — the order row has no field of their own, so what the total has beyond
                    // lines, delivery and tip) and the tip.
                    ...() {
                      final levering = FeeQuoteView.fromBreakdown(t.raw['fee_breakdown'])?.totalKr ?? o.levering;
                      final avgifter = o.avgift ?? (o.total - o.varesum - levering - o.tips);
                      return [
                        if (t.raw['fee_breakdown'] == null && o.levering > 0) _SumRad(KasseCopy.a1_kasse_frakt, o.levering),
                        if (o.linjer.isNotEmpty && avgifter >= 0.5) _SumRad(KasseCopy.a1_kasse_avgifter, avgifter),
                        if (o.tips > 0) _SumRad(KasseCopy.tips_rad(t.egenButikk), o.tips),
                      ];
                    }(),
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 10),
                      // `inset 0 0 0 1px`: the ring sits inside the 10 / 12 padding.
                      padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
                      decoration: BoxDecoration(
                        color: rgba(6, 22, 30, .3),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: rgba(255, 255, 255, .1)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              SporingCopy.a1_sporing_totalsum,
                              style: inter(13, weight: FontWeight.w800, color: rgba(255, 255, 255, .75), height: spLinje(13)),
                            ),
                          ),
                          Text(total, style: jakarta(21, em: -.02, height: spLinje(21, jakarta: true))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Betaling
        _Stag(
          delay: 160,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Seksjon(SporingCopy.a1_sporing_betaling),
              const SizedBox(height: 9),
              _Kort(
                tile: _betalingTile(o.betaling),
                tittel: o.betalingNavn,
                under: [dato, klokke].where((x) => x.isNotEmpty).join(' · '),
                hale: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      total,
                      style: inter(14, weight: FontWeight.w800, height: spLinje(14)).copyWith(fontFeatures: _kTab),
                    ),
                    const SizedBox(height: 4),
                    _BetaltPille(SporingCopy.betaling(betalingMerke, navn: o.betaling == 0 ? null : o.betalingNavn, klokke: klokke).merke, key: const Key('dsp_sporing_betalt_merke')),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Butikken
        _Stag(
          delay: 220,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Seksjon(SporingCopy.a1_sporing_butikken_tittel),
              const SizedBox(height: 9),
              _Kort(
                tile: _Flis(child: spIkon(_kIkonKlokke, size: 19)),
                tittel: butikk,
                under: t.store?.address ?? o.butikkAdresse,
                hale: Semantics(
                  button: true,
                  label: SporingCopy.a1_sporing_ring_butikken,
                  child: LfPress(
                    key: const Key('cus-sporing-ring-butikken'),
                    onTap: onRingButikk,
                    scale: .92,
                    dy: 0,
                    child: CssBox(
                      width: 40,
                      height: 40,
                      radius: BorderRadius.circular(999),
                      bg: const [
                        CssLinear(180, [Color(0xFFB4F9E2), _kMintDyp]),
                      ],
                      shadows: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .6)), CssShadow(0, 2, 0, 0, rgba(20, 90, 70, .5)), CssShadow(0, 8, 14, -8, rgba(0, 0, 0, .6))],
                      child: Center(child: spIkon(kSpIkonTelefon2, size: 16, color: const Color(0xFF0F2B33), width: 2.3)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // The info grid.
        _Stag(
          delay: 280,
          child: Container(
            // `inset 0 0 0 1px`: the ring sits inside the 12 / 14 padding.
            padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
            decoration: BoxDecoration(
              color: rgba(6, 22, 30, .3),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: rgba(255, 255, 255, .1)),
            ),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _Info(SporingCopy.a1_sporing_ordrenummer, ordreNr)),
                    const SizedBox(width: 12),
                    Expanded(child: _Info(SporingCopy.a1_sporing_aerend_id, o.ordreNr.isEmpty ? t.orderId : o.ordreNr, mono: true)),
                  ],
                ),
                const SizedBox(height: 11),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _Info(SporingCopy.a1_sporing_tidsstempel, [dato, klokke].where((x) => x.isNotEmpty).join(' · '))),
                    const SizedBox(width: 12),
                    Expanded(child: _Info(SporingCopy.a1_sporing_kvittering_stor, SporingCopy.a1_sporing_meg_bestillinger)),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (onSporAegil != null) ...[
          _Stag(
            delay: 310,
            child: LfPress(
              key: const Key('cus-sporing-spor-aegil'),
              onTap: onSporAegil!,
              dy: 2,
              child: CssBox(
                height: 52,
                radius: BorderRadius.circular(999),
                border: Border.all(color: rgba(159, 240, 212, .32)),
                bg: [
                  CssLinear(180, [rgba(92, 224, 184, .2), rgba(92, 224, 184, .07)]),
                ],
                shadows: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .24)), CssShadow(0, 12, 18, -12, rgba(4, 18, 26, .8))],
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const AeGevir(color: _kMint, w: 18, h: 11),
                    const SizedBox(width: 8),
                    Text(AeVerktoyCopy.cus_aegil_spor, style: inter(14, weight: FontWeight.w800, height: spLinje(14))),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        _Stag(
          delay: 340,
          child: LfPress(
            key: const Key('a1_sporing_ark_kundeservice'),
            onTap: onKundeservice,
            dy: 2,
            child: CssBox(
              height: 52, // 50 + the CSS border
              radius: BorderRadius.circular(999),
              border: Border.all(color: rgba(255, 255, 255, .26)),
              bg: [
                CssLinear(180, [rgba(255, 255, 255, .2), rgba(255, 255, 255, .07)]),
              ],
              shadows: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .28)), CssShadow(0, 12, 18, -12, rgba(4, 18, 26, .8))],
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  spIkon(kSpIkonChatBoble, size: 16, color: _kMint),
                  const SizedBox(width: 8),
                  Text(SporingCopy.a1_sporing_kontakt_kundeservice, style: inter(14, weight: FontWeight.w800, height: spLinje(14))),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// `kortStag .45s` with its delay.
class _Stag extends StatelessWidget {
  const _Stag({required this.child, required this.delay});

  final Widget child;
  final double delay;

  @override
  Widget build(BuildContext context) => LfOnce(
    ms: delay + 450,
    child: child,
    builder: (context, t, child) {
      final p = const Cubic(.2, .9, .3, 1).transform(kfP(t, delay, 450));
      return Opacity(
        opacity: p.clamp(0.0, 1.0),
        child: Transform(alignment: Alignment.center, transform: Matrix4.translationValues(0, 18 * (1 - p), 0)..scaleByDouble(.97 + .03 * p, .97 + .03 * p, 1, 1), child: child),
      );
    },
  );
}

/// The sheet's glass card (radius 20/22, the white rim, the deep drop).
class _Glass extends StatelessWidget {
  const _Glass({required this.child, this.radius = 20, this.padding = const EdgeInsets.fromLTRB(13, 12, 13, 12)});

  final Widget child;
  final double radius;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => CssBox(
    radius: BorderRadius.circular(radius),
    clip: true,
    // CSS draws the 1 px border outside the padding; CssBox paints it inside.
    padding: padding + const EdgeInsets.all(1),
    border: Border.all(color: rgba(255, 255, 255, .16)),
    bg: [
      CssLinear(180, [rgba(255, 255, 255, .14), rgba(255, 255, 255, .05)]),
    ],
    shadows: [CssShadow.inset(0, 1, 0, 0, rgba(255, 255, 255, .22)), CssShadow(0, 12, 20, -14, rgba(0, 10, 16, .85))],
    child: child,
  );
}

class _Kort extends StatelessWidget {
  const _Kort({super.key, required this.tile, this.eyebrow, required this.tittel, this.under, this.underWidget, this.hale, this.onTap});

  final Widget tile;
  final String? eyebrow;
  final String tittel;
  final String? under;
  final Widget? underWidget;
  final Widget? hale;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final box = _Glass(
      child: Row(
        children: [
          tile,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (eyebrow != null) ...[_Eyebrow(eyebrow!), const SizedBox(height: 2)],
                Text(
                  tittel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: eyebrow != null ? jakarta(14, em: -.015, height: spLinje(14, jakarta: true)) : inter(13.5, weight: FontWeight.w800, height: spLinje(13.5)),
                ),
                if (underWidget != null)
                  underWidget!
                else if (under != null && under!.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    under!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: inter(11.5, weight: FontWeight.w600, color: rgba(255, 255, 255, .62), height: spLinje(11.5)).copyWith(fontFeatures: _kTab),
                  ),
                ],
              ],
            ),
          ),
          if (hale != null) ...[const SizedBox(width: 10), hale!],
        ],
      ),
    );
    if (onTap == null) return box;
    return LfPress(onTap: onTap, dy: 0, scale: .985, child: box);
  }
}

/// The 10 px uppercase label (`letter-spacing .09em`, 55 % white).
class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.tekst);

  final String tekst;

  @override
  Widget build(BuildContext context) => Text(
    tekst.toUpperCase(),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: inter(10, weight: FontWeight.w800, em: .09, color: rgba(255, 255, 255, .55), height: spLinje(10)),
  );
}

/// A section title with its dot marker (11 px, mint, uppercase).
class _Seksjon extends StatelessWidget {
  const _Seksjon(this.tekst, {this.hoyre});

  final String tekst;
  final String? hoyre;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Row(
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: CssDecoration(
            shape: BoxShape.circle,
            color: _kMintDyp,
            boxShadow: [BoxShadow(color: rgba(92, 224, 184, .8), blurRadius: 8)],
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            tekst.toUpperCase(),
            style: inter(11, weight: FontWeight.w800, em: .1, color: _kMint, height: spLinje(11)),
          ),
        ),
        if (hoyre != null)
          Text(
            hoyre!,
            style: inter(11, weight: FontWeight.w800, color: rgba(255, 255, 255, .6), height: spLinje(11)),
          ),
      ],
    ),
  );
}

/// The 42 px tile: glass, or mint for the sheet's own icon.
class _Flis extends StatelessWidget {
  const _Flis({required this.child, this.mint = false});

  final Widget child;
  final bool mint;

  @override
  Widget build(BuildContext context) => CssBox(
    width: 42,
    height: 42,
    radius: BorderRadius.circular(14),
    bg: [
      CssLinear(160, mint ? [rgba(127, 240, 203, .38), rgba(92, 224, 184, .1)] : [rgba(255, 255, 255, .22), rgba(255, 255, 255, .06)]),
    ],
    shadows: [
      CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .3)),
      CssShadow.inset(0, 0, 0, 1, mint ? rgba(127, 240, 203, .5) : rgba(255, 255, 255, .18)),
      CssShadow(0, 8, 12, -6, rgba(0, 0, 0, .5)),
    ],
    child: Center(child: child),
  );
}

/// The payment tile: Vipps's own, a card for the rest.
Widget _betalingTile(int betaling) => betaling == 3 ? const _VippsTile() : _Flis(child: spIkon(_kIkonKort, size: 19));

const String _kIkonKort = 'M3 6.5h18v11H3zM3 10h18M6.5 14.5h4';

/// A sum line in Din bestilling (Levering / Avgifter / Tips), styled as the «Levering ›» row.
class _SumRad extends StatelessWidget {
  const _SumRad(this.label, this.kr);

  final String label;
  final double kr;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 9),
    child: Row(
      children: [
        Expanded(child: Text(label, style: inter(13.5, weight: FontWeight.w800, height: spLinje(13.5)))),
        Text(KasseCopy.kr(kr), style: inter(13.5, weight: FontWeight.w800, height: spLinje(13.5)).copyWith(fontFeatures: _kTab)),
      ],
    ),
  );
}

/// The Vipps tile: orange with the white Vipps logo.
class _VippsTile extends StatelessWidget {
  const _VippsTile();

  @override
  Widget build(BuildContext context) => CssBox(
    width: 42,
    height: 42,
    radius: BorderRadius.circular(14),
    bg: const [
      CssLinear(160, [Color(0xFFFF7A4D), Color(0xFFFF5B24), Color(0xFFE04A16)], [0, .6, 1]),
    ],
    shadows: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .4)), CssShadow(0, 0, 0, 2, rgba(255, 255, 255, .9)), CssShadow(0, 8, 12, -6, rgba(0, 0, 0, .55))],
    child: Center(
      child: Image.asset('assets/images/vipps_logo_hvit.png', width: 42 * .74, filterQuality: FilterQuality.medium),
    ),
  );
}

/// «Betalt 18:04»: the mint pill with a tick.
class _BetaltPille extends StatelessWidget {
  const _BetaltPille(this.tekst, {super.key});

  final String tekst;

  @override
  Widget build(BuildContext context) => Container(
    height: 22, // 20 + the CSS border
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: BoxDecoration(
      color: rgba(92, 224, 184, .14),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: rgba(127, 240, 203, .45)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        spIkon(_kIkonHake, size: 9, color: _kMint, width: 3.4),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            tekst,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: inter(10.5, weight: FontWeight.w800, color: _kMint, height: spLinje(10.5)),
          ),
        ),
      ],
    ),
  );
}

/// A glass chip («Se alt», «Kvittering»): 32 high.
class _Chip extends StatelessWidget {
  const _Chip({super.key, required this.tekst, this.pil = false, this.ikon, this.onTap});

  final String tekst;
  final bool pil;
  final String? ikon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final box = CssBox(
      height: 34, // 32 + the CSS border
      padding: const EdgeInsets.symmetric(horizontal: 13),
      radius: BorderRadius.circular(999),
      border: Border.all(color: rgba(255, 255, 255, .24)),
      bg: [
        CssLinear(180, [rgba(255, 255, 255, .12), rgba(255, 255, 255, .12)]),
      ],
      shadows: [CssShadow.inset(0, 1, 0, 0, rgba(255, 255, 255, .22))],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ikon != null) ...[spIkon(ikon!, size: 13), const SizedBox(width: 5)],
          Text(tekst, style: inter(12, weight: FontWeight.w800, height: spLinje(12))),
          if (pil) ...[const SizedBox(width: 5), spIkon(_kIkonPil, size: 10, width: 3.2)],
        ],
      ),
    );
    if (onTap == null) return box;
    return LfPress(onTap: onTap, scale: .95, dy: 0, child: box);
  }
}

/// The round glass key (close).
class _GlassRund extends StatelessWidget {
  const _GlassRund({super.key, required this.child, required this.onTap});

  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LfPress(
    onTap: onTap,
    scale: .92,
    dy: 0,
    child: CssBox(
      width: 42, // 40 + the CSS border
      height: 42,
      radius: BorderRadius.circular(999),
      border: Border.all(color: rgba(255, 255, 255, .28)),
      bg: [
        CssLinear(180, [rgba(255, 255, 255, .22), rgba(255, 255, 255, .08)]),
      ],
      shadows: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .3)), CssShadow(0, 8, 14, -8, rgba(0, 0, 0, .6))],
      child: Center(child: child),
    ),
  );
}

/// The live dot with its `livePuls` ring.
class _PulsPrikk extends StatelessWidget {
  const _PulsPrikk();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 8,
    height: 8,
    child: SpLoop(
      builder: (context, t, _) {
        final e = cssEaseOut.transform((t % 1800) / 1800);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Opacity(
                opacity: .9 * (1 - e),
                child: Transform.scale(
                  scale: .6 + 1.3 * e,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(shape: BoxShape.circle, color: _kMintDyp),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: CssDecoration(
                  shape: BoxShape.circle,
                  color: _kMintDyp,
                  boxShadow: [BoxShadow(color: rgba(92, 224, 184, .9), blurRadius: 8)],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _Info extends StatelessWidget {
  const _Info(this.label, this.verdi, {this.mono = false});

  final String label, verdi;
  final bool mono;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Eyebrow(label),
      const SizedBox(height: 2),
      Text(
        verdi,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: mono ? GoogleFonts.ibmPlexMono(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white, height: 16 / 12.5).copyWith(leadingDistribution: TextLeadingDistribution.even) : inter(13, weight: FontWeight.w800, height: spLinje(13)).copyWith(fontFeatures: _kTab),
      ),
    ],
  );
}

/// «Utført av Ærend AI: …» lines on the order's timeline (Customer Step 10;
/// `agent.action_applied` with `done_by_ai`). The key maps to the app's own
/// string; the server's text is the fallback.
class _Effekter extends StatelessWidget {
  const _Effekter({required this.effekter});

  final List<OpsEffect> effekter;

  @override
  Widget build(BuildContext context) => _Glass(
    radius: 22,
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    child: Column(
      key: const Key('cus-sporing-effekter'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Eyebrow(SporingCopy.cus_ai_utfort_eyebrow),
        for (final (i, e) in effekter.indexed) ...[
          SizedBox(height: i == 0 ? 6 : 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Container(width: 7, height: 7, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFF2C14E), boxShadow: [BoxShadow(color: Color(0xFFF2C14E), blurRadius: 6)])),
              ),
              const SizedBox(width: 9),
              Expanded(child: Text(SporingCopy.cus_ai_utfort(e.textKey, e.text, e.textEn), style: inter(12.5, weight: FontWeight.w700, height: 1.4))),
              if (e.at case final at?) ...[const SizedBox(width: 8), Text(spKlokke(at), style: inter(11, weight: FontWeight.w700, color: const Color.fromRGBO(255, 255, 255, .62)).copyWith(fontFeatures: _kTab))],
            ],
          ),
        ],
      ],
    ),
  );
}

/// Design 21 Nov (A4, `Sporing · Fjordløpet-poeng`): the dark pill row with the gold coin and «Fjordløpet: du nådde
/// Bøye 2 · +9 poeng» / «Fjordløpet: du seilte 316 m»; the spec's nearest goal and the week's place keep a second
/// line under it (spec §8 wins over the one-line design).
class _LopetLevert extends StatelessWidget {
  const _LopetLevert({required this.game});

  final Map game;

  @override
  Widget build(BuildContext context) {
    final gate = (game['gate'] as num?)?.toInt();
    final port = gate != null && gate >= 0 && gate < LopetCopy.porter.length ? LopetCopy.porter[gate] : null;
    final under = [
      if (LopetCopy.maalFra(game['goal']) case final m?) m,
      LopetCopy.plassLosgrad((game['place'] as num?)?.toInt(), '${game['losgrad'] ?? ''}'),
      LopetCopy.nesteSeilas,
    ].where((t) => t.isNotEmpty).join(' · ');
    return Container(
      key: const Key('a1_sporing_lopet_levert'),
      constraints: const BoxConstraints(minHeight: 54),
      padding: const EdgeInsets.fromLTRB(12, 9, 16, 9),
      decoration: CssDecoration(
        color: rgba(8, 30, 40, .45),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: rgba(255, 255, 255, .12)),
        boxShadow: [BoxShadow(color: rgba(255, 255, 255, .08), offset: const Offset(0, 1), blurStyle: BlurStyle.inner)],
      ),
      child: Row(
        children: [
          const AeMynt(size: 30, glow: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(LopetCopy.levert(port, (game['best_m'] as num).toInt(), (game['points'] as num?)?.toInt() ?? 0),
                    key: const Key('a1_sporing_lopet_tekst'),
                    style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: -.14, height: 1.25)),
                if (under.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(under, key: const Key('a1_sporing_lopet_maal'), style: TextStyle(color: rgba(255, 255, 255, .7), fontSize: 11.5, fontWeight: FontWeight.w600)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
