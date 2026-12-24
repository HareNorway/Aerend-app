import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../common/home/bergen/bergen_copy.dart' show BergenCopy;
import '../../../networking/ops/cus_api.dart';
import '../../../networking/ops/ops_customer_api.dart';
import '../../../networking/ops/ops_kasse_api.dart';
import '../../../utils/utils.dart' show resolveSelectedLanguage;
import '../../common/auth/launch/lf_css.dart';
import '../../common/auth/launch/lf_motion.dart';
import '../aegil/aegil_bits.dart';
import '../hjelp/noe_galt_sheet.dart';
import '../hjelp/support.dart';
import '../hjem/hjem_harness.dart';
import '../hurtig/hurtig_glass.dart' show HbFlisInn;
import '../kit/bergen_kit.dart';
import '../kit/bergen_perf.dart';
import '../kit/butikk_bilder.dart';
import '../ai/ai_bits.dart';
import '../ai/ai_copy.dart';
import 'bestill_igjen.dart';
import 'meg_ark.dart';
import 'meg_copy_a4.dart';
import 'meg_nav.dart';
import '../kit/laster_skjerm.dart';
import '../kit/laster_dra.dart';
import '../../../data/ops/bud_for_kjokken.dart';
import '../kasse/kasse_copy.dart';
import '../sporing/sporing_copy.dart' show SporingCopy;
import 'package:aerend_customer/screens/bergen/kit/css_decoration.dart';
import '../../../theme/lys/lys_palett.dart';
import '../../../theme/lys/modus_scope.dart';
import '../kit/bergen_status_slor.dart';

/// Ordrehistorikk (new Bergen `erOrdrer`, L8036–8089, + `ohVals` L15336):
/// the orders the customer has placed (`ops.customer.orders`), «Bestill igjen
/// · Dine faste» — the stores ordered from most, each with its banner, logo,
/// «N×» and the last order's sum on the key — then the orders by month, each
/// with the store's logo, code and day, the sum, the «+N poeng» it earned
/// (from the points ledger, when any), the item count and items, the status
/// (or «Sak løst») and «Bestill igjen». A tap opens the order in the dark Ark:
/// status and timeline, the three numbers, the receipt, the case and «Noe
/// galt». «Bestill igjen» only fills the basket; paying stays in Kurv.
class BestillingerScreen extends StatefulWidget {
  const BestillingerScreen({super.key, this.api, this.kasse, this.cus});

  final OpsCustomerApi? api;
  final OpsKasseApi? kasse;
  final CusApi? cus;

  @override
  State<BestillingerScreen> createState() => _BestillingerScreenState();
}

class _Ordre {
  _Ordre(this.raw);
  final Map<String, dynamic> raw;

  int get id => int.tryParse('${raw['order_id']}') ?? 0;
  String get kode => '${raw['code'] ?? ''}'.isEmpty ? 'Æ-$id' : '${raw['code']}';
  Map get store => raw['store'] is Map ? raw['store'] as Map : const {};
  int get storeId => (store['id'] as num?)?.toInt() ?? 0;
  String get butikk => '${store['name'] ?? ''}';

  /// Partner Self-Delivery v2.1 §12: the store that delivered it itself, and got the tip (`actor_reason` only then).
  String? get egenButikk => raw['actor_reason'] != null && raw['delivery_actor'] == 'partner' && butikk.isNotEmpty ? butikk : null;
  DateTime get naar => DateTime.tryParse('${raw['ordered_at'] ?? ''}')?.toLocal() ?? DateTime.now();
  num get sum => (raw['total_pay'] as num?) ?? 0;
  num get levering => (raw['delivery_cost'] as num?) ?? 0;

  /// What a «Gratis levering» premie covered (kr), shown struck through on the receipt.
  num get premieLevering => (raw['premie_delivery'] as num?) ?? 0;
  num get tips => (raw['tip'] as num?) ?? 0;

  /// «Avgifter» (Kassen's service fee): the API's `service_fee`, else what the total has beyond lines, delivery
  /// and tip — the receipt listed lines and delivery only, so its rows did not add up to Totalt.
  num avgift(num linjesum) => (raw['service_fee'] as num?) ?? (sum - linjesum - levering - tips);
  String get state => '${raw['state'] ?? ''}';
  String get stageLabel => '${raw['stage_label'] ?? ''}';
  int get stage => (raw['stage'] as num?)?.toInt() ?? 0;
  bool get betalt => raw['paid'] == true;
  bool get levert => state == 'delivered' || state == 'completed';
  bool get avbestilt => state == 'cancelled';

  /// 03 test pass (CUS-A22 c): a «Henting» order ends «Hentet» at the counter, with no «På vei».
  bool get hent => raw['mode'] == 'pickup';
  bool get aktiv => betalt && !levert && !avbestilt;

  /// How many of Bestilt · Bekreftet · Tilberedes · På vei · Levert are done,
  /// from the order's ops state. An unpaid order that is still under way
  /// (cash, or a payment not confirmed yet) is not «aktiv», but its sheet must
  /// not show it as delivered either.
  int get ferdigeSteg => switch (state) {
        'delivered' || 'completed' => 5,
        'picked_up' || 'arrived_customer' => hent ? 5 : 4,
        'ready' when hent => 4,
        'seen' || 'ready' => 3,
        // Dispatch v1: booked (a courier said yes; the store gets it at its kitchen start) reads as Bekreftet.
        'accepted' || 'booked' => 2,
        _ => 1,
      };
  List<Map> get linjer => raw['items'] is List ? (raw['items'] as List).whereType<Map>().toList() : const [];
  int get antall => linjer.fold<int>(0, (a, l) => a + ((l['quantity'] ?? l['qty'] ?? 1) as num).toInt());
  String get varer => linjer.map((l) => '${l['name'] ?? ''}').where((x) => x.isNotEmpty).join(' · ');
}

/// What the status pill says and how it looks (`statusTx` / `statusBg` …).
class _Status {
  const _Status(this.tekst, {this.gull = false, this.ikon = _ikHake, this.oransje = false});
  final String tekst;
  final bool gull;
  final bool oransje;
  final String ikon;
}

const String _ikHake = 'M5 12.5l4.5 4.5L19 7.5';
const String _ikKryss = 'M7 7l10 10M17 7L7 17';
const String _ikSkjold = 'M12 3l7 3v5c0 4.5-3 8-7 9-4-1-7-4.5-7-9V6z M9 12l2 2 4-4';
const String _ikIgjen = 'M20 11a8 8 0 1 0-2.3 5.7 M20 4v7h-7';

class _BestillingerScreenState extends State<BestillingerScreen> {
  late final OpsCustomerApi _api = widget.api ?? OpsCustomerApi();
  late final OpsKasseApi _kasse = widget.kasse ?? OpsKasseApi();
  late final CusApi _cus = widget.cus ?? CusApi();

  /// Customer Step 10: the issue window per order, read when its sheet opens.
  final Map<int, CusIssueStatus?> _sakStatus = {};
  List<_Ordre> _ordrer = const [];
  final Map<int, int> _kroner = {};
  final Map<int, ButikkBilder> _bilder = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
    // «Sak på ordren» reads the customer's cases from the server (Step 5).
    SupportStore.instance.oppdater();
  }

  /// Customer Step 14: order id → the assistant whose request became the order («Via {AI}»).
  Map<int, CusAiVia> _via = const {};

  /// V3-P9-03: the server did not answer (offline, 5xx) and nothing is shown — not «Ingen bestillinger ennå».
  bool _feilet = false;

  Future<void> _load() async {
    final rows = await _api.orders(limit: 50);
    // V3-P9-03: `orders()` folds «no answer» into [] — it says which it was.
    final utenSvar = _api.ordreUtenSvar;
    _cus.aiOrdersVia().then((v) { if (mounted && v.isNotEmpty) setState(() => _via = v); });
    final ledger = await _api.pointsLedger();
    if (!mounted) return;
    final kr = <int, int>{};
    for (final e in ledger) {
      if ('${e['ref_type']}' != 'order') continue;
      final id = int.tryParse('${e['ref_id']}');
      final a = (e['amount'] as num?)?.toInt() ?? 0;
      if (id != null && a > 0) kr[id] = (kr[id] ?? 0) + a;
    }
    setState(() {
      _ordrer = [for (final r in rows) _Ordre(r)]..sort((a, b) => b.naar.compareTo(a.naar));
      _kroner
        ..clear()
        ..addAll(kr);
      _feilet = utenSvar && _ordrer.isEmpty;
      _loading = false;
    });
    if (HjemHarness.ohOrdre case final id? when kDebugMode) {
      final noeGalt = HjemHarness.ohNoeGalt;
      HjemHarness.ohOrdre = null;
      HjemHarness.ohNoeGalt = false;
      final o = _ordrer.where((x) => x.id == id).firstOrNull;
      final sak = HjemHarness.ohSak;
      HjemHarness.ohSak = false;
      if (o != null) WidgetsBinding.instance.addPostFrameCallback((_) => noeGalt ? _noeGalt(o) : (sak ? _noeGalt(o) : _apne(o)));
    }
    // The logos and banners (the store page), a dozen stores at most.
    final ids = <int>[];
    for (final o in _ordrer) {
      if (o.storeId > 0 && !ids.contains(o.storeId)) ids.add(o.storeId);
    }
    final b = await ButikkBilder.alle(ids.take(12));
    if (mounted) setState(() => _bilder.addAll(b));
  }

  /// «Noe galt med bestillingen?» on [o] — the C2 sheet when the surface is
  /// on (Customer Step 10), else the plain three-step sheet.
  Future<void> _noeGalt(_Ordre o, {CusIssueStatus? status}) async {
    final issue = await noeGaltFlyt(
      context,
      ordre: SupportOrdre.fraRad(o.raw),
      api: _cus,
      status: status,
      linjer: [
        for (final l in o.linjer) (((l['quantity'] ?? l['qty'] ?? 1) as num).toInt(), '${l['name'] ?? ''}', ((l['unit_price'] as num?) ?? 0) * ((l['quantity'] ?? 1) as num)),
      ],
    );
    if (issue != null && mounted) SupportStore.instance.settSak(issue);
  }

  /// «Ikke løst»: the case goes back to a person.
  Future<void> _ikkeLost(CusIssue i) async {
    final r = await _cus.issueReopen(i.id);
    if (!mounted) return;
    if (r != null) SupportStore.instance.settSak(r);
    showBergenToast(context, r == null ? BergenRoutes.provIgjen : CusIssueCopy.cus_sak_gjenaapnet);
  }

  /// «Bestill igjen»: the order's lines into the basket, then the basket
  /// (shared with Hjem's Vindu, `bestill_igjen.dart`).
  Future<void> _igjen(_Ordre o) => bestillIgjen(context, kasse: _kasse, storeId: o.storeId, butikk: o.butikk, linjer: [for (final l in o.linjer) Map<String, dynamic>.from(l)]);

  /// V1-HIS-03: «Del kvittering» — the order's receipt PDF in the share sheet.
  Future<void> _delKvittering(_Ordre o) async {
    final pdf = await _api.receiptPdf(o.id);
    if (!mounted) return;
    if (pdf == null) {
      showBergenToast(context, SporingCopy.a1_sporing_kvittering_feil);
      return;
    }
    final dir = await getTemporaryDirectory();
    final fil = File('${dir.path}/kvittering-${o.kode}.pdf');
    await fil.writeAsBytes(pdf, flush: true);
    if (!mounted) return;
    // iOS 26 refuses a share sheet without an anchor (sharePositionOrigin).
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    await Share.shareXFiles([XFile(fil.path, mimeType: 'application/pdf')], subject: SporingCopy.a1_sporing_kvittering, sharePositionOrigin: origin);
  }

  /// The order in the dark Ark (`kArk ordre`, L9861–9891).
  void _apne(_Ordre o) {
    if (o.aktiv) {
      BergenRoutes.push(context, '/bergen/sporing/${o.id}');
      return;
    }
    // Customer Step 10: the issue window and the case on this order (null → the surface is off).
    if (o.levert && !_sakStatus.containsKey(o.id)) {
      _cus.issueStatus(o.id).then((st) {
        if (!mounted) return;
        setState(() => _sakStatus[o.id] = st);
        if (st?.issue != null) SupportStore.instance.settSak(st!.issue!);
        SupportStore.instance.endret.value++;
      });
    }
    final kr = _kroner[o.id];
    final steg = o.avbestilt ? 1 : o.ferdigeSteg;
    final status = _status(o, medSak: false);
    showMegArk<void>(
      context,
      key: const Key('oh-ordre-sheet'),
      mork: true,
      title: '${o.kode} · ${o.butikk}',
      subtitle: OhCopy.arkLinje,
      body: (ctx, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Customer Step 14: «Bestilt via {AI} · {dato}» (design Kvittering 10054).
          if (_via[o.id] case final via?) ...[
            Row(children: [AiViaChip(via.name), const SizedBox(width: 8), Expanded(child: Text(AiCopy.cus_ai_bestilt_via_dato(via.name, '${OhCopy.dag(o.naar)} · ${o.naar.hour.toString().padLeft(2, '0')}:${o.naar.minute.toString().padLeft(2, '0')}'), key: const Key('cus-ai-kvittering-via'), style: inter(12, weight: FontWeight.w700, color: ctx.aeM(const Color.fromRGBO(255, 255, 255, .75), LysPalett.sekundar))))]),
            const SizedBox(height: 10),
          ],
          _StatusKort(status: status.tekst, dato: OhCopy.dag(o.naar), ferdig: steg, avbestilt: o.avbestilt, steg: OhCopy.tidFor(o.hent)),
          const SizedBox(height: 10),
          _Tall(
            fliser: [
              (OhCopy.kr(o.sum), o.betalt ? OhCopy.betalt : OhCopy.totalt.toLowerCase(), 0),
              if (kr != null) ('+$kr', OhCopy.kronerNavn, 1),
              (status.tekst, OhCopy.dag(o.naar), 2),
            ],
          ),
          const SizedBox(height: 10),
          _Kvittering(o: o),
          // Sak på ordren (L9883) and «Noe galt med bestillingen?» — with the C2
          // issue (Customer Step 10) when one exists; the entry row inside the window.
          ValueListenableBuilder<int>(
            valueListenable: SupportStore.instance.endret,
            builder: (context, _, _) {
              final issue = SupportStore.instance.issueFor(o.id);
              final sak = issue == null ? SupportStore.instance.sakFor(o.id) : null;
              final st = _sakStatus[o.id];
              final kanMelde = st == null ? !o.avbestilt : st.canReport;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (issue != null) ...[const SizedBox(height: 10), IssueSakRad(issue: issue, onIkkeLost: () => _ikkeLost(issue))],
                  if (sak != null) ...[const SizedBox(height: 10), SakPaaOrdren(sak: sak)],
                  if (kanMelde && (issue == null || issue.open)) ...[
                    const SizedBox(height: 10),
                    NoeGaltRad(
                      under: st == null ? null : CusIssueCopy.cus_sak_rad_under(st.slaMinutes),
                      onTap: () {
                        Navigator.of(context).pop();
                        _noeGalt(o, status: st);
                      },
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
      // V1-HIS-03: the design's «Del kvittering» beside «Bestill igjen» (`kArkSek`) — the receipt PDF, shared as
      // Sporing shares it (D-R34: the share sheet, not the prototype's toast).
      secondary: o.levert ? MegArkButton(key: const Key('oh-ordre-del'), label: OhCopy.delKvittering, onTap: () => _delKvittering(o)) : null,
      primary: MegArkButton(
        key: const Key('oh-ordre-igjen'),
        label: OhCopy.bestillIgjenSum(o.sum),
        onTap: () {
          Navigator.of(context).pop();
          _igjen(o);
        },
      ),
    );
  }

  /// The pill: «Sak løst» (gold) for an order whose case is resolved; else
  /// the order's own status. The design's «· 89 kr tilbake» needs the credit,
  /// which the case does not carry, so it is left out.
  _Status _status(_Ordre o, {bool medSak = true}) {
    final sak = medSak ? SupportStore.instance.sakFor(o.id) : null;
    if (sak != null && sak.loest) return _Status(OhCopy.sakLoest, gull: true, ikon: _ikSkjold);
    if (o.levert || (o.hent && o.state == 'picked_up')) return _Status(o.hent ? OhCopy.hentet : OhCopy.levert);
    if (o.avbestilt) return _Status(OhCopy.avbestilt, oransje: true, ikon: _ikKryss);
    // Dispatch v1 (CONTRACT §1.3): «Finner bud» while a courier is being found; booked is confirmed. Neither says a
    // courier is on the way (D25).
    // v3 Step 9 (D37, guide §9): a scheduled order is «Bekreftet» from the start, never «Finner bud».
    final planlagt = BudForKjokken.planlagt(o.raw);
    if (o.state == 'booking' && !planlagt) return _Status(KasseCopy.dsp_finner_tittel);
    if (o.state == 'booked' || (o.state == 'booking' && planlagt)) return _Status(OhCopy.tid[1]);
    return _Status(o.stageLabel.isEmpty ? OhCopy.paaVei : SporingCopy.stadieEtikett(o.stageLabel, stage: o.stage, pickup: o.hent));
  }

  /// V3-P9-03: the list could not be read — said as Premiehylla / Butikken do (V2-NET-01, V1-NET-02), with «Prøv igjen».
  Widget _feil(bool lys) => Padding(
        key: const Key('v3_oh_feil'),
        padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 10),
        child: Column(
          children: [
            Image.asset(aePose('find'), width: 150, height: 150, fit: BoxFit.contain),
            const SizedBox(height: 10),
            Text(A4MegCopy.v2_meg_ordrer_ukjent, textAlign: TextAlign.center, style: jakarta(17, color: lys ? LysPalett.tittel : Colors.white)),
            const SizedBox(height: 6),
            Text(A4MegCopy.v2_hylla_feil_text, textAlign: TextAlign.center, style: inter(12.5, color: lys ? LysPalett.sekundar : const Color(0xFFBFD6DC))),
            const SizedBox(height: 16),
            AePress(
              onTap: () {
                setState(() {
                  _feilet = false;
                  _loading = true;
                });
                _load();
              },
              child: Container(
                key: const Key('v3_oh_feil_cta'),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFA6F8DD), Color(0xFF3CC79F)]),
                  boxShadow: const [BoxShadow(color: Color(0xFF23946F), offset: Offset(0, 3))],
                ),
                child: Text(A4MegCopy.v2_hylla_feil_cta, style: jakarta(13.5, color: const Color(0xFF0F2A33))),
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => BergenSkjermLaster(aktiv: _loading, navn: 'Bestillinger', child: _bygg(context));

  /// `.mk3`: the fjord gradient with its top-left glow (dark), `--lys-ull` (Lys).
  static Widget _bakgrunn(bool lys) => CssBox(
        bg: lys
            ? const [CssSolid(LysPalett.ull)]
            : const [
                CssRadial([Color.fromRGBO(255, 255, 255, .22), Color.fromRGBO(255, 255, 255, 0)], stops: [0, .6], rx: .8, ry: .5, cx: .14, cy: 0),
                CssLinear(180, [Color(0xFF2A6272), Color(0xFF1E4F5C), Color(0xFF173E48)], [0, .42, 1]),
              ],
      );

  Widget _bygg(BuildContext context) {
    final O = _ordrer;
    final kr = _kroner.values.fold<int>(0, (a, b) => a + b);
    // Dine faste: the stores ordered from most (four at most).
    final tell = <int, List<_Ordre>>{};
    for (final o in O) {
      tell.putIfAbsent(o.storeId, () => []).add(o);
    }
    final faste = tell.values.toList()..sort((a, b) => b.length.compareTo(a.length));
    // By month, newest first.
    final grupper = <String, List<_Ordre>>{};
    for (final o in O) {
      grupper.putIfAbsent(OhCopy.maaned(o.naar), () => []).add(o);
    }
    // `.mk3` (Ordrehistorikk): the fjord gradient dark, `--lys-ull` / `--lys-brod` in Lys.
    final lys = context.lys;
    return Scaffold(
      backgroundColor: lys ? LysPalett.ull : const Color(0xFF173E48),
      body: LfFrame(
        child: Builder(
          builder: (context) {
            final top = MediaQuery.paddingOf(context).top;
            return AeOnce(
              kind: AeInn.skjermInn,
              ms: 340,
              curve: const Cubic(.2, .9, .3, 1),
              child: Stack(
                children: [
                  Positioned.fill(child: _bakgrunn(lys)),
                  Positioned.fill(
                    child: _loading
                        ? const Center(child: CircularProgressIndicator(color: BergenTokens.mint))
                        : ListenableBuilder(
                            listenable: SupportStore.instance.endret,
                            builder: (context, _) => BergenDraLaster(
                              onRefresh: _load,
                              child: ListView(
        physics: BergenDraLaster.physics,
                              key: const Key('oh-list'),
                              padding: EdgeInsets.fromLTRB(16, top, 16, 130),
                              children: [
                                Align(alignment: Alignment.centerLeft, child: OhTilbake(onTap: () => Navigator.of(context).maybePop())),
                                const SizedBox(height: 14),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(OhCopy.tittel, style: jakarta(27, em: -.035, color: lys ? LysPalett.tittel : Colors.white)),
                                      const SizedBox(height: 3),
                                      // V3-P9-03: not «0 bestillinger» when the list could not be read.
                                      if (!_feilet) Text(OhCopy.under(O.length, kr), key: const Key('oh-under'), style: inter(12.5, weight: FontWeight.w700, color: lys ? LysPalett.sekundar : const Color(0xFFBFD6DC))),
                                    ],
                                  ),
                                ),
                                if (O.isEmpty && _feilet)
                                  _feil(lys)
                                else if (O.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 10),
                                    child: Column(
                                      children: [
                                        Image.asset(aePose('find'), width: 150, height: 150, fit: BoxFit.contain),
                                        const SizedBox(height: 10),
                                        Text(OhCopy.tom, style: jakarta(17, color: lys ? LysPalett.tittel : Colors.white)),
                                        const SizedBox(height: 10),
                                        SizedBox(width: 240, child: Text(OhCopy.tomSub, textAlign: TextAlign.center, style: inter(12.5, color: lys ? LysPalett.sekundar : const Color(0xFFBFD6DC)))),
                                      ],
                                    ),
                                  )
                                else ...[
                                  const SizedBox(height: 20),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 4),
                                    child: Row(
                                      children: [
                                        Flexible(child: Text(OhCopy.bestillIgjen, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: jakarta(18, em: -.02, color: lys ? LysPalett.tittel : Colors.white))),
                                        const SizedBox(width: 8),
                                        Container(
                                          key: const Key('oh-dine-faste'),
                                          height: 22,
                                          padding: const EdgeInsets.symmetric(horizontal: 8),
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(999),
                                            // `.mk8h`: mint .18 / `#7FF0CB` dark, `--lys-mint-dis` / `--lys-mint-tekst` light.
                                            color: lys ? LysPalett.mintDis : const Color.fromRGBO(92, 224, 184, .18),
                                            border: Border.all(color: const Color.fromRGBO(92, 224, 184, .4)),
                                          ),
                                          child: Text(OhCopy.dineFaste, style: inter(11, weight: FontWeight.w800, color: lys ? LysPalett.mintTekst : const Color(0xFF7FF0CB))),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SizedBox(
                                    height: 10 + 2 + _Fast.hoyde + 18,
                                    child: OverflowBox(
                                      maxWidth: 390,
                                      child: ListView(
                                        key: const Key('oh-faste'),
                                        scrollDirection: Axis.horizontal,
                                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                                        children: [
                                          for (final (i, l) in faste.take(4).indexed) ...[
                                            if (i > 0) const SizedBox(width: 10),
                                            HbFlisInn(
                                              delayMs: 60 + i * 80.0,
                                              child: _Fast(o: l.first, ganger: l.length, bilder: _bilder[l.first.storeId], onApne: () => _apne(l.first), onIgjen: () => _igjen(l.first)),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                  for (final g in grupper.entries) ...[
                                    const SizedBox(height: 4),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(4, 6, 4, 10),
                                      child: LayoutBuilder(builder: (context, rad) => Row(
                                        children: [
                                          // V1-HIS-02: the month keeps its whole name («DESEMBER»), as designed; it was a flex-1 share
                                          // of the row and read «DESEMB…». The count · sum gives way instead.
                                          Text(g.key.toUpperCase(), key: Key('oh-maaned-${g.key}'), maxLines: 1, softWrap: false, style: inter(11, weight: FontWeight.w800, em: .12, color: lys ? LysPalett.mintTekst : const Color(0xFF7FF0CB))),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Container(
                                              height: 1,
                                              constraints: const BoxConstraints(minWidth: 12),
                                              decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color.fromRGBO(127, 240, 203, .4), Color.fromRGBO(127, 240, 203, 0)])),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          // …and sits flush right as in the design, the line running up to it (a flex-3 share left a gap).
                                          ConstrainedBox(
                                            constraints: BoxConstraints(maxWidth: rad.maxWidth * .55),
                                            child: Text(
                                              '${OhCopy.antBestillinger(g.value.length)} · ${OhCopy.kr(g.value.fold<num>(0, (a, o) => a + o.sum))}',
                                              key: Key('oh-maaned-sum-${g.key}'),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              softWrap: false,
                                              style: aeTab(inter(11.5, weight: FontWeight.w700, color: lys ? LysPalett.sekundar : const Color.fromRGBO(255, 255, 255, .7))),
                                            ),
                                          ),
                                        ],
                                      )),
                                    ),
                                    for (final (i, o) in g.value.indexed) ...[
                                      if (i > 0) const SizedBox(height: 10),
                                      _OrdreKort(o: o, kroner: _kroner[o.id], bilder: _bilder[o.storeId], status: _status(o), via: _via[o.id], onApne: () => _apne(o), onIgjen: () => _igjen(o)),
                                    ],
                                  ],
                                ],
                              ],
                            )),
                          ),
                  ),
                  const Positioned(left: 0, right: 0, bottom: 0, child: MegNav()),
                  // V3 Step 6 (D-R39): the cards fade out before the status-bar clock.
                  Positioned.fill(child: BergenStatusSlor(bakgrunn: _bakgrunn(lys))),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The store tint (`farge`, by the store's name).
List<Color> _farge(String navn) {
  const pal = [
    [Color(0xFF4FA3B3), Color(0xFF1E4F5C)],
    [Color(0xFFF68450), Color(0xFFE65A28)],
    [Color(0xFF7FE6C6), Color(0xFF2FB893)],
    [Color(0xFF9DB8C4), Color(0xFF5E7F8C)],
    [Color(0xFFC7B59A), Color(0xFF8C7A5E)],
    [Color(0xFF6F86C9), Color(0xFF3A4E8C)],
  ];
  var h = 0;
  for (final c in navn.runes) {
    h = (h * 31 + c) % 997;
  }
  return pal[h % pal.length];
}

/// The kind icon on the tint when there is no logo (`KI`).
String _katIkon(String navn) {
  final n = navn.toLowerCase();
  if (RegExp(r'wok|thai').hasMatch(n)) return 'M4 11h16a8 8 0 0 1-16 0z M9 7l6-4 M12 7l6-3';
  if (RegExp(r'pizza|maria|napoli|trattoria').hasMatch(n)) return 'M12 3 21 20H3z M10 12v.01 M14 15v.01';
  return 'M3 13h18a9 9 0 0 1-18 0z M12 4v3';
}

/// The store's logo on white (80 %, contained), else the tint and its icon.
class _Logo extends StatelessWidget {
  const _Logo({required this.navn, required this.url, required this.size, required this.ikon});
  final String navn;
  final String? url;
  final double size;
  final double ikon;

  @override
  Widget build(BuildContext context) {
    final tint = DecoratedBox(
      decoration: BoxDecoration(gradient: LinearGradient(begin: const Alignment(-.34, -.94), end: const Alignment(.34, .94), colors: _farge(navn))),
      child: Center(child: AeIkon(_katIkon(navn), size: ikon, stroke: 2)),
    );
    return SizedBox(
      width: size,
      height: size,
      child: url == null
          ? tint
          : ColoredBox(
              color: Colors.white,
              child: Center(
                child: SizedBox(
                  width: size * .8,
                  height: size * .8,
                  child: CachedNetworkImage(imageUrl: url!, memCacheWidth: 160, fit: BoxFit.contain, errorWidget: (_, _, _) => tint, placeholder: (_, _) => const SizedBox.shrink()),
                ),
              ),
            ),
    );
  }
}

/// The glass card (`.14 → .05`, 1px white .16, the top light and the drop),
/// with CSS shadows (a Flutter `BoxShadow` would show through the glass).
Widget _glas({
  required double r,
  required Widget child,
  EdgeInsets? padding,
  double? width,
  double? height,
  bool clip = false,
  double topp = .24,
  double toppY = 1.5,
  CssShadow fall = const CssShadow(0, 18, 30, -20, Color.fromRGBO(0, 10, 16, .9)),
  bool lys = false,
}) => CssBox(
  width: width,
  height: height,
  radius: BorderRadius.circular(r),
  clip: clip,
  padding: padding,
  // Lys (`.mk9r` / `.mkdj` / `.mkdk`): `--lys-hvit`, 1px `--lys-kant-farge`, `--lys-kortskygge`.
  bg: lys
      ? const [CssSolid(LysPalett.hvit)]
      : const [
          CssLinear(180, [Color.fromRGBO(255, 255, 255, .14), Color.fromRGBO(255, 255, 255, .05)]),
        ],
  border: Border.all(color: lys ? LysPalett.kantFarge : const Color.fromRGBO(255, 255, 255, .16)),
  shadows: lys ? LysPalett.kortskygge : [CssShadow.inset(0, toppY, 0, 0, Color.fromRGBO(255, 255, 255, topp)), fall],
  child: child,
);

/// The orange «↻ …» key (`o.igjen` / `f.igjen`): 13 round, the 3 px base.
class _Igjen extends StatelessWidget {
  const _Igjen({super.key, required this.tekst, required this.onTap, this.hoyde = 38, this.fontPx = 13, this.full = false});
  final String tekst;
  final VoidCallback onTap;
  final double hoyde;
  final double fontPx;
  final bool full;

  @override
  Widget build(BuildContext context) => AePress(
    onTap: onTap,
    dy: 2,
    child: CssBox(
      height: hoyde,
      radius: BorderRadius.circular(13),
      bg: const [
        CssLinear(180, [Color(0xFFF9A273), Color(0xFFF26D3D), Color(0xFFDD5A25)], [0, .56, 1]),
      ],
      shadows: const [
        CssShadow.inset(0, 1.5, 0, 0, Color.fromRGBO(255, 255, 255, .45)),
        CssShadow(0, 3, 0, 0, Color.fromRGBO(160, 60, 20, .6)),
        CssShadow(0, 12, 20, -10, Color.fromRGBO(242, 109, 61, .8)),
      ],
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        mainAxisSize: full ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const AeIkon(_ikIgjen, size: 14, stroke: 2.6),
          const SizedBox(width: 6),
          // V1-HIS-01: a sum with øre is longer («1 249,50 kr»); in the 168 card it shrinks to fit, never overflows.
          if (full)
            Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(tekst, maxLines: 1, softWrap: false, style: aeTab(inter(fontPx, weight: FontWeight.w800)))))
          else
            Text(tekst, style: aeTab(inter(fontPx, weight: FontWeight.w800))),
        ],
      ),
    ),
  );
}

/// A «Dine faste» card (168 wide, L8053–8067): the banner (or the tint),
/// «↻ N×», the logo over the banner's edge, name, items and the sum key.
class _Fast extends StatelessWidget {
  const _Fast({required this.o, required this.ganger, required this.bilder, required this.onApne, required this.onIgjen});
  final _Ordre o;
  final int ganger;
  final ButikkBilder? bilder;
  final VoidCallback onApne;
  final VoidCallback onIgjen;

  static const double hoyde = 206;

  @override
  Widget build(BuildContext context) {
    final banner = bilder?.banner;
    final lys = context.lys;
    return AePress(
      onTap: onApne,
      dy: 0,
      scale: .98,
      child: _glas(
        lys: lys,
        r: 22,
        width: 168,
        height: hoyde,
        clip: true,
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 64,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: const Alignment(-.34, -.94), end: const Alignment(.34, .94), colors: _farge(o.butikk)))),
                      if (banner != null)
                        // `bpKB 16s ease-in-out infinite alternate` (rests in lite / still).
                        LfLoop(
                          builder: (context, t, child) {
                            final ping = (t / 16000) % 2;
                            final p = cssEaseInOut.transform(ping <= 1 ? ping : 2 - ping);
                            return Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.identity()
                                ..scaleByDouble(1.04 + .13 * p, 1.04 + .13 * p, 1, 1)
                                ..translateByDouble(-.025 * 168 * p, -.02 * 64 * p, 0, 1),
                              child: child,
                            );
                          },
                          child: CachedNetworkImage(imageUrl: banner, memCacheWidth: BergenPerf.decodeWidth, fit: BoxFit.cover, errorWidget: (_, _, _) => const SizedBox.shrink()),
                        ),
                      const DecoratedBox(
                        decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.fromRGBO(10, 26, 34, 0), Color.fromRGBO(10, 26, 34, .5)])),
                      ),
                      Positioned(
                        right: 8,
                        top: 8,
                        child: Container(
                          height: 22,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: const Color.fromRGBO(10, 26, 34, .5),
                            border: Border.all(color: const Color.fromRGBO(255, 255, 255, .2)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const AeIkon(_ikIgjen, size: 11, stroke: 2.6, color: Color(0xFF7FF0CB)),
                              const SizedBox(width: 4),
                              Text('$ganger×', style: aeTab(inter(11, weight: FontWeight.w800))),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 22 + 6, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(o.butikk, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: inter(14.5, weight: FontWeight.w800, em: -.01, color: lys ? LysPalett.brod : Colors.white)),
                        const SizedBox(height: 1),
                        SizedBox(
                          height: 31,
                          child: Text(o.varer, maxLines: 2, overflow: TextOverflow.clip, style: inter(11.5, weight: FontWeight.w600, height: 1.35, color: lys ? LysPalett.sekundar : const Color.fromRGBO(255, 255, 255, .7))),
                        ),
                        const Spacer(),
                        _Igjen(key: Key('oh-fast-${o.storeId}'), tekst: OhCopy.kr(o.sum), onTap: onIgjen, hoyde: 40, fontPx: 13.5, full: true),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            // The logo over the banner's edge (`margin-top: -22px`).
            Positioned(
              left: 12,
              top: 64 - 22,
              child: CssBox(
                width: 44,
                height: 44,
                radius: BorderRadius.circular(14),
                clip: true,
                border: Border.all(color: const Color(0xFF1F5463), width: 3),
                shadows: const [CssShadow(0, 8, 14, -8, Color.fromRGBO(0, 10, 16, .9))],
                child: _Logo(navn: o.butikk, url: bilder?.logo, size: 38, ikon: 19),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An order (L8069–8086).
class _OrdreKort extends StatelessWidget {
  const _OrdreKort({required this.o, required this.kroner, required this.bilder, required this.status, required this.onApne, required this.onIgjen, this.via});
  final _Ordre o;

  /// Customer Step 14: «Via {AI}» (design Ordrer 8233).
  final CusAiVia? via;
  final int? kroner;
  final ButikkBilder? bilder;
  final _Status status;
  final VoidCallback onApne;
  final VoidCallback onIgjen;

  @override
  Widget build(BuildContext context) {
    final lys = context.lys;
    final (bg0, bd0, c0, ikBg, ikC) = status.gull
        ? (const Color.fromRGBO(242, 193, 78, .14), const Color.fromRGBO(242, 193, 78, .4), const Color(0xFFFFD98A), const [Color(0xFFFFE08A), Color(0xFFF2C14E)], const Color(0xFF5E4318))
        : status.oransje
        ? (const Color.fromRGBO(242, 109, 61, .16), const Color.fromRGBO(242, 109, 61, .45), const Color(0xFFFFB08A), const [Color(0xFFFFC29E), Color(0xFFF26D3D)], Colors.white)
        : (const Color.fromRGBO(92, 224, 184, .14), const Color.fromRGBO(92, 224, 184, .4), const Color(0xFF7FF0CB), const [Color(0xFFB4F9E2), Color(0xFF5CE0B8)], const Color(0xFF0F2B33));
    // Lys (`ordreVals` L18517 statusBg/Bd/C): gold `--lys-gull-dis` / `rgba(74,48,10,.2)` / `--lys-gull-tekst`,
    // mint `--lys-mint-dis` / `rgba(11,107,87,.25)` / `--lys-mint-tekst`; «Avbestilt» (app-only) the glød twins.
    final (bg, bd, c) = !lys
        ? (bg0, bd0, c0)
        : status.gull
        ? (LysPalett.gullDis, const Color.fromRGBO(74, 48, 10, .2), LysPalett.gullTekst)
        : status.oransje
        ? (LysPalett.glodDis, const Color.fromRGBO(166, 58, 18, .25), LysPalett.glodTekst)
        : (LysPalett.mintDis, const Color.fromRGBO(11, 107, 87, .25), LysPalett.mintTekst);
    return AePress(
      key: Key('oh-ordre-${o.id}'),
      onTap: onApne,
      dy: 0,
      scale: .99,
      child: _glas(
        lys: lys,
        r: 22,
        padding: const EdgeInsets.all(12),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: const [
                        BoxShadow(color: Color.fromRGBO(255, 255, 255, .18), spreadRadius: 1),
                        BoxShadow(color: Color.fromRGBO(0, 10, 16, .9), offset: Offset(0, 8), blurRadius: 14 / 2 / .57735, spreadRadius: -8),
                      ],
                    ),
                    child: _Logo(navn: o.butikk, url: bilder?.logo, size: 48, ikon: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(o.butikk, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: inter(15, weight: FontWeight.w800, em: -.01, color: lys ? LysPalett.brod : Colors.white)),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Text(o.kode, style: aeTab(inter(12, weight: FontWeight.w600, color: lys ? LysPalett.sekundar : const Color.fromRGBO(255, 255, 255, .66)))),
                            const SizedBox(width: 6),
                            Container(width: 3, height: 3, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color.fromRGBO(255, 255, 255, .45))),
                            const SizedBox(width: 6),
                            if (via != null) ...[AiViaChip(via!.name), const SizedBox(width: 6)],
                            Flexible(child: Text(OhCopy.dag(o.naar), maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: inter(12, weight: FontWeight.w600, color: lys ? LysPalett.sekundar : const Color.fromRGBO(255, 255, 255, .66)))),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(OhCopy.kr(o.sum), style: aeTab(inter(17, weight: FontWeight.w800, em: -.02, color: lys ? LysPalett.brod : Colors.white))),
                      if (kroner != null) ...[
                        const SizedBox(height: 4),
                        Container(
                          height: 22,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            // `.mk9s`: the gold glass dark, `--lys-gull-dis` / `--lys-gull-tekst` light; the star `.mk3k` fill `#4A300A`.
                            color: lys ? LysPalett.gullDis : null,
                            gradient: lys ? null : const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.fromRGBO(255, 224, 138, .22), Color.fromRGBO(242, 193, 78, .14)]),
                            border: Border.all(color: const Color.fromRGBO(242, 193, 78, .45)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AeIkon('M12 3l2.6 5.3 5.9.9-4.3 4.1 1 5.8L12 16.4 6.8 19.1l1-5.8L3.5 9.2l5.9-.9z', size: 11, stroke: 0, fill: lys ? const Color(0xFF4A300A) : const Color(0xFFF2C14E)),
                              const SizedBox(width: 4),
                              Text(OhCopy.kroner(kroner!), style: inter(11, weight: FontWeight.w800, color: lys ? LysPalett.gullTekst : const Color(0xFFFFD98A))),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Container(
                    height: 24,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      // `.mk9t`: `--lys-dis`, `--lys-kant-farge`, `--lys-sekundar` in Lys; the bag `.mku` stroke `#1E4F5C`.
                      color: lys ? LysPalett.dis : const Color.fromRGBO(255, 255, 255, .08),
                      border: Border.all(color: lys ? LysPalett.kantFarge : const Color.fromRGBO(255, 255, 255, .12)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AeIkon('M5 7h14l-1.3 11H6.3z M9 7V5.5a3 3 0 0 1 6 0V7', size: 11, stroke: 2.4, color: lys ? const Color(0xFF1E4F5C) : const Color(0xFFDCE9EC)),
                        const SizedBox(width: 4),
                        Text(OhCopy.antVarer(o.antall), style: inter(11, weight: FontWeight.w800, color: lys ? LysPalett.sekundar : const Color(0xFFDCE9EC))),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(child: Text(o.varer, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: inter(12.5, weight: FontWeight.w600, color: lys ? LysPalett.sekundar : const Color(0xFFDCE9EC)))),
                ],
              ),
              // `.mk1z`: `border-top` white .1 dark, `--lys-skille` light.
              Container(height: 1, margin: const EdgeInsets.only(top: 10), color: lys ? LysPalett.skille : const Color.fromRGBO(255, 255, 255, .1)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                      key: Key('oh-status-${o.id}'),
                      height: 30,
                      padding: const EdgeInsets.fromLTRB(4, 0, 10, 0),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), color: bg, border: Border.all(color: bd)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: ikBg)),
                            alignment: Alignment.center,
                            child: AeIkon(status.ikon, size: 11, stroke: 3, color: ikC),
                          ),
                          const SizedBox(width: 6),
                          Flexible(child: Text(status.tekst, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: inter(11.5, weight: FontWeight.w800, color: c))),
                        ],
                      ),
                    ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _Igjen(key: Key('oh-igjen-${o.id}'), tekst: OhCopy.bestillIgjen, onTap: onIgjen),
                ],
              ),
            ],
        ),
      ),
    );
  }
}

/// The dark sheet's glass card (`.14 → .05`, white .16, top light .22).
Widget _arkKort({required Widget child, EdgeInsets padding = const EdgeInsets.fromLTRB(14, 12, 14, 14), double r = 22, Clip clip = Clip.none, bool lys = false}) => _glas(
  lys: lys,
  r: r,
  padding: padding,
  clip: clip != Clip.none,
  topp: .22,
  toppY: 1,
  fall: const CssShadow(0, 12, 20, -14, Color.fromRGBO(0, 10, 16, .85)),
  child: child,
);

/// «Ordre · status» (L9862): the mint glow, the status chip and the day, and
/// the five steps on the rail (`ordFyll .9s .15s`, steps `bpFlisInn`).
class _StatusKort extends StatelessWidget {
  const _StatusKort({required this.status, required this.dato, required this.ferdig, required this.avbestilt, required this.steg});
  final List<String> steg;
  final String status;
  final String dato;
  final int ferdig;
  final bool avbestilt;

  @override
  Widget build(BuildContext context) {
    final lys = context.lys;
    return _arkKort(
    lys: lys,
    padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
    clip: Clip.antiAlias,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        const Positioned(
          left: 0,
          right: 0,
          top: -54,
          child: Center(
            child: SizedBox(
              width: 240,
              height: 90,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.all(Radius.elliptical(120, 45)),
                  gradient: RadialGradient(colors: [Color.fromRGBO(92, 224, 184, .32), Color.fromRGBO(92, 224, 184, 0)]),
                ),
              ),
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  Container(
                    height: 26,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      // `.mk8h`: `--lys-mint-dis` / `--lys-mint-tekst` in Lys («Avbestilt», app-only: the glød twins).
                      color: lys ? (avbestilt ? LysPalett.glodDis : LysPalett.mintDis) : avbestilt ? const Color.fromRGBO(242, 109, 61, .18) : const Color.fromRGBO(92, 224, 184, .18),
                      border: Border.all(color: avbestilt ? const Color.fromRGBO(242, 109, 61, .45) : const Color.fromRGBO(92, 224, 184, .45)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: avbestilt ? const Color(0xFFF26D3D) : const Color(0xFF5CE0B8),
                            boxShadow: [BoxShadow(color: avbestilt ? const Color(0xFFF26D3D) : const Color(0xFF5CE0B8), blurRadius: 8 / 2 / .57735)],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(status, style: inter(12, weight: FontWeight.w800, color: lys ? (avbestilt ? LysPalett.glodTekst : LysPalett.mintTekst) : avbestilt ? const Color(0xFFFFB08A) : const Color(0xFF7FF0CB))),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Text(dato, style: inter(12, weight: FontWeight.w700, color: lys ? LysPalett.sekundar : const Color.fromRGBO(255, 255, 255, .66))),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 30 + 6 + 16,
              child: Stack(
                children: [
                  Positioned(
                    left: 2 + 26,
                    right: 2 + 26,
                    top: 13,
                    height: 4,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      // `.mk9l`: the rail white .12 dark, `--lys-dis` light.
                      child: ColoredBox(
                        color: lys ? LysPalett.dis : const Color.fromRGBO(255, 255, 255, .12),
                        child: LfOnce(
                          ms: 1050,
                          builder: (context, t, child) => FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: ((ferdig - 1) / 4).clamp(0.0, 1.0) * const Cubic(.2, .8, .2, 1).transform(kfP(t, 150, 900)),
                            child: child,
                          ),
                          child: const DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.all(Radius.circular(999)),
                              gradient: LinearGradient(colors: [Color(0xFF7FF0CB), Color(0xFF5CE0B8)]),
                              boxShadow: [BoxShadow(color: Color.fromRGBO(92, 224, 184, .6), blurRadius: 10 / 2 / .57735)],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          for (final (i, s) in steg.indexed)
                            HbFlisInn(
                              ms: 450,
                              delayMs: 80 + i * 70.0,
                              child: SizedBox(
                                width: 56,
                                child: Column(
                                  children: [
                                    Container(
                                      width: 30,
                                      height: 30,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: i < ferdig ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFB4F9E2), Color(0xFF5CE0B8)]) : null,
                                        color: i < ferdig ? null : (lys ? LysPalett.dis : const Color(0xFF2A5866)),
                                        border: Border.all(color: const Color(0xFF1B4A57), width: 3),
                                        boxShadow: i < ferdig ? const [BoxShadow(color: Color.fromRGBO(92, 224, 184, .55), blurRadius: 12 / 2 / .57735)] : null,
                                      ),
                                      alignment: Alignment.center,
                                      child: i < ferdig ? const AeIkon(_ikHake, size: 12, stroke: 3.6, color: Color(0xFF0F2B33)) : null,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      s,
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.visible,
                                      // `kOrdreTid` s.c (L24296): `--lys-mint-tekst` / `--lys-sekundar` in Lys.
                                      style: inter(10.5, weight: FontWeight.w800, color: i == 4 && ferdig >= 5 ? (lys ? LysPalett.mintTekst : const Color(0xFF7FF0CB)) : (lys ? LysPalett.sekundar : const Color.fromRGBO(255, 255, 255, .78))),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );
  }
}

/// «Ordre · tall» (L9869): betalt, the points, the status — three glass tiles.
class _Tall extends StatelessWidget {
  const _Tall({required this.fliser});

  /// (number, label, kind 0 betalt / 1 points / 2 status).
  final List<(String, String, int)> fliser;

  static const List<(String, List<Color>, Color, Color, Color)> _slag = [
    ('M3 7h18v10H3z M3 11h18 M7 15h3', [Colors.white, Color(0xFFF2EFE8)], kAeTeal, Colors.white, Color.fromRGBO(255, 255, 255, .3)),
    ('M12 3l2.6 5.3 5.9.9-4.3 4.1 1 5.8L12 16.4 6.8 19.1l1-5.8L3.5 9.2l5.9-.9z', [Color(0xFFFFE08A), Color(0xFFF2C14E), Color(0xFFD49528)], Color(0xFF5E4318), Color(0xFFFFD98A), Color.fromRGBO(242, 193, 78, .45)),
    (_ikHake, [Color(0xFFB4F9E2), Color(0xFF5CE0B8)], Color(0xFF0F2B33), Color(0xFF7FF0CB), Color.fromRGBO(92, 224, 184, .45)),
  ];

  /// `kOrdreTall` tl.tc in Lys (L24297): `--lys-tittel`, `--lys-gull-tekst`, `--lys-mint-tekst`.
  static const List<Color> _tcLys = [LysPalett.tittel, LysPalett.gullTekst, LysPalett.mintTekst];

  @override
  Widget build(BuildContext context) {
    final lys = context.lys;
    return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (i, (n, navn, k)) in fliser.indexed) ...[
        if (i > 0) const SizedBox(width: 6),
        Expanded(
          child: HbFlisInn(
            delayMs: 120 + i * 80.0,
            child: _arkKort(
              lys: lys,
              r: 16,
              clip: Clip.antiAlias,
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 9),
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.topCenter,
                children: [
                  Positioned(
                    top: -28,
                    child: SizedBox(
                      width: 60,
                      height: 40,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: const BorderRadius.all(Radius.elliptical(30, 20)),
                          gradient: RadialGradient(colors: [_slag[k].$5, const Color.fromRGBO(0, 0, 0, 0)]),
                        ),
                      ),
                    ),
                  ),
                  Column(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: CssDecoration(
                          borderRadius: BorderRadius.circular(10),
                          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: _slag[k].$2),
                          boxShadow: const [BoxShadow(color: Color.fromRGBO(0, 10, 16, .7), offset: Offset(0, 4), blurRadius: 8 / 2 / .57735, spreadRadius: -4)],
                        ),
                        alignment: Alignment.center,
                        child: AeIkon(_slag[k].$1, size: 15, stroke: 2.3, color: _slag[k].$3),
                      ),
                      const SizedBox(height: 5),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(n, maxLines: 1, softWrap: false, style: aeTab(inter(16, weight: FontWeight.w800, em: -.02, height: 1, color: lys ? _tcLys[k] : _slag[k].$4))),
                      ),
                      const SizedBox(height: 5),
                      Text(navn, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: inter(10.5, weight: FontWeight.w700, color: lys ? LysPalett.sekundar : const Color.fromRGBO(255, 255, 255, .7))),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ],
  );
  }
}

/// «Ordre · kvittering» (L9872): the receipt key, «Kvittering · N varer fra
/// …», the lines with their count chips, Levering, the dashed rule, Totalt.
class _Kvittering extends StatelessWidget {
  const _Kvittering({required this.o});
  final _Ordre o;

  /// A line under Levering (Avgifter, Tips): no chip, the label aligned with the lines' names.
  Widget _ekstraRad(String label, num kr, bool lys) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: [
            const SizedBox(width: 40),
            Expanded(child: Text(label, style: inter(13.5, weight: FontWeight.w600, color: lys ? LysPalett.sekundar : const Color.fromRGBO(255, 255, 255, .75)))),
            Text(OhCopy.kr(kr), style: aeTab(inter(13.5, weight: FontWeight.w700, color: lys ? LysPalett.sekundar : const Color.fromRGBO(255, 255, 255, .8)))),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final varer = o.sum - o.levering;
    // `.mkdj` card; in Lys the text is `--lys-brod`, names `.mkb` `--lys-tittel`, the rest `--lys-sekundar`.
    final lys = context.lys;
    final brod = lys ? LysPalett.brod : Colors.white;
    return _arkKort(
      lys: lys,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Color(0xFFF2EFE8)]),
                  boxShadow: const [BoxShadow(color: Color.fromRGBO(0, 10, 16, .7), offset: Offset(0, 4), blurRadius: 8 / 2 / .57735, spreadRadius: -4)],
                ),
                alignment: Alignment.center,
                child: const AeIkon('M6 3h12v18l-3-2-3 2-3-2-3 2z M9 8h6 M9 12h6', size: 16, stroke: 2.3, color: kAeTeal),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(OhCopy.kvittering, style: inter(14, weight: FontWeight.w800, color: brod)),
                    Text(OhCopy.antFra(o.linjer.length, o.butikk), maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(11.5, weight: FontWeight.w600, color: lys ? LysPalett.sekundar : const Color.fromRGBO(255, 255, 255, .62))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (final l in o.linjer)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Container(
                    constraints: const BoxConstraints(minWidth: 30),
                    height: 26,
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      // `.mk1q`: `--lys-mint-dis` / `--lys-mint-tekst` in Lys.
                      color: lys ? LysPalett.mintDis : const Color.fromRGBO(92, 224, 184, .16),
                      border: Border.all(color: const Color.fromRGBO(92, 224, 184, .4)),
                    ),
                    child: Text('${((l['quantity'] ?? l['qty'] ?? 1) as num).toInt()}', style: aeTab(inter(12, weight: FontWeight.w800, color: lys ? LysPalett.mintTekst : const Color(0xFF7FF0CB)))),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text('${l['name'] ?? ''}', style: inter(14, weight: FontWeight.w700, height: 1.3, color: lys ? LysPalett.tittel : Colors.white))),
                  const SizedBox(width: 10),
                  Text(OhCopy.kr(((l['unit_price'] ?? 0) as num) * ((l['quantity'] ?? 1) as num)), style: aeTab(inter(14, weight: FontWeight.w800, color: brod))),
                ],
              ),
            ),
          if (o.levering > 0 || o.premieLevering > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      // `.mkdl` (`--lys-dis`, `--lys-kant-farge`) and the scooter `.mku` (`#1E4F5C`) in Lys.
                      color: lys ? LysPalett.dis : const Color.fromRGBO(255, 255, 255, .08),
                      border: Border.all(color: lys ? LysPalett.kantFarge : const Color.fromRGBO(255, 255, 255, .14)),
                    ),
                    child: AeIkon(
                      'M5.5 17.5a2.5 2.5 0 1 0 0-.01 M18.5 17.5a2.5 2.5 0 1 0 0-.01 M8 17.5h7.5 M15.5 17.5 13 9h-3 M13 9l2.5-3h2.5 M5.5 17.5 9 11h5.5',
                      size: 15,
                      stroke: 2.2,
                      color: lys ? const Color(0xFF1E4F5C) : const Color(0xFFDCE9EC),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(o.premieLevering > 0 ? OhCopy.leveringPremie : OhCopy.levering, style: inter(13.5, weight: FontWeight.w600, color: lys ? LysPalett.sekundar : const Color.fromRGBO(255, 255, 255, .75)))),
                  if (o.premieLevering > 0) ...[
                    Text(OhCopy.kr(o.levering + o.premieLevering),
                        key: const Key('oh-levering-strek'),
                        style: aeTab(inter(13.5, weight: FontWeight.w600, color: lys ? LysPalett.dempet : const Color.fromRGBO(255, 255, 255, .5)))
                            .copyWith(decoration: TextDecoration.lineThrough)),
                    const SizedBox(width: 8),
                  ],
                  Text(OhCopy.kr(o.levering), style: aeTab(inter(13.5, weight: FontWeight.w700, color: lys ? LysPalett.sekundar : const Color.fromRGBO(255, 255, 255, .8)))),
                ],
              ),
            ),
          ...() {
            final linjesum = o.linjer.fold<num>(0, (a, l) => a + ((l['unit_price'] ?? 0) as num) * ((l['quantity'] ?? 1) as num));
            final avgift = o.avgift(linjesum);
            return [
              if (avgift >= 0.5) _ekstraRad(KasseCopy.a1_kasse_avgifter, avgift, lys),
              if (o.tips > 0) _ekstraRad(KasseCopy.tips_rad(o.egenButikk), o.tips, lys),
            ];
          }(),
          const SizedBox(height: 12),
          CustomPaint(painter: lys ? _Stiplet(farge: LysPalett.skille) : _Stiplet(), child: const SizedBox(height: 1)),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: Text(OhCopy.totalt, style: inter(14, weight: FontWeight.w800, color: brod))),
              Text(OhCopy.kr(o.sum > varer ? o.sum : varer), style: aeTab(inter(26, weight: FontWeight.w800, em: -.02, color: brod))),
            ],
          ),
        ],
      ),
    );
  }
}

/// `border-top: 1px dashed rgba(255,255,255,.22)` (`.mkdm`: `--lys-skille` in Lys).
class _Stiplet extends CustomPainter {
  _Stiplet({this.farge = const Color.fromRGBO(255, 255, 255, .22)});
  final Color farge;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = farge
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, .5), Offset((x + 3).clamp(0, size.width), .5), p);
    }
  }

  @override
  bool shouldRepaint(_Stiplet old) => old.farge != farge;
}

/// The glass back key of the history and the league.
class OhTilbake extends StatelessWidget {
  const OhTilbake({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    // V1-SW-01: VoiceOver read an empty button (its own node: in the list it
    // merged into the full-width row, so a double-tap hit the row's middle).
    container: true,
    button: true,
    label: BergenCopy.tilbake,
    child: AePress(
    key: const Key('oh-tilbake'),
    onTap: onTap,
    dy: 0,
    scale: .94,
    // `.mk8y` / `.mku`: in Lys `--lys-hvit` with a 1px `--lys-kant-farge` ring and the fjord chevron
    // (the league keeps it: it sits under a fjord scope).
    child: context.lys
        ? const CssBox(
            width: 40,
            height: 40,
            radius: BorderRadius.all(Radius.circular(999)),
            bg: [CssSolid(LysPalett.hvit)],
            shadows: [CssShadow(0, 0, 0, 1, LysPalett.kantFarge)],
            child: Center(child: AeIkon('M15 6l-6 6 6 6', size: 15, stroke: 2.2, color: Color(0xFF1E4F5C))),
          )
        : const CssBox(
      width: 40,
      height: 40,
      radius: BorderRadius.all(Radius.circular(999)),
      bg: [
        CssLinear(180, [Color.fromRGBO(255, 255, 255, .24), Color.fromRGBO(255, 255, 255, .08)]),
      ],
      shadows: [
        CssShadow.inset(0, 1, 0, 0, Color.fromRGBO(255, 255, 255, .38)),
        CssShadow.inset(0, -2, 4, 0, Color.fromRGBO(0, 0, 0, .22)),
        CssShadow(0, 8, 14, -8, Color.fromRGBO(0, 0, 0, .6)),
      ],
      child: Center(child: AeIkon('M15 6l-6 6 6 6', size: 15, stroke: 2.2, color: Color(0xFFF5F3EF))),
    ),
  ),
  );
}

/// Copy for Ordrehistorikk. V1 Step 9 (English sweep): the screen followed Norwegian only; it follows the language now.
abstract final class OhCopy {
  static bool get _en {
    try {
      return resolveSelectedLanguage() == 'en';
    } catch (_) {
      return false;
    }
  }

  static String _t(String no, String en) => _en ? en : no;

  static String get tittel => _t('Ordrehistorikk', 'Order history');
  static String under(int n, int kr) => kr > 0 ? '${antBestillinger(n)} · ${_nf(kr)} ${_t('Ærend Poeng opptjent', 'Ærend Points earned')}' : antBestillinger(n);
  static String get tom => _t('Ingen bestillinger ennå', 'No orders yet');
  static String get tomSub => _t('Når du har bestilt, ligger alt her, klart til å bestilles igjen.', 'Once you have ordered, it all lives here, ready to order again.');
  static String get bestillIgjen => _t('Bestill igjen', 'Order again');
  static String get delKvittering => _t('Del kvittering', 'Share receipt');
  static String get dineFaste => _t('Dine faste', 'Your regulars');
  static String bestillIgjenSum(num kr) => '$bestillIgjen · ${OhCopy.kr(kr)}';
  static String antBestillinger(int n) => _t('$n ${n == 1 ? 'bestilling' : 'bestillinger'}', '$n ${n == 1 ? 'order' : 'orders'}');
  static String antVarer(int n) => _t('$n ${n == 1 ? 'vare' : 'varer'}', '$n ${n == 1 ? 'item' : 'items'}');
  static String antFra(int n, String butikk) => _t('${antVarer(n)} fra $butikk', '${antVarer(n)} from $butikk');
  /// V1-HIS-01: money as the receipt shows it (`KasseCopy.kr`): «150 kr», «149,50 kr»;
  /// no rounding to whole kroner. Snapped to øre first so float noise reads «10 kr», not «10,00 kr».
  static String kr(num n) {
    final ore = (n * 100).round() / 100;
    return ore < 0 ? '-${KasseCopy.kr(-ore)}' : KasseCopy.kr(ore);
  }
  static String kroner(int n) => _t('+$n poeng', '+$n points');
  static String get kronerNavn => _t('Ærend-poeng', 'Ærend points');
  static String get betalt => _t('betalt', 'paid');
  static String get arkLinje => _t('Kvittering og status for bestillingen', 'Receipt and status for the order');
  static String get levert => _t('Levert', 'Delivered');
  static String get avbestilt => _t('Avbestilt', 'Cancelled');
  static String get paaVei => _t('På vei', 'On its way');
  static String get sakLoest => _t('Sak løst', 'Case resolved');
  static String get kvittering => _t('Kvittering', 'Receipt');
  static String get levering => _t('Levering', 'Delivery');
  static String get leveringPremie => _t('Levering · Gratis levering-premie', 'Delivery · Free delivery prize');
  static String get totalt => _t('Totalt', 'Total');
  static List<String> get tid => _en ? const ['Ordered', 'Confirmed', 'Preparing', 'On its way', 'Delivered'] : const ['Bestilt', 'Bekreftet', 'Tilberedes', 'På vei', 'Levert'];
  static List<String> get tidHent => _en ? const ['Ordered', 'Confirmed', 'Preparing', 'Ready', 'Picked up'] : const ['Bestilt', 'Bekreftet', 'Tilberedes', 'Klar', 'Hentet'];
  static List<String> tidFor(bool hent) => hent ? tidHent : tid;
  static String get hentet => _t('Hentet', 'Picked up');
  static String lagtIKurven(int n, String butikk) => _t('$n ${n == 1 ? 'linje' : 'linjer'} fra $butikk lagt i kurven', '$n ${n == 1 ? 'line' : 'lines'} from $butikk added to the basket');

  static const List<String> _mnd = ['Januar', 'Februar', 'Mars', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Desember'];
  static const List<String> _dag = ['mandag', 'tirsdag', 'onsdag', 'torsdag', 'fredag', 'lørdag', 'søndag'];
  static const List<String> _mndKort = ['jan.', 'feb.', 'mars', 'apr.', 'mai', 'juni', 'juli', 'aug.', 'sep.', 'okt.', 'nov.', 'des.'];
  static const List<String> _mndEn = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  static const List<String> _dagEn = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  static const List<String> _mndKortEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  static String maaned(DateTime d) {
    final m = (_en ? _mndEn : _mnd)[d.month - 1];
    return DateTime.now().year == d.year ? m : '$m ${d.year}';
  }

  /// «i dag», «i går», «tirsdag», «forrige tirsdag», «12. sep.» (English: «today», «yesterday», «Tuesday», «last Tuesday», «12 Sep»).
  static String dag(DateTime d) {
    final n = DateTime.now();
    final idag = DateTime(n.year, n.month, n.day);
    final dd = DateTime(d.year, d.month, d.day);
    final diff = idag.difference(dd).inDays;
    if (_en) {
      if (diff <= 0) return 'today';
      if (diff == 1) return 'yesterday';
      if (diff < 7) return _dagEn[d.weekday - 1];
      if (diff < 14) return 'last ${_dagEn[d.weekday - 1]}';
      return '${d.day} ${_mndKortEn[d.month - 1]}';
    }
    if (diff <= 0) return 'i dag';
    if (diff == 1) return 'i går';
    if (diff < 7) return _dag[d.weekday - 1];
    if (diff < 14) return 'forrige ${_dag[d.weekday - 1]}';
    return '${d.day}. ${_mndKort[d.month - 1]}';
  }

  static String _nf(int n) {
    final s = n.abs().toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
      b.write(s[i]);
    }
    return n < 0 ? '-$b' : '$b';
  }
}
