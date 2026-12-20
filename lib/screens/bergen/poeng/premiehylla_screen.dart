import 'package:aerend_customer/screens/common/home/bergen/bergen_copy.dart';
import 'package:aerend_insights/aerend_insights.dart' show Insights;
import 'dart:math' as math;
import '../lopet/lopet_laast_rad.dart';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;

import '../../../data/points/points_app_repo.dart';
import '../../../data/points/points_models.dart';
import '../../../data/points/points_rules.dart';
import '../../../data/points/velger_api.dart';
import '../../../data/points/voucher_api.dart';
import '../../../utils/shared_pref_utill.dart';
import '../../common/auth/launch/lf_css.dart';
import '../../common/auth/launch/lf_motion.dart';
import '../../common/home/bergen/bergen_kit.dart' show bergenSvg;
import '../aegil/aegil_bits.dart';
import '../kit/bergen_kit.dart';
import '../hjem/hjem_harness.dart';
import '../kit/ae_mynt.dart';
import '../meg/a3_services.dart';
import '../meg/meg_ark.dart';
import '../meg/meg_copy_a4.dart';
import '../meg/meg_nav.dart';
import '../meg/meg_nivaa_card.dart' show MegMedal;
import '../meg/meg_sheets.dart';
import 'aegil_velger_screen.dart';
import 'poeng_feil.dart';
import 'premie_ark.dart';
import 'prize_art.dart';
import '../kit/bergen_perf.dart';
import '../kit/laster_skjerm.dart';
import 'package:aerend_customer/screens/bergen/kit/css_decoration.dart';
import '../../../theme/lys/lys_palett.dart';
import '../../../theme/lys/modus_scope.dart';
import '../kit/laster_dra.dart';
import '../../../ui/kit/kfolelse.dart';

/// Premiehylla (`erPremier`, L7556–7707 in `Ærend Kunde Launch.dc.html`,
/// design px): the floating back key and the points pill (the coin turning,
/// `phMynt`), and the rounded teal sheet — the title, the Nivå + «Målet
/// ditt» glass card (the medal with its spinning dashed ring, the goal ring
/// and the striped bar with its spark), «Mine premier» as holo tickets, «Åpent
/// på {nivå}» with the prize grid (each prize floating over its shadow,
/// sunburst and sparks when it can be taken, the coin, «Hent» / «Sett som mål»
/// and the target key), «Låst til {neste}», and the 60-day note.
/// Data: `points/me`, `points/prizes`, `points/claims`.
class PremiehyllaScreen extends StatefulWidget {
  const PremiehyllaScreen({super.key, this.api});

  final PointsAppApi? api;

  @override
  State<PremiehyllaScreen> createState() => _PremiehyllaScreenState();
}

class _PremiehyllaScreenState extends State<PremiehyllaScreen> {
  late final PointsAppApi _api = widget.api ?? A3Services.points();
  PointsBalance? _balance;
  Premiehylla? _shelf;
  List<PrizeClaim> _claims = const [];

  /// `points/rules`: the claim validity and points expiry (Gap Step 3).
  PointsRules? _regler;
  // T3 PTS-D04: Ægil velger's own price (`GET points/velger`, the setting points.velger_points); the card showed the
  // cheapest premie's price instead.
  ({int points, bool available})? _velger;

  /// «Finn en premie» scrolls here (`[data-premiehylla]`).
  final GlobalKey _hyllaKey = GlobalKey();

  /// The «Mine premier» header, scrolled to after a claim.
  final GlobalKey _mineKey = GlobalKey();
  bool _loading = true;

  /// V2-NET-01: neither the balance nor the shelf came back (offline, 5xx) — the page said «0 poeng» and Ægil
  /// velger «UTSOLGT» as if that were true; it now says it could not load and offers «Prøv igjen».
  bool _feilet = false;

  /// Points plan Step 12: open premiekuponger from Ukens led.
  List<PremieVoucher> _kuponger = const [];

  @override
  void initState() {
    super.initState();
    Insights.i.track('points.viewed'); // Insights v1.0 Step 7
    _load();
  }

  Future<void> _load() async {
    final r = await Future.wait<Object?>([a3Try(_api.balance), a3Try(_api.shelf), a3Try(_api.claims), a3Try(A3Services.rules), a3Try(() => VoucherApi().list()), a3Try(() => VelgerApi().pris())]);
    if (!mounted) return;
    setState(() {
      _velger = r[5] as ({int points, bool available})? ?? _velger;
      _kuponger = (r[4] as List<PremieVoucher>?) ?? const [];
      _regler = r[3] as PointsRules? ?? _regler;
      _balance = r[0] as PointsBalance?;
      _shelf = r[1] as Premiehylla?;
      _feilet = _balance == null && _shelf == null;
      // Customer Step 12: a cancelled claim (the points came back) is not a prize of yours any more.
      _claims = kDebugMode && HjemHarness.hyllaTom ? const [] : ((r[2] as List<PrizeClaim>?) ?? const []).where((c) => c.state != 'cancelled').toList();
      _loading = false;
    });
    if (kDebugMode && HjemHarness.hyllaArk == 'vilkaar') {
      HjemHarness.hyllaArk = null;
      PremieArk.vilkaar(context, regler: _regler);
    }
    // Customer Step 12 harness: Ægil velger from the shelf (`hyllaArk: velger`).
    if (kDebugMode && HjemHarness.hyllaArk == 'velger') {
      HjemHarness.hyllaArk = null;
      _openVelger();
    }
    // Customer Step 12 harness: a claim's sheet open (`hyllaClaim`), and its «Angre» pressed (`hyllaAngre`).
    final claimId = kDebugMode ? HjemHarness.hyllaClaim : null;
    if (claimId != null) {
      HjemHarness.hyllaClaim = null;
      final c = _claims.where((c) => c.id == claimId).firstOrNull;
      if (c != null) {
        final byId = {for (final p in _shelf?.prizes ?? const <Prize>[]) p.id: p};
        _visClaim(c, byId[c.prizeId]);
        if (HjemHarness.hyllaAngre) {
          HjemHarness.hyllaAngre = false;
          Future<void>.delayed(const Duration(milliseconds: 1800), () {
            if (mounted) _angreClaim(c);
          });
        }
      }
    }
  }

  int get _points => _balance?.available ?? 0;

  Future<void> _setGoal(Prize p) async {
    if (_shelf?.goal?.prizeId == p.id) {
      showBergenToast(context, A4MegCopy.a4_hylla_er_maal);
      return;
    }
    final g = await _api.setGoal(prizeId: p.id);
    if (!mounted) return;
    if (g != null) {
      showBergenToast(context, A4MegCopy.a4_hylla_satt_maal(p.pointPrice - _points), icon: Icons.flag_rounded);
      _load();
    } else {
      // Customer Step 12: a refused goal (GOAL_PRIZE_NOT_FOUND …) says so.
      showBergenToast(context, A4MegCopy.cus_hylla_maal_feil, icon: Icons.error_outline_rounded);
    }
  }

  Future<void> _hent(Prize p) async {
    if (p.soldOut || !p.inStock) {
      showBergenToast(context, A4MegCopy.a4_hylla_utsolgt_toast(p.name));
      return;
    }
    // Points plan Step 12 (points spec §11.2): a premiekupong that reaches this shelf claims it for 0 points.
    final kupong = _kuponger.where((k) => k.maxShelf >= p.tierBand).firstOrNull;
    if (kupong != null && await _brukKupong(kupong, p)) return;
    if (!p.affordable) {
      await _setGoal(p);
      return;
    }
    final claimed = await PremieArk.krev(context, p: p, poeng: _points, api: _api, gyldigDager: p.validDays ?? _regler?.claimExpiryDays);
    if (claimed == true && mounted) {
      await _load();
      _visMinePremier();
    }
  }

  /// T3 PRM-B06: after a claim the shelf was left scrolled down at the premie, so «Se Mine premier» closed the
  /// celebration onto a screen without Mine premier. Bring the strip with the new claim into view behind it.
  void _visMinePremier() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _mineKey.currentContext;
      if (c != null && c.mounted) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic, alignment: .05);
    });
  }

  /// «Bruk premiekupongen?» — true when the customer chose it (claimed or refused); false lets the normal claim go on.
  Future<bool> _brukKupong(PremieVoucher k, Prize p) async {
    final ja = await showMegArk<bool>(
      context,
      key: const Key('hylla-kupong-ark'),
      title: A4MegCopy.a4_hylla_kupong_tittel,
      subtitle: A4MegCopy.a4_hylla_kupong_linje(p.name, k.shelf ?? ''),
      body: (ctx, _) => const SizedBox.shrink(),
      primary: MegArkButton(key: const Key('hylla-kupong-bruk'), label: A4MegCopy.a4_hylla_kupong_bruk, onTap: () => Navigator.of(context).pop(true)),
      secondary: MegArkButton(label: A4MegCopy.a4_hylla_kupong_ikke, onTap: () => Navigator.of(context).pop(false)),
    );
    if (ja != true || !mounted) return false;
    final feil = await VoucherApi().claim(k.id, p.id);
    if (!mounted) return true;
    if (feil == null) {
      showBergenToast(context, A4MegCopy.a4_hylla_kupong_hentet(p.name), icon: Icons.check_rounded);
      _load();
    } else {
      showBergenToast(context, CusPoengFeil.tekst(feil, ellers: A4MegCopy.cus_meg_oppdrag_feil), icon: Icons.error_outline_rounded);
    }
    return true;
  }

  void _openVelger() => Navigator.of(context).push(BergenRoutes.rute<void>((_) => ModusFjord(child: AegilVelgerScreen(api: _api)))).then((_) => _load());

  /// A claim's ticket, opened: how it is used, the code, how long it lasts.
  void _visClaim(PrizeClaim c, Prize? p) {
    final auto = (c.specType ?? p?.specType) == 'auto' && c.status == 'klar';
    var bruk = prefGetBoolOr(prefPremieBrukNeste, true);
    showMegArk<void>(
      context,
      title: c.prizeName ?? p?.name ?? '',
      subtitle: p?.partnerName ?? 'Ærend',
      body: (ctx, setSheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MegArkRow(title: A4MegCopy.a4_hylla_dette_skjer, sub: auto ? A4MegCopy.a4_hylla_auto_gjelder : PremieArk.hvordan(c.specType ?? p?.specType ?? '')),
          // Points plan Step 4 (`phBong` auto): on by default; off keeps it for later (Kassen can still switch it on).
          if (auto)
            MegArkRow(
              key: const Key('hylla-auto-bruk'),
              title: A4MegCopy.a4_hylla_auto_bruk,
              sub: bruk ? null : A4MegCopy.a4_hylla_auto_bruk_av,
              trailing: Switch.adaptive(
                key: const Key('hylla-auto-bryter'),
                value: bruk,
                // The slip's mint switch (KvBryter), not the platform's accent.
                activeTrackColor: const Color(0xFF2FB893),
                activeThumbColor: Colors.white,
                onChanged: (v) {
                  prefSetBool(prefPremieBrukNeste, v);
                  setSheet(() => bruk = v);
                },
              ),
            ),
          if ((c.voucherCode ?? '').isNotEmpty) MegArkRow(title: A4MegCopy.a4_hylla_kode, sub: c.voucherCode!),
          // Points plan follow-up (points spec §6.2 send): the address to confirm, then «På vei» with tracking.
          if (c.needsAddress) MegArkRow(key: const Key('cus-hylla-adresse-rad'), title: A4MegCopy.a4_hylla_send_adresse, sub: A4MegCopy.a4_hylla_send_adresse_sub),
          if (c.specType == 'send' && c.status == 'paa_vei')
            MegArkRow(key: const Key('cus-hylla-sporing-rad'), title: A4MegCopy.a4_hylla_send_paa_vei, sub: (c.tracking ?? '').isNotEmpty ? A4MegCopy.a4_hylla_send_sporing(c.tracking!) : A4MegCopy.a4_hylla_send_uten_sporing),
          if (c.expiresAt != null) MegArkRow(title: A4MegCopy.a4_hylla_gyldighet, sub: A4MegCopy.a4_hylla_dager_igjen(_dagerIgjen(c))),
          // Customer Step 12 (Points spec §4.3): within 24 h before fulfilment the claim can be undone.
          if (c.cancellable) MegArkRow(key: const Key('cus-hylla-angre-rad'), title: A4MegCopy.cus_hylla_angre, sub: A4MegCopy.cus_hylla_angre_til(_frist(c))),
        ],
      ),
      primary: c.needsAddress
          ? MegArkButton(key: const Key('cus-hylla-adresse-cta'), label: A4MegCopy.a4_hylla_send_bekreft, onTap: () => _adresse(c))
          : (c.specType == 'send' && c.status == 'paa_vei'
              ? MegArkButton(key: const Key('cus-hylla-mottatt-cta'), label: A4MegCopy.a4_hylla_send_mottatt, onTap: () => _mottatt(c))
              : (c.cancellable ? MegArkButton(key: const Key('cus-hylla-angre-cta'), label: A4MegCopy.cus_hylla_angre_cta, rod: true, onTap: () => _angreClaim(c)) : null)),
    );
  }

  /// Points plan follow-up: the customer confirms where the store should send the premie.
  Future<void> _adresse(PrizeClaim c) async {
    final nav = Navigator.of(context);
    final f = [TextEditingController(text: a3Pref(prefUserName)), TextEditingController(), TextEditingController(), TextEditingController(text: 'Bergen')];
    final labels = [A4MegCopy.a4_hylla_send_navn, A4MegCopy.a4_hylla_send_gate, A4MegCopy.a4_hylla_send_postnr, A4MegCopy.a4_hylla_send_sted];
    final ok = await showMegArk<bool>(
      context,
      key: const Key('cus-hylla-adresse-ark'),
      // Four fields: the sheet must ride above the keyboard (T3 PRM-B06: the keyboard covered all of it).
      tastatur: true,
      title: A4MegCopy.a4_hylla_send_adresse,
      subtitle: A4MegCopy.a4_hylla_send_adresse_sub,
      body: (ctx, _) => Column(children: [
        for (var i = 0; i < f.length; i++)
          TextField(key: Key('cus-hylla-adresse-$i'), controller: f[i], decoration: InputDecoration(labelText: labels[i]), keyboardType: i == 2 ? TextInputType.number : TextInputType.text),
      ]),
      primary: MegArkButton(key: const Key('cus-hylla-adresse-lagre'), label: A4MegCopy.a4_hylla_send_bekreft, onTap: () => Navigator.of(context).pop(true)),
    );
    if (ok != true || !mounted) return;
    final feil = await SendPremieApi().confirmAddress(c.id, name: f[0].text.trim(), line: f[1].text.trim(), postcode: f[2].text.trim(), city: f[3].text.trim());
    if (!mounted) return;
    if (feil == null) {
      nav.pop();
      showBergenToast(context, A4MegCopy.a4_hylla_send_bekreftet(c.partnerName ?? ''), icon: Icons.check_rounded);
      _load();
    } else {
      showBergenToast(context, feil == 'ADDRESS_INCOMPLETE' ? A4MegCopy.a4_hylla_send_mangler : CusPoengFeil.tekst(feil, ellers: A4MegCopy.a4_hylla_feil), icon: Icons.error_outline_rounded);
    }
  }

  Future<void> _mottatt(PrizeClaim c) async {
    final nav = Navigator.of(context);
    final feil = await SendPremieApi().received(c.id);
    if (!mounted) return;
    if (feil == null) {
      nav.pop();
      showBergenToast(context, A4MegCopy.a4_hylla_send_kos, icon: Icons.check_rounded);
      _load();
    } else {
      showBergenToast(context, CusPoengFeil.tekst(feil, ellers: A4MegCopy.a4_hylla_feil), icon: Icons.error_outline_rounded);
    }
  }

  /// «til kl 12:57» today, «til kl 13.10. 12:57» another day.
  static String _frist(PrizeClaim c) {
    final d = c.cancelDeadlineAt?.toLocal();
    if (d == null) return '';
    String to(int n) => n.toString().padLeft(2, '0');
    final now = DateTime.now();
    final kl = '${to(d.hour)}:${to(d.minute)}';
    return d.year == now.year && d.month == now.month && d.day == now.day ? kl : '${d.day}.${d.month}. $kl';
  }

  /// `DELETE points/claims/{id}`: the points come back, the shelf reloads;
  /// CLAIM_CANCEL_WINDOW_CLOSED / CLAIM_ALREADY_CANCELLED in words.
  Future<void> _angreClaim(PrizeClaim c) async {
    final nav = Navigator.of(context);
    final r = await _api.cancelClaim(c.id);
    if (!mounted) return;
    if (r.claim == null) {
      showBergenToast(context, CusPoengFeil.tekst(r.error, ellers: A4MegCopy.cus_hylla_angre_feil), icon: Icons.error_outline_rounded);
      return;
    }
    nav.pop();
    showBergenToast(context, A4MegCopy.cus_hylla_angret(c.pointsSpent), icon: Icons.undo_rounded);
    _load();
  }

  static int _dagerIgjen(PrizeClaim c) => c.expiresAt == null ? 60 : math.max(0, c.expiresAt!.difference(DateTime.now()).inHours ~/ 24);

  @override
  Widget build(BuildContext context) => BergenSkjermLaster(aktiv: _loading, navn: 'Ærend', child: _bygg(context));

  Widget _bygg(BuildContext context) {
    return Scaffold(
      backgroundColor: context.aeM(const Color(0xFF173E48), LysPalett.ull),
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
                  // `.mk3`: the page, `--lys-ull` in Lys.
                  Positioned.fill(
                    child: CssBox(
                      bg: context.aeM(const [
                        CssRadial([Color.fromRGBO(255, 255, 255, .22), Color.fromRGBO(255, 255, 255, 0)], stops: [0, .6], rx: .8, ry: .5, cx: .14, cy: 0),
                        CssLinear(180, [Color(0xFF2A6272), Color(0xFF1E4F5C), Color(0xFF173E48)], [0, .42, 1]),
                      ], const [CssSolid(LysPalett.ull)]),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: top + 66,
                    bottom: 0,
                    child: CssBox(
                      radius: const BorderRadius.vertical(top: Radius.circular(28)),
                      clip: true,
                      // `.mk8b`: the sheet, `--lys-ull` + `--lys-arkskygge` in Lys.
                      bg: context.aeM(const [
                        CssRadial([Color.fromRGBO(255, 255, 255, .22), Color.fromRGBO(255, 255, 255, 0)], stops: [0, .6], rx: .8, ry: .5, cx: .14, cy: 0),
                        CssLinear(180, [Color(0xFF27596A), Color(0xFF1E4F5C), Color(0xFF173E48)], [0, .48, 1]),
                      ], const [CssSolid(LysPalett.ull)]),
                      shadows: context.aeM(const [
                        CssShadow.inset(0, 1.5, 0, 0, Color.fromRGBO(255, 255, 255, .4)),
                        CssShadow.inset(0, 0, 0, 1, Color.fromRGBO(255, 255, 255, .12)),
                        CssShadow(0, -24, 50, -18, Color.fromRGBO(4, 18, 26, .8)),
                      ], LysPalett.arkskygge),
                      child: _loading
                          ? const Center(child: CircularProgressIndicator(color: BergenTokens.mint))
                          : _feilet
                          ? _feil(context)
                          : _body(),
                    ),
                  ),
                  // The nav pill stays fjord in both modes.
                  const Positioned(left: 0, right: 0, bottom: 0, child: BergenModusScope.fjord(child: MegNav())),
                  Positioned(
                    left: 16,
                    right: 16,
                    top: top + 12,
                    child: Row(
                      children: [
                        HyllaTilbake(onTap: () => Navigator.of(context).maybePop()),
                        const Spacer(),
                        if (!_feilet) HyllaPoengPille(poeng: _points),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// V2-NET-01: the shelf could not be read — said as Butikken's «Fikk ikke hentet butikken» (V1-NET-02).
  Widget _feil(BuildContext context) => Center(
    key: const Key('v2_hylla_feil'),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 120),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            A4MegCopy.v2_hylla_feil_title,
            textAlign: TextAlign.center,
            style: jakarta(19, em: -.02, height: 1.15, color: context.aeM(Colors.white, LysPalett.tittel)),
          ),
          const SizedBox(height: 6),
          Text(
            A4MegCopy.v2_hylla_feil_text,
            textAlign: TextAlign.center,
            style: inter(13, weight: FontWeight.w600, height: 1.45, color: context.aeM(const Color.fromRGBO(255, 255, 255, .7), LysPalett.sekundar)),
          ),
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
              key: const Key('v2_hylla_feil_cta'),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                // The shelf's own mint (the goal chip on a prize card): A6F8DD → 3CC79F on a 23946F ledge.
                gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFA6F8DD), Color(0xFF3CC79F)]),
                boxShadow: const [BoxShadow(color: Color(0xFF23946F), offset: Offset(0, 3))],
              ),
              child: Text(A4MegCopy.v2_hylla_feil_cta, style: jakarta(13.5, color: const Color(0xFF0F2A33))),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _body() {
    final b = _balance;
    final shelf = _shelf;
    final goal = shelf?.goal;
    final prizes = shelf?.prizes ?? const <Prize>[];
    final previews = shelf?.previews ?? const <PrizePreview>[];
    final locked = (shelf?.locked.isNotEmpty ?? false) ? shelf!.locked : previews;
    final klare = prizes.where((p) => p.inStock && p.affordable && p.blockedReason != 'PREMIE_LIMIT').length;
    final byId = {for (final p in prizes) p.id: p};
    final cheapest = prizes.where((p) => p.inStock).map((p) => p.pointPrice).fold<int?>(null, (a, v) => a == null || v < a ? v : a);
    final aktive = _claims.where((c) => c.status == 'klar' || c.status == 'paa_vei').length;

    return BergenDraLaster(
             // V3-P6: the design's pull (`scrollLaster`) here too.
             onRefresh: _load,
             aktiv: KFolelse.dra,
             child: ListView(
               physics: KFolelse.dra ? BergenDraLaster.physics : null,
        key: const Key('hylla-list'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 132),
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              // The two glows (`top:70px;right:-70px` gold, `top:520px;left:-80px` mint).
              const Positioned(right: -86, top: 54, width: 250, height: 250, child: _Glod(Color.fromRGBO(242, 193, 78, .24))),
              const Positioned(left: -96, top: 504, width: 260, height: 260, child: _Glod(Color.fromRGBO(92, 224, 184, .14))),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(A4MegCopy.a4_hylla_title, style: jakarta(27, em: -.035, height: 1.05, color: context.aeM(Colors.white, LysPalett.tittel))),
                        const SizedBox(height: 4),
                        Text(
                          A4MegCopy.a4_hylla_sub,
                          style: inter(12, weight: FontWeight.w700, color: context.aeM(const Color.fromRGBO(255, 255, 255, .72), LysPalett.sekundar)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  // Fjordløpet v1.3 plan Step 7 (spec §8): the locked row — results only, never opens the game.
                  const LopetLaastRad(),
                  if (b != null)
                    _KortInn(
                      child: _NivaaMaal(
                        balance: b,
                        goal: goal,
                        onNivaa: () => MegSheets.nivaa(context, b, opens: previews),
                      ),
                    ),
                  if (_claims.isNotEmpty) ...[
                    Padding(
                      key: _mineKey,
                      padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
                      child: Row(
                        children: [
                          Text(A4MegCopy.a4_hylla_mine, style: jakarta(16, em: -.02, color: context.aeM(Colors.white, LysPalett.tittel))),
                          const SizedBox(width: 8),
                          _Mint(A4MegCopy.a4_hylla_aktive(aktive)),
                        ],
                      ),
                    ),
                    // The tickets run edge to edge (`margin: 0 -16px`) and the row
                    // is as tall as its tallest ticket.
                    OverflowBox(
                      minWidth: 390,
                      maxWidth: 390,
                      fit: OverflowBoxFit.deferToChild,
                      child: SingleChildScrollView(
                        key: const Key('hylla-mine'),
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final (i, c) in _claims.indexed) ...[
                              if (i > 0) const SizedBox(width: 10),
                              _Billett(key: Key('cus-hylla-claim-${c.id}'), claim: c, prize: byId[c.prizeId], dager: _dagerIgjen(c), onTap: () => _visClaim(c, byId[c.prizeId])),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                  // New Bergen L7759–7784: «Mine premier · Ingen ennå» and the
                  // empty shelf when nothing has been claimed yet.
                  if (_claims.isEmpty && b != null) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
                      child: Row(
                        children: [
                          Text(A4MegCopy.a4_hylla_mine, style: jakarta(16, em: -.02, color: context.aeM(Colors.white, LysPalett.tittel))),
                          const SizedBox(width: 8),
                          // `.mk8g`.
                          Container(
                            padding: const EdgeInsets.fromLTRB(8, 2.5, 8, 2.5),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: context.aeM(const Color.fromRGBO(255, 255, 255, .08), LysPalett.hvit),
                              border: Border.all(color: context.aeM(const Color.fromRGBO(255, 255, 255, .2), LysPalett.kantFarge)),
                            ),
                            child: Text(A4MegCopy.a4_hylla_ingen_enna, style: inter(10, weight: FontWeight.w800, color: context.aeM(const Color.fromRGBO(255, 255, 255, .75), LysPalett.sekundar))),
                          ),
                        ],
                      ),
                    ),
                    _MineTom(
                      poeng: b.available,
                      klare: klare,
                      onFinn: () {
                        final c = _hyllaKey.currentContext;
                        if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 600), curve: const Cubic(.3, 1, .4, 1), alignment: .02);
                      },
                    ),
                  ],
                  if (b != null) ...[
                    Padding(
                      key: _hyllaKey,
                      padding: const EdgeInsets.fromLTRB(2, 18, 2, 2),
                      child: Row(
                        children: [
                          _LitenMedalje(navn: b.tierName),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(A4MegCopy.a4_hylla_aapent(b.tierName), maxLines: 1, overflow: TextOverflow.ellipsis, style: jakarta(16, em: -.02, color: context.aeM(Colors.white, LysPalett.tittel))),
                          ),
                          const SizedBox(width: 8),
                          _KlarePille(key: const Key('hylla-klare'), tekst: A4MegCopy.a4_hylla_klare(klare)),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 4, 2, 4),
                      // `.mk8o`.
                      child: Text(A4MegCopy.a4_hylla_intro_l, style: inter(11.5, height: 1.45, color: context.aeM(const Color.fromRGBO(255, 255, 255, .68), LysPalett.sekundar))),
                    ),
                  ],
                  _Rutenett(
                    children: [
                      for (final (i, p) in prizes.indexed)
                        _PremieKort(
                          key: Key('hylla-premie-${p.id}'),
                          i: i,
                          navn: p.name,
                          merke: p.partnerName,
                          linje: p.line,
                          pris: p.pointPrice,
                          art: _Art(
                            art: PrizeArt.of(slug: p.slug, name: p.name),
                          ),
                          poeng: _points,
                          ute: !p.inStock,
                          hentetMnd: p.blockedReason == 'PREMIE_LIMIT',
                          medKupong: _kuponger.any((k) => k.maxShelf >= p.tierBand),
                          erMaal: goal?.prizeId == p.id,
                          onHent: () => _hent(p),
                          onMaal: () => _setGoal(p),
                        ),
                      _PremieKort(
                        key: const Key('hylla-velger'),
                        i: prizes.length,
                        navn: A4MegCopy.a4_hylla_velger,
                        linje: A4MegCopy.a4_hylla_velger_linje_l,
                        pris: _velger?.points ?? cheapest ?? 0,
                        art: const _VelgerArt(),
                        poeng: _points,
                        ute: _velger == null ? cheapest == null : !_velger!.available,
                        erMaal: false,
                        velger: true,
                        onHent: _openVelger,
                        onMaal: _openVelger,
                      ),
                    ],
                  ),
                  if (locked.isNotEmpty && b != null) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 24, 2, 2),
                      child: Row(
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            // `.mk8t` / `.mku`: `--lys-hvit`, a `--lys-kant-farge` ring, the fjord lock in Lys.
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: context.aeM(const Color.fromRGBO(255, 255, 255, .1), LysPalett.hvit),
                              border: Border.all(color: context.aeM(const Color.fromRGBO(255, 255, 255, .2), LysPalett.kantFarge)),
                            ),
                            alignment: Alignment.center,
                            child: AeIkon(_las, size: 11, stroke: 2.4, color: context.aeM(Colors.white, LysPalett.fjord)),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(A4MegCopy.a4_hylla_laast(locked.first.tierName), style: jakarta(16, em: -.02, color: context.aeM(Colors.white, LysPalett.tittel)))),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 4, 2, 10),
                      child: Text(A4MegCopy.a4_hylla_laast_sub(locked.first.tierName), style: inter(11.5, height: 1.45, color: context.aeM(const Color.fromRGBO(255, 255, 255, .68), LysPalett.sekundar))),
                    ),
                    for (final (i, p) in locked.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 9),
                        child: _KortInn(
                          delay: i * 45.0,
                          child: _Laast(
                            key: Key('hylla-laast-${p.id}'),
                            preview: p,
                            onTap: () => MegSheets.nivaa(context, b, opens: previews),
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 9),
                  _Vilkaar(onTap: () => PremieArk.vilkaar(context, regler: _regler)),
                ],
              ),
            ],
          ),
        ],
             ),
           );
  }
}

const String _las = 'M7 11h10a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2v-6a2 2 0 0 1 2-2zM8 11V7a4 4 0 0 1 8 0v4';

/// The glass of the hylla cards (`linear-gradient(165deg,rgba(255,255,255,.19),
/// .08 40%, .04)`, a 1 px .22 border).
const List<CssBg> _glass = [
  CssLinear(165, [Color.fromRGBO(255, 255, 255, .19), Color.fromRGBO(255, 255, 255, .08), Color.fromRGBO(255, 255, 255, .04)], [0, .4, 1]),
];
const List<CssShadow> _glassSh = [
  CssShadow.inset(0, 1.5, 0, 0, Color.fromRGBO(255, 255, 255, .36)),
  CssShadow.inset(0, -1, 0, 0, Color.fromRGBO(255, 255, 255, .06)),
  CssShadow(0, 2, 0, 0, Color.fromRGBO(8, 30, 38, .5)),
  CssShadow(0, 20, 30, -18, Color.fromRGBO(2, 12, 18, .95)),
];

/// Lys: the hylla cards (`.mk8c` / `.mk8i` / `.mk8u` / `.mk8x`): `--lys-hvit`, a
/// `--lys-kant-farge` border and the card shadow.
const List<CssBg> _kortLys = [CssSolid(LysPalett.hvit)];

/// Lys: the raised light key (`kn.bg` / `maalBg`, L23750–23753): white → `#EEF6F9`.
const List<CssBg> _knappLys = [CssLinear(180, [Color(0xFFFFFFFF), Color(0xFFEEF6F9)])];

class _Glod extends StatelessWidget {
  const _Glod(this.c);
  final Color c;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [c, c.withValues(alpha: 0)], stops: const [0, .68]),
      ),
    ),
  );
}

/// `kortInn .5s cubic-bezier(.3,1.15,.5,1)` — translateY(140px) scale(.86) →
/// none.
class _KortInn extends StatelessWidget {
  const _KortInn({required this.child, this.delay = 0});
  final Widget child;
  final double delay;

  @override
  Widget build(BuildContext context) => LfOnce(
    ms: 500 + delay,
    child: child,
    builder: (context, t, child) {
      final e = const Cubic(.3, 1.15, .5, 1).transform(kfP(t, delay, 500));
      if (e >= 1) return child!;
      return Opacity(
        opacity: e.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 140 * (1 - e)),
          child: Transform.scale(scale: .86 + .14 * e, child: child),
        ),
      );
    },
  );
}

/// The floating back key (`aeKnSvev 3.4s -2.3s`, white, the teal chevron).
class HyllaTilbake extends StatelessWidget {
  const HyllaTilbake({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(container: true, button: true, label: BergenCopy.tilbake, child: GestureDetector(
    key: const Key('hylla-tilbake'),
    onTap: onTap,
    child: RepaintBoundary(
      child: LfLoop(
        builder: (context, t, _) {
          final p = ((t + 1100) / 3400) % 1.0;
          final y = kf(p, const [0, .5, 1], const [0, -5, 0], cssEaseInOut);
          final sx = kf(p, const [0, .5, 1], const [1, .82, 1], cssEaseInOut);
          final o = kf(p, const [0, .5, 1], const [1, .6, 1], cssEaseInOut);
          return SizedBox(
            width: 40,
            height: 58,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 4,
                  right: 4,
                  top: 41 + 5 * (1 - (sx - .82) / .18),
                  height: 15,
                  child: Opacity(
                    opacity: o,
                    child: Transform.scale(
                      scaleX: sx,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.all(Radius.elliptical(16, 7.5)),
                          gradient: RadialGradient(colors: [Color.fromRGBO(8, 26, 32, .5), Color.fromRGBO(0, 0, 0, 0)], stops: [0, .72]),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: y,
                  child: const CssBox(
                    width: 40,
                    height: 40,
                    radius: BorderRadius.all(Radius.circular(999)),
                    bg: [
                      CssLinear(180, [Colors.white, Color(0xFFE9EEED)]),
                    ],
                    shadows: [CssShadow.inset(0, -3, 6, 0, Color.fromRGBO(30, 79, 92, .14))],
                    child: Center(child: AeIkon('M15 6l-6 6 6 6', size: 15, stroke: 2.6, color: Color(0xFF1B4A57))),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  ));
}

/// The points pill (`data-phpoeng`): the gold coin turning every 4 s, the
/// balance.
class HyllaPoengPille extends StatelessWidget {
  const HyllaPoengPille({super.key, required this.poeng});
  final int poeng;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(999),
    child: BackdropFilter(
      enabled: BergenPerf.blurOn(context, secondary: true),
      filter: BergenPerf.blur(context, 7, 7),
      child: CssBox(
        key: const Key('hylla-poeng'),
        radius: BorderRadius.circular(999),
        // `.mk8a`: `--lys-dis-ull`, no shadow in Lys.
        bg: context.aeM(const [CssSolid(Color.fromRGBO(15, 42, 51, .55))], const [CssSolid(LysPalett.disUll)]),
        shadows: context.aeM(const [CssShadow.inset(0, 1.5, 0, 0, Color.fromRGBO(255, 255, 255, .3)), CssShadow(0, 0, 0, 1, Color.fromRGBO(255, 255, 255, .28))], const <CssShadow>[]),
        padding: const EdgeInsets.fromLTRB(6, 5, 14, 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _Mynt(size: 26, periodMs: 4000, dollar: true),
            const SizedBox(width: 7),
            Text(A4MegCopy.a4_hylla_poeng_tx(poeng), style: aeTab(jakarta(14, em: -.02, color: context.aeM(Colors.white, LysPalett.tittel)))),
          ],
        ),
      ),
    ),
  );
}

/// The gold coin (`phMynt`): the shared [AeMynt] (Design 21 Nov Step 1, A6) with its own flip clock; the pill's
/// `dollar` variant keeps its $ icon and the soft halo.
class _Mynt extends StatelessWidget {
  const _Mynt({required this.size, required this.periodMs, this.delayMs = 0, this.dollar = false});
  final double size;
  final double periodMs;
  final double delayMs;
  final bool dollar;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AeMynt(
      size: size,
      periodMs: periodMs,
      delayMs: delayMs,
      glow: dollar,
      child: dollar ? const AeIkon('M12 4v16M8 8.5h6a3 3 0 0 1 0 6H10a3 3 0 0 0 0 6h7', size: 13, stroke: 2.6, color: AeMynt.ink) : null,
    ),
  );
}

/// The Nivå row and «Målet ditt» (L7577–7613).
class _NivaaMaal extends StatelessWidget {
  const _NivaaMaal({required this.balance, required this.goal, required this.onNivaa});

  final PointsBalance balance;
  final PointGoal? goal;
  final VoidCallback onNivaa;

  @override
  Widget build(BuildContext context) {
    final b = balance;
    final g = goal;
    final pct = g == null ? 0 : g.percent.clamp(0, 100);
    return CssBox(
      key: const Key('hylla-nivaa'),
      radius: BorderRadius.circular(24),
      // `.mk8c`.
      bg: context.aeM(_glass, _kortLys),
      shadows: context.aeM(_glassSh, LysPalett.kortskygge),
      border: Border.all(color: context.aeM(const Color.fromRGBO(255, 255, 255, .22), LysPalett.kantFarge)),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AePress(
            onTap: onNivaa,
            dy: 0,
            scale: .98,
            child: Row(
              children: [
                SizedBox(
                  width: 46,
                  height: 46,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // `inset:-5px; 1.5px dashed rgba(242,193,78,.55); medSnurr 16s`.
                      Positioned(
                        left: -5,
                        top: -5,
                        right: -5,
                        bottom: -5,
                        child: RepaintBoundary(
                          child: LfLoop(
                            builder: (context, t, _) => Transform.rotate(
                              angle: (t / 16000) * 2 * math.pi,
                              child: CustomPaint(painter: _Stiplet(const Color.fromRGBO(242, 193, 78, .55), 1.5)),
                            ),
                          ),
                        ),
                      ),
                      _Glod2(child: MegMedal(name: b.tierName, size: 46, animate: false)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        A4MegCopy.a4_hylla_nivaa_kicker,
                        // `.mk2m`.
                        style: inter(9.5, weight: FontWeight.w800, em: .14, color: context.aeM(const Color.fromRGBO(255, 255, 255, .6), LysPalett.dempet)),
                      ),
                      Text(A4MegCopy.nivaaVis(b.tierName), style: jakarta(17, em: -.02, height: 1.15, color: context.aeM(Colors.white, LysPalett.tittel))),
                      const SizedBox(height: 1),
                      Text(
                        b.nextTierName == null || b.pointsToNextTier == null ? A4MegCopy.a4_meg_hoyeste : A4MegCopy.a4_meg_til_neste(b.pointsToNextTier!, b.nextTierName!),
                        style: aeTab(inter(11.5, color: context.aeM(const Color.fromRGBO(255, 255, 255, .7), LysPalett.sekundar))),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 30,
                  height: 30,
                  // `.mk8d` / `.mku`: `--lys-dis`, no ring, the fjord chevron in Lys.
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: context.aeM(const Color.fromRGBO(255, 255, 255, .1), LysPalett.dis),
                    border: Border.all(color: context.aeM(const Color.fromRGBO(255, 255, 255, .18), const Color(0x00E7F5FA))),
                  ),
                  alignment: Alignment.center,
                  child: AeIkon('M9 6l6 6-6 6', size: 12, stroke: 2.6, color: context.aeM(Colors.white, LysPalett.fjord)),
                ),
              ],
            ),
          ),
          // `.mk8e`.
          Container(height: 1, margin: const EdgeInsets.symmetric(vertical: 13), color: context.aeM(const Color.fromRGBO(255, 255, 255, .1), LysPalett.dis)),
          Row(
            children: [
              SizedBox(
                key: const Key('hylla-maal'),
                width: 64,
                height: 64,
                child: AeTw(
                  v: pct / 100,
                  ms: 1000,
                  curve: const Cubic(.3, 1.1, .5, 1),
                  builder: (f) => CustomPaint(
                    painter: _Ring(f.clamp(0.0, 1.0)),
                    child: Center(child: Text('$pct%', style: aeTab(jakarta(14, color: context.aeM(Colors.white, LysPalett.tittel))))),
                  ),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      A4MegCopy.a4_hylla_maalet_ditt,
                      style: inter(9.5, weight: FontWeight.w800, em: .14, color: context.aeM(const Color.fromRGBO(255, 255, 255, .6), LysPalett.dempet)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      g == null ? A4MegCopy.a4_hylla_sett_maal : (g.reached ? A4MegCopy.a4_hylla_klar(g.label) : A4MegCopy.a4_hylla_til(g.remaining, g.label)),
                      style: inter(13.5, weight: FontWeight.w800, height: 1.3, color: context.aeM(Colors.white, LysPalett.tittel)),
                    ),
                    const SizedBox(height: 8),
                    _Stripebar(pct: pct / 100),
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

/// `medGlod 3.2s` — the medal's pulsing gold glow.
class _Glod2 extends StatelessWidget {
  const _Glod2({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: LfLoop(
      child: child,
      builder: (context, t, child) {
        final p = (t / 3200) % 1.0;
        final spread = kf(p, const [0, .5, 1], const [0, 9, 0], cssEaseInOut);
        final a1 = kf(p, const [0, .5, 1], const [.55, 0, .55], cssEaseInOut);
        final blur = kf(p, const [0, .5, 1], const [18, 30, 18], cssEaseInOut);
        final a2 = kf(p, const [0, .5, 1], const [.35, .7, .35], cssEaseInOut);
        return DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: Color.fromRGBO(242, 193, 78, a1), spreadRadius: spread),
              BoxShadow(color: Color.fromRGBO(242, 193, 78, a2), blurRadius: blur / 2),
            ],
          ),
          child: child,
        );
      },
    ),
  );
}

class _Stiplet extends CustomPainter {
  _Stiplet(this.c, this.w);
  final Color c;
  final double w;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2 - w / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..color = c;
    const n = 26;
    for (var i = 0; i < n; i++) {
      final a0 = i / n * 2 * math.pi;
      canvas.drawArc(Rect.fromCircle(center: size.center(Offset.zero), radius: r), a0, math.pi / n, false, paint);
    }
  }

  @override
  bool shouldRepaint(_Stiplet old) => false;
}

/// The goal ring (r 26, stroke 7, the track `rgba(0,0,0,.3)`, the arc
/// `#F7D57E → #F26D3D`, round caps, from 12 o'clock).
class _Ring extends CustomPainter {
  _Ring(this.f);
  final double f;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: c, radius: 26);
    canvas.drawCircle(
      c,
      26,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..color = const Color.fromRGBO(0, 0, 0, .3),
    );
    if (f <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * f,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF7D57E), Color(0xFFF26D3D)]).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_Ring old) => old.f != f;
}

/// The striped goal bar (`phStripe .9s`) with the spark at its end
/// (`phGnist 1.8s`).
class _Stripebar extends StatelessWidget {
  const _Stripebar({required this.pct});
  final double pct;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 9,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: Container(
            // `.mk8f`.
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), color: context.aeM(const Color.fromRGBO(0, 0, 0, .3), LysPalett.dis)),
          ),
        ),
        LayoutBuilder(
          builder: (context, box) => AeTw(
            v: pct.clamp(0.0, 1.0),
            ms: 800,
            curve: const Cubic(.3, 1.1, .5, 1),
            builder: (f) => SizedBox(
              width: box.maxWidth * f,
              height: 9,
              child: f <= 0
                  ? null
                  : Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: RepaintBoundary(
                              child: LfLoop(builder: (context, t, _) => CustomPaint(painter: _Striper((t / 900) % 1.0))),
                            ),
                          ),
                        ),
                        Positioned(right: -6, top: -2.5, child: const _Gnist(size: 14, periodMs: 1800)),
                      ],
                    ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Striper extends CustomPainter {
  _Striper(this.p);
  final double p;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(r, Paint()..shader = const LinearGradient(colors: [Color(0xFFF2C14E), Color(0xFFF26D3D)]).createShader(r));
    // 135° stripes, 14 px period, white .28, moving 14 px per cycle.
    final paint = Paint()..color = const Color.fromRGBO(255, 255, 255, .28);
    canvas.save();
    canvas.clipRect(r);
    for (double x = -size.height - 14 + p * 14; x < size.width + 14; x += 14) {
      final path = Path()
        ..moveTo(x, size.height)
        ..lineTo(x + 3.5, size.height)
        ..lineTo(x + 3.5 + size.height, 0)
        ..lineTo(x + size.height, 0)
        ..close();
      final p2 = Path()
        ..moveTo(x + 7, size.height)
        ..lineTo(x + 10.5, size.height)
        ..lineTo(x + 10.5 + size.height, 0)
        ..lineTo(x + 7 + size.height, 0)
        ..close();
      canvas.drawPath(path, paint);
      canvas.drawPath(p2, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Striper old) => old.p != p;
}

/// The four-point spark (`clip-path` star, `#FFF3C9`; `phGnist`: scale .3 → 1,
/// rotate 45°, fading in and out).
class _Gnist extends StatelessWidget {
  const _Gnist({required this.size, required this.periodMs, this.delayMs = 0});
  final double size;
  final double periodMs;
  final double delayMs;

  static final Path _stjerne = Path()
    ..moveTo(.5, 0)
    ..lineTo(.62, .38)
    ..lineTo(1, .5)
    ..lineTo(.62, .62)
    ..lineTo(.5, 1)
    ..lineTo(.38, .62)
    ..lineTo(0, .5)
    ..lineTo(.38, .38)
    ..close();

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: LfLoop(
      builder: (context, t, _) {
        final p = ((t - delayMs) / periodMs) % 1.0;
        final s = kf(p, const [0, .5, 1], const [.3, 1, .3], cssEaseInOut);
        final r = kf(p, const [0, .5, 1], const [0, 45, 0], cssEaseInOut);
        final o = kf(p, const [0, .5, 1], const [0, 1, 0], cssEaseInOut);
        return Opacity(
          opacity: o,
          child: Transform.rotate(
            angle: rad(r),
            child: Transform.scale(
              scale: s,
              child: CustomPaint(size: Size.square(size), painter: _PathPainter(_stjerne, const Color(0xFFFFF3C9))),
            ),
          ),
        );
      },
    ),
  );
}

class _PathPainter extends CustomPainter {
  _PathPainter(this.unit, this.c);
  final Path unit;
  final Color c;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width, size.height);
    canvas.drawPath(unit, Paint()..color = c);
  }

  @override
  bool shouldRepaint(_PathPainter old) => false;
}

class _Mint extends StatelessWidget {
  const _Mint(this.t);
  final String t;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(999),
      // `.mk8h`.
      color: context.aeM(const Color.fromRGBO(92, 224, 184, .18), LysPalett.mintDis),
      border: Border.all(color: const Color.fromRGBO(92, 224, 184, .4)),
    ),
    child: Text(
      t,
      style: aeTab(inter(10, weight: FontWeight.w800, color: context.aeM(const Color(0xFF7FF0CB), LysPalett.mintTekst))),
    ),
  );
}

class _KlarePille extends StatelessWidget {
  const _KlarePille({super.key, required this.tekst});
  final String tekst;

  @override
  Widget build(BuildContext context) => CssBox(
    radius: BorderRadius.circular(999),
    // `.mk8n`.
    bg: context.aeM(const [CssSolid(Color.fromRGBO(92, 224, 184, .14))], const [CssSolid(LysPalett.mintDis)]),
    shadows: context.aeM(const [CssShadow.inset(0, 0, 0, 1, Color.fromRGBO(92, 224, 184, .4))], const <CssShadow>[]),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const AePulsDot(),
        const SizedBox(width: 6),
        Text(
          tekst,
          style: aeTab(inter(10.5, weight: FontWeight.w800, color: context.aeM(const Color(0xFF7FF0CB), LysPalett.mintTekst))),
        ),
      ],
    ),
  );
}

/// The 24 px medal beside «Åpent på …».
class _LitenMedalje extends StatelessWidget {
  const _LitenMedalje({required this.navn});
  final String navn;

  @override
  Widget build(BuildContext context) => AeMedalje(name: navn, size: 24);
}

/// A claim (`minePremier`): the holo sweep, the art, the merchant, the chip,
/// the name and how it is used, then — under a dashed line — the days left
/// with their bar and «Detaljer».
class _Billett extends StatelessWidget {
  const _Billett({super.key, required this.claim, required this.prize, required this.dager, required this.onTap});

  final PrizeClaim claim;
  final Prize? prize;
  final int dager;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = claim;
    // Lys: the design keeps «Brukt» white on white (`mineVis` R.Brukt, no `__aeM`); the grey chips take
    // `--lys-dis` / `--lys-sekundar` like the `.mk8w` krav chip.
    final lys = context.lys;
    // Points plan Step 3 (points spec §6.3): Klar, På vei, Brukt, Utløpt, Angret, Gitt, Feilet — from the claim's status.
    final graa = (lys ? LysPalett.dis : const Color.fromRGBO(255, 255, 255, .2), lys ? LysPalett.sekundar : Colors.white);
    final (chip, chipBg, chipC) = switch (c.status) {
      'klar' => (A4MegCopy.a4_hylla_chip_klar, const Color(0xFF5CE0B8), const Color(0xFF0F2A33)),
      'paa_vei' => (A4MegCopy.a4_hylla_chip_paavei, const Color(0xFFF7D57E), const Color(0xFF3A2708)),
      'brukt' => (A4MegCopy.a4_hylla_chip_brukt, graa.$1, graa.$2),
      'angret' => (A4MegCopy.a4_hylla_chip_angret, graa.$1, graa.$2),
      'gitt' => (A4MegCopy.a4_hylla_chip_gitt, graa.$1, graa.$2),
      'feilet' => (A4MegCopy.a4_hylla_chip_feilet, graa.$1, graa.$2),
      _ => (A4MegCopy.a4_hylla_chip_utlopt, graa.$1, graa.$2),
    };
    final brukt = !{'klar', 'paa_vei'}.contains(c.status);
    final art = PrizeArt.of(slug: prize?.slug, name: c.prizeName ?? prize?.name ?? '');
    return AePress(
      onTap: onTap,
      dy: 0,
      scale: .97,
      child: Opacity(
        opacity: brukt ? .55 : 1,
        child: CssBox(
          width: 252,
          radius: BorderRadius.circular(20),
          clip: true,
          // `.mk8i`.
          bg: lys ? _kortLys : _glass,
          shadows: lys ? LysPalett.kortskygge : _glassSh,
          border: Border.all(color: lys ? LysPalett.kantFarge : const Color.fromRGBO(255, 255, 255, .22)),
          child: Stack(
            children: [
              const Positioned.fill(child: _Holo()),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 50, height: 50, child: _Art(art: art)),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      prize?.partnerName ?? 'Ærend',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: inter(9.5, weight: FontWeight.w800, em: .06, color: lys ? LysPalett.mintTekst : const Color(0xFF7FF0CB)),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), color: chipBg),
                                    child: Text(
                                      chip,
                                      style: inter(9.5, weight: FontWeight.w800, color: chipC),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(c.prizeName ?? prize?.name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: jakarta(14, em: -.015, height: 1.2, color: lys ? LysPalett.tittel : Colors.white)),
                              const SizedBox(height: 2),
                              Text(
                                brukt ? A4MegCopy.a4_hylla_ferdig(c.status) : PremieArk.hvordan(c.specType ?? prize?.specType ?? ''),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: inter(11, height: 1.35, color: lys ? LysPalett.sekundar : const Color.fromRGBO(255, 255, 255, .72)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  // `.mk8j`: `--lys-skille` in Lys.
                  CustomPaint(painter: _StipletLinje(lys ? LysPalett.skille : const Color.fromRGBO(255, 255, 255, .16)), child: const SizedBox(height: 1.5)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // A finished premie has no days left to count (it showed «59 dager igjen» and a full bar).
                              if (brukt)
                                Text(A4MegCopy.a4_hylla_chip_ferdig_tid, style: inter(10.5, weight: FontWeight.w800, color: lys ? LysPalett.sekundar : const Color(0xFFDCE9EC)))
                              else ...[
                              Text(
                                A4MegCopy.a4_hylla_dager_igjen(dager),
                                // Lys: `m.tidC` has no `__aeM`; `--lys-gull-tekst` (as `.mk8l` turns `#F7D57E`) / `--lys-sekundar`.
                                style: aeTab(inter(10.5, weight: FontWeight.w800, color: dager <= 7 ? (lys ? LysPalett.gullTekst : const Color(0xFFF7D57E)) : (lys ? LysPalett.sekundar : const Color(0xFFDCE9EC)))),
                              ),
                              const SizedBox(height: 5),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(99),
                                child: SizedBox(
                                  height: 4,
                                  width: double.infinity,
                                  child: Stack(
                                    children: [
                                      // `.mk8k`.
                                      Positioned.fill(child: ColoredBox(color: lys ? LysPalett.dis : const Color.fromRGBO(0, 0, 0, .3))),
                                      FractionallySizedBox(
                                        widthFactor: (dager / 60).clamp(0.0, 1.0),
                                        heightFactor: 1,
                                        alignment: Alignment.centerLeft,
                                        child: const DecoratedBox(
                                          decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF3FD0A4), Color(0xFF9CF5D6)])),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        CssBox(
                          radius: BorderRadius.circular(999),
                          // `.mk8m`.
                          bg: lys
                              ? const [CssSolid(LysPalett.dis)]
                              : const [
                            CssLinear(180, [Color.fromRGBO(255, 255, 255, .18), Color.fromRGBO(255, 255, 255, .07)]),
                          ],
                          shadows: lys ? const [] : const [CssShadow.inset(0, 1.5, 0, 0, Color.fromRGBO(255, 255, 255, .3)), CssShadow(0, 0, 0, 1, Color.fromRGBO(255, 255, 255, .24))],
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          child: Text(A4MegCopy.a4_hylla_detaljer, style: inter(11, weight: FontWeight.w800, color: lys ? LysPalett.tittel : Colors.white)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StipletLinje extends CustomPainter {
  _StipletLinje(this.c);
  final Color c;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = c
      ..strokeWidth = 1.5;
    for (double x = 0; x < size.width; x += 7) {
      canvas.drawLine(Offset(x, .75), Offset(math.min(x + 4, size.width), .75), paint);
    }
  }

  @override
  bool shouldRepaint(_StipletLinje old) => old.c != c;
}

/// `phHolo 5.5s` — a mint-to-peach band sweeping the ticket.
class _Holo extends StatelessWidget {
  const _Holo();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LayoutBuilder(
      builder: (context, box) => RepaintBoundary(
        child: LfLoop(
          builder: (context, t, _) {
            final p = (t / 5500) % 1.0;
            final x = kf(p, const [0, .6, 1], const [-1.3, 2.8, 2.8], cssEaseInOut);
            final w = box.maxWidth * .45;
            return Transform.translate(
              offset: Offset(x * w, 0),
              child: Transform(
                transform: Matrix4.skewX(rad(-18)),
                child: SizedBox(
                  width: w,
                  height: box.maxHeight,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(-1, -.18),
                        end: Alignment(1, .18),
                        colors: [Color.fromRGBO(255, 255, 255, 0), Color.fromRGBO(170, 255, 225, .18), Color.fromRGBO(255, 205, 150, .18), Color.fromRGBO(255, 255, 255, 0)],
                        stops: [0, .4, .6, 1],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

/// The prize's 3D art (`PremieIkon`): the drawing at its own proportions,
/// fitted in the box.
class _Art extends StatelessWidget {
  const _Art({required this.art});
  final PrizeArt art;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.contain,
    child: SizedBox(
      width: art.width,
      height: art.height,
      child: bergenSvg(art.icon, fit: BoxFit.contain),
    ),
  );
}

/// «Ægil velger»'s art: Ægil on the deep teal roundel.
class _VelgerArt extends StatelessWidget {
  const _VelgerArt();

  @override
  Widget build(BuildContext context) => Container(
    decoration: const CssDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(begin: Alignment(-.34, -.94), end: Alignment(.34, .94), colors: PrizeArt.velgerTint),
      boxShadow: [BoxShadow(color: Color.fromRGBO(255, 255, 255, .3), spreadRadius: 1.5)],
    ),
    clipBehavior: Clip.antiAlias,
    child: Transform.translate(
      offset: const Offset(0, 6),
      child: Image.asset(aePose('popup'), fit: BoxFit.cover, alignment: Alignment.topCenter),
    ),
  );
}

class _Rutenett extends StatelessWidget {
  const _Rutenett({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < children.length; i += 2)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: children[i]),
              const SizedBox(width: 10),
              Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox()),
            ],
          ),
        ),
    ],
  );
}

/// A prize on the shelf (`premier[i]`, L7642–7681).
class _PremieKort extends StatelessWidget {
  const _PremieKort({
    super.key,
    required this.i,
    required this.navn,
    this.merke,
    this.linje,
    required this.pris,
    required this.art,
    required this.poeng,
    required this.ute,
    this.hentetMnd = false,
    this.medKupong = false,
    required this.erMaal,
    this.velger = false,
    required this.onHent,
    required this.onMaal,
  });

  final int i;
  final String navn;
  final String? merke;
  final String? linje;
  final int pris;
  final Widget art;
  final int poeng;
  final bool ute;

  /// T3: claimed up to the monthly limit — the claim would be refused, so no «Hent» (it offered one before).
  final bool hentetMnd;

  /// T3 #13: a premiekupong covers it — «Hent» for 0 points, not «Sett som mål» (the tap opened the coupon sheet).
  final bool medKupong;
  final bool erMaal;
  final bool velger;
  final VoidCallback onHent;
  final VoidCallback onMaal;

  @override
  Widget build(BuildContext context) {
    final raad = (poeng >= pris && pris > 0) || medKupong;
    final av = ute || hentetMnd;
    final laast = !av && !raad;
    final glans = !av && raad;
    final bobD = (i % 4) * 400.0;
    final knTx = ute
        ? A4MegCopy.a4_hylla_utsolgt_mnd
        : hentetMnd
        ? A4MegCopy.a4_hylla_hentet_mnd
        : (medKupong && poeng < pris ? A4MegCopy.a4_hylla_hent_kupong : raad ? A4MegCopy.a4_hylla_hent : (velger ? A4MegCopy.a4_hylla_la_aegil : (erMaal ? A4MegCopy.a4_hylla_er_maal_kn : A4MegCopy.a4_hylla_sett_som_maal)));
    final visLinje = (linje ?? '').isNotEmpty && linje != 'Fra ${merke ?? ''}';
    final lys = context.lys;

    Widget kort = CssBox(
      radius: BorderRadius.circular(22),
      // `.mk8p`: the raised light card in Lys.
      bg: lys
          ? const [
              CssRadial([Color.fromRGBO(255, 214, 140, .14), Color.fromRGBO(255, 214, 140, 0)], stops: [0, .7], rx: .9, ry: .5, cx: .5, cy: 0),
              CssLinear(180, [Color(0xFFFFFFFF), Color(0xFFF5FAFC), Color(0xFFE8F3F7)], [0, .55, 1]),
            ]
          : const [
        CssRadial([Color.fromRGBO(255, 214, 140, .14), Color.fromRGBO(255, 214, 140, 0)], stops: [0, .7], rx: .9, ry: .5, cx: .5, cy: 0),
        CssLinear(180, [Color.fromRGBO(255, 255, 255, .16), Color.fromRGBO(255, 255, 255, .06)]),
      ],
      shadows: lys
          ? const [
              CssShadow(0, 0, 0, 1, Color.fromRGBO(31, 82, 95, .08)),
              CssShadow.inset(0, 1.5, 0, 0, Color(0xFFFFFFFF)),
              CssShadow(0, 2, 0, 0, Color(0xFFD6E8EE)),
              CssShadow(0, 4, 0, 0, Color(0xFFBCD5DF)),
              CssShadow(0, 5, 1, 0, Color.fromRGBO(6, 52, 62, .14)),
              CssShadow(0, 18, 26, -16, Color.fromRGBO(6, 40, 52, .55)),
            ]
          : const [
        CssShadow.inset(0, 1.5, 0, 0, Color.fromRGBO(255, 255, 255, .36)),
        CssShadow.inset(0, 0, 0, 1, Color.fromRGBO(255, 255, 255, .14)),
        CssShadow(0, 3, 0, 0, Color.fromRGBO(4, 20, 28, .5)),
        CssShadow(0, 18, 26, -16, Color.fromRGBO(2, 12, 18, .9)),
      ],
      padding: const EdgeInsets.fromLTRB(11, 0, 11, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The art floats 28 px above the card (`margin-top:-28px`).
          SizedBox(
            height: 54,
            child: OverflowBox(
              alignment: Alignment.bottomCenter,
              maxHeight: 82,
              child: SizedBox(
                height: 82,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.topCenter,
                  children: [
                    if (glans) ...[
                      const Positioned(top: 40 - 75, width: 150, height: 150, child: _Straaler()),
                      const Positioned(
                        left: 0,
                        right: 0,
                        top: 18,
                        child: Align(alignment: Alignment(-.68, 0), child: _Gnist(size: 9, periodMs: 2400)),
                      ),
                      const Positioned(
                        left: 0,
                        right: 0,
                        top: 8,
                        child: Align(alignment: Alignment(.6, 0), child: _Gnist(size: 7, periodMs: 2400, delayMs: 800)),
                      ),
                    ],
                    Positioned(bottom: 3, child: _Skygge(delayMs: bobD)),
                    Positioned(
                      top: 2,
                      width: 66,
                      height: 66,
                      child: _Flyt(delayMs: bobD, child: art),
                    ),
                    if (ute)
                      Positioned(
                        top: 82 * .44 - 12,
                        child: Transform.rotate(
                          angle: rad(-9),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(7),
                              color: const Color.fromRGBO(15, 42, 51, .85),
                              border: Border.all(color: const Color.fromRGBO(255, 255, 255, .6), width: 2),
                            ),
                            child: Text(A4MegCopy.a4_hylla_utsolgt, style: inter(9, weight: FontWeight.w800, em: .08)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Builder(
            builder: (context) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if ((merke ?? '').isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    merke!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: inter(9.5, weight: FontWeight.w800, em: .04, color: lys ? LysPalett.mintTekst : const Color(0xFF7FF0CB)),
                  ),
                ],
                const SizedBox(height: 3),
                Text(navn, style: jakarta(14, em: -.02, height: 1.2, color: lys ? LysPalett.tittel : Colors.white)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _Mynt(size: 18, periodMs: 4500, delayMs: bobD),
                    const SizedBox(width: 5),
                    // `.mk8q` / `.mk8r`.
                    Text(A4MegCopy.nf(pris), style: aeTab(jakarta(15.5, em: -.02, color: lys ? const Color(0xFF8A5D08) : const Color(0xFFF7D57E)))),
                    const SizedBox(width: 5),
                    Text(
                      A4MegCopy.a4_meg_poeng,
                      style: inter(10.5, weight: FontWeight.w800, color: lys ? const Color(0xFF9A6A0E) : const Color.fromRGBO(247, 213, 126, .78)),
                    ),
                  ],
                ),
                if (visLinje) ...[const SizedBox(height: 4), Text(linje!, style: inter(10.5, height: 1.4, color: lys ? LysPalett.sekundar : const Color.fromRGBO(255, 255, 255, .7)))],
              ],
            ),
          ),
          const Spacer(),
          if (laast) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: SizedBox(
                height: 7,
                width: double.infinity,
                child: Stack(
                  children: [
                    // `.mk8s`.
                    Positioned.fill(child: ColoredBox(color: lys ? const Color.fromRGBO(31, 82, 95, .1) : const Color.fromRGBO(0, 0, 0, .3))),
                    FractionallySizedBox(
                      widthFactor: pris == 0 ? 0 : (poeng / pris).clamp(0.0, 1.0),
                      heightFactor: 1,
                      alignment: Alignment.centerLeft,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.all(Radius.circular(99)),
                          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFD27A), Color(0xFFF26D3D)]),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              A4MegCopy.a4_hylla_igjen(math.max(0, pris - poeng)),
              style: aeTab(inter(10, weight: FontWeight.w800, color: lys ? LysPalett.sekundar : const Color.fromRGBO(255, 255, 255, .78))),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _Knapp(tekst: knTx, ute: av, raad: raad, glans: glans, pulsDelay: (i % 3) * 450.0, onTap: onHent),
              ),
              if (raad && !av && !velger) ...[
                const SizedBox(width: 6),
                AePress(
                  onTap: onMaal,
                  dy: 2,
                  child: CssBox(
                    width: 40,
                    height: 40,
                    radius: BorderRadius.circular(14),
                    // `maalBg` / `maalSh` / `maalIkC` (L23753).
                    bg: erMaal
                        ? const [
                            CssLinear(180, [Color(0xFFA6F8DD), Color(0xFF3CC79F)]),
                          ]
                        : lys
                        ? _knappLys
                        : const [
                            CssLinear(180, [Color.fromRGBO(255, 255, 255, .18), Color.fromRGBO(255, 255, 255, .07)]),
                          ],
                    shadows: erMaal
                        ? const [CssShadow.inset(0, 1, 0, 0, Color.fromRGBO(255, 255, 255, .6)), CssShadow(0, 2.5, 0, 0, Color(0xFF23946F)), CssShadow(0, 8, 12, -6, Color.fromRGBO(20, 110, 80, .6))]
                        : lys
                        ? const [
                            CssShadow(0, 0, 0, 1, Color.fromRGBO(31, 82, 95, .1)),
                            CssShadow.inset(0, 1.5, 0, 0, Color(0xFFFFFFFF)),
                            CssShadow(0, 2.5, 0, 0, Color(0xFFC9DEE6)),
                          ]
                        : const [
                            CssShadow.inset(0, 1.5, 0, 0, Color.fromRGBO(255, 255, 255, .35)),
                            CssShadow(0, 0, 0, 1, Color.fromRGBO(255, 255, 255, .22)),
                            CssShadow(0, 2.5, 0, 0, Color.fromRGBO(8, 30, 38, .5)),
                          ],
                    child: Center(
                      child: AeIkon('${AeIkon.sirkel(12, 12, 8.5)}${AeIkon.sirkel(12, 12, 4.5)}', size: 17, stroke: 2.4, color: erMaal ? const Color(0xFF0F3A40) : (lys ? const Color(0xFF046850) : const Color(0xFF7FF0CB))),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
    if (av)
      kort = Opacity(
        opacity: .72,
        child: ColorFiltered(colorFilter: const ColorFilter.matrix(_mettet35), child: kort),
      );
    return Padding(
      padding: const EdgeInsets.only(top: 28, bottom: 10),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          _KortInn(delay: i * 45.0, child: kort),
          if (erMaal)
            Positioned(
              top: 10,
              right: 10,
              child: Container(
                padding: const EdgeInsets.fromLTRB(6, 3, 8, 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFA6F8DD), Color(0xFF3CC79F)]),
                  boxShadow: const [
                    BoxShadow(color: Color(0xFF23946F), offset: Offset(0, 2)),
                    BoxShadow(color: Color.fromRGBO(92, 224, 184, .5), blurRadius: 6),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AeIkon('${AeIkon.sirkel(12, 12, 8)}${AeIkon.sirkel(12, 12, 3)}', size: 9, stroke: 3, color: const Color(0xFF0F2A33)),
                    const SizedBox(width: 3),
                    Text(
                      A4MegCopy.a4_hylla_maal_merke,
                      style: inter(8.5, weight: FontWeight.w800, em: .08, color: const Color(0xFF0F2A33)),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// `saturate(.35)`.
const List<double> _mettet35 = [
  .5157, .4644, .0199, 0, 0, //
  .1382, .8418, .0199, 0, 0, //
  .1382, .4644, .3973, 0, 0, //
  0, 0, 0, 1, 0,
];

/// The card's key: orange «Hent» (`phKnPuls 2.6s`, the sheen), glass «Sett
/// som mål», the sunken «Utsolgt denne måneden».
class _Knapp extends StatelessWidget {
  const _Knapp({required this.tekst, required this.ute, required this.raad, required this.glans, required this.pulsDelay, required this.onTap});

  final String tekst;
  final bool ute;
  final bool raad;
  final bool glans;
  final double pulsDelay;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Lys (`kn`, L23747–23750): the sunken «Utsolgt» and the raised light «Sett som mål»; «Hent» stays orange.
    final lys = context.lys;
    final (bg, sh, fg, dy) = ute
        ? (lys
            ? (const [CssSolid(Color.fromRGBO(31, 82, 95, .08))], const [CssShadow.inset(0, 1, 3, 0, Color.fromRGBO(6, 52, 62, .15))], LysPalett.dempet, 0.0)
            : (const [CssSolid(Color.fromRGBO(0, 0, 0, .25))], const [CssShadow.inset(0, 1, 3, 0, Color.fromRGBO(0, 0, 0, .4))], const Color.fromRGBO(255, 255, 255, .55), 0.0))
        : raad
        ? (
            const [
              CssLinear(180, [Color(0xFFF9A273), Color(0xFFF26D3D), Color(0xFFDD5A25)], [0, .56, 1]),
            ],
            const [
              CssShadow(0, 0, 0, 1, Color.fromRGBO(255, 255, 255, .5)),
              CssShadow(0, 1.5, 0, 0, Color(0xFFC4491A)),
              CssShadow(0, 3.5, 0, 0, Color.fromRGBO(120, 45, 15, .42)),
              CssShadow(0, 11, 16, -9, Color.fromRGBO(200, 70, 25, .75)),
            ],
            Colors.white,
            3.5,
          )
        : lys
        ? (
            _knappLys,
            const [
              CssShadow(0, 0, 0, 1, Color.fromRGBO(31, 82, 95, .1)),
              CssShadow.inset(0, 1.5, 0, 0, Color(0xFFFFFFFF)),
              CssShadow(0, 2, 0, 0, Color(0xFFC9DEE6)),
              CssShadow(0, 7, 12, -8, Color.fromRGBO(6, 40, 52, .45)),
            ],
            LysPalett.tittel,
            2.0,
          )
        : (
            const [
              CssLinear(180, [Color.fromRGBO(255, 255, 255, .18), Color.fromRGBO(255, 255, 255, .07)]),
            ],
            const [
              CssShadow.inset(0, 1.5, 0, 0, Color.fromRGBO(255, 255, 255, .35)),
              CssShadow(0, 0, 0, 1, Color.fromRGBO(255, 255, 255, .28)),
              CssShadow(0, 2, 0, 0, Color.fromRGBO(8, 30, 38, .5)),
              CssShadow(0, 9, 14, -8, Color.fromRGBO(2, 12, 18, .8)),
            ],
            Colors.white,
            2.0,
          );
    Widget k = CssBox(
      height: 40,
      radius: BorderRadius.circular(14),
      clip: glans,
      bg: bg,
      shadows: sh,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (glans) const Positioned.fill(child: _Sveip()),
          Text(
            tekst,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: inter(12.5, weight: FontWeight.w800, color: fg),
          ),
        ],
      ),
    );
    if (raad && !ute) {
      final inner = k;
      k = RepaintBoundary(
        child: LfLoop(
          child: inner,
          builder: (context, t, child) {
            final p = ((t - pulsDelay) / 2600) % 1.0;
            final s = kf(p, const [0, .5, 1], const [1, 1.035, 1], cssEaseInOut);
            final y = kf(p, const [0, .5, 1], const [0, -1, 0], cssEaseInOut);
            return Transform.translate(
              offset: Offset(0, y),
              child: Transform.scale(scale: s, child: child),
            );
          },
        ),
      );
    }
    return AePress(onTap: ute ? null : onTap, dy: dy, child: k);
  }
}

/// `skinnSveip 3.2s 1.2s` — the white sheen over «Hent».
class _Sveip extends StatelessWidget {
  const _Sveip();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LayoutBuilder(
      builder: (context, box) => RepaintBoundary(
        child: LfLoop(
          builder: (context, t, _) {
            final p = kfLoop(t, 1200, 3200);
            if (p == null) return const SizedBox.shrink();
            final x = kf(p, const [0, 1], const [-1.4, 2.4], cssEaseInOut);
            final o = kf(p, const [0, .2, 1], const [0, .7, 0]);
            final w = box.maxWidth * .4;
            return Opacity(
              opacity: o.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(x * w, 0),
                child: Transform(
                  transform: Matrix4.skewX(rad(-18)),
                  child: SizedBox(
                    width: w,
                    height: box.maxHeight,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(gradient: LinearGradient(colors: [Color.fromRGBO(255, 255, 255, 0), Color.fromRGBO(255, 255, 255, .45), Color.fromRGBO(255, 255, 255, 0)])),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

/// `phStraal 18s` — the gold sunburst behind a prize that can be taken.
class _Straaler extends StatelessWidget {
  const _Straaler();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: LfLoop(
        builder: (context, t, _) => Transform.rotate(
          angle: (t / 18000) * 2 * math.pi,
          child: CustomPaint(painter: _StraalePainter()),
        ),
      ),
    ),
  );
}

class _StraalePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.saveLayer(rect, Paint());
    final paint = Paint()..color = const Color.fromRGBO(255, 226, 150, .22);
    for (var a = 0.0; a < 360; a += 30) {
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..arcTo(rect, rad(a - 90), rad(8), false)
        ..close();
      canvas.drawPath(path, paint);
    }
    // `mask-image: radial-gradient(circle,#000 20%,transparent 66%)`.
    canvas.drawRect(
      rect,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = const RadialGradient(colors: [Colors.black, Color(0x00000000)], stops: [.2, .66]).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StraalePainter old) => false;
}

/// `phFlyt 4.4s` — the art bobbing and rocking.
class _Flyt extends StatelessWidget {
  const _Flyt({required this.delayMs, required this.child});
  final double delayMs;
  final Widget child;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: LfLoop(
      child: child,
      builder: (context, t, child) {
        final p = ((t - delayMs) / 4400) % 1.0;
        final y = kf(p, const [0, .5, 1], const [0, -6, 0], cssEaseInOut);
        final r = kf(p, const [0, .5, 1], const [-2, 2, -2], cssEaseInOut);
        return Transform.translate(
          offset: Offset(0, y),
          child: Transform.rotate(angle: rad(r), child: child),
        );
      },
    ),
  );
}

/// `phSkyggeP 4.4s` — the shadow under the floating art.
class _Skygge extends StatelessWidget {
  const _Skygge({required this.delayMs});
  final double delayMs;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: LfLoop(
      builder: (context, t, _) {
        final p = ((t - delayMs) / 4400) % 1.0;
        final s = kf(p, const [0, .5, 1], const [1, .82, 1], cssEaseInOut);
        final o = kf(p, const [0, .5, 1], const [1, .7, 1], cssEaseInOut);
        return Opacity(
          opacity: o,
          child: Transform.scale(
            scale: s,
            child: const SizedBox(
              width: 54,
              height: 10,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.all(Radius.elliptical(27, 5)),
                  gradient: RadialGradient(colors: [Color.fromRGBO(0, 8, 12, .5), Color.fromRGBO(0, 8, 12, 0)]),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// A locked prize (`laaste[i]`): the blurred art behind a lock, the band
/// medal, the name, the teaser, the price and «Fra {nivå} · N poeng til».
class _Laast extends StatelessWidget {
  const _Laast({super.key, required this.preview, required this.onTap});

  final PrizePreview preview;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = preview;
    final art = PrizeArt.of(slug: p.slug, name: p.name);
    return AePress(
      onTap: onTap,
      dy: 0,
      scale: .98,
      child: CssBox(
        radius: BorderRadius.circular(20),
        // `.mk8u`.
        bg: context.aeM(const [
          CssLinear(165, [Color.fromRGBO(255, 255, 255, .11), Color.fromRGBO(255, 255, 255, .04)]),
        ], _kortLys),
        shadows: context.aeM(const [CssShadow.inset(0, 1.5, 0, 0, Color.fromRGBO(255, 255, 255, .2)), CssShadow(0, 14, 22, -16, Color.fromRGBO(2, 12, 18, .9))], LysPalett.kortskygge),
        border: Border.all(color: context.aeM(const Color.fromRGBO(255, 255, 255, .14), LysPalett.kantFarge)),
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: SizedBox(
                width: 76,
                height: 68,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(decoration: BoxDecoration(gradient: art.gradient)),
                    ),
                    ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 1.75, sigmaY: 1.75),
                      child: SizedBox(width: 50, height: 50, child: _Art(art: art)),
                    ),
                    const Positioned.fill(child: ColoredBox(color: Color.fromRGBO(15, 42, 51, .3))),
                    Container(
                      width: 28,
                      height: 28,
                      // `.mk8v` / `.mku`: `--lys-dis`, no ring, the fjord lock in Lys.
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: context.aeM(const Color.fromRGBO(15, 42, 51, .7), LysPalett.dis),
                        border: Border.all(color: context.aeM(const Color.fromRGBO(255, 255, 255, .35), const Color(0x00E7F5FA))),
                      ),
                      alignment: Alignment.center,
                      child: AeIkon(_las, size: 12, stroke: 2.4, color: context.aeM(Colors.white, LysPalett.fjord)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AeMedalje(name: p.tierName, size: 20),
                      const SizedBox(width: 7),
                      Expanded(child: Text(p.name, style: jakarta(13.5, em: -.02, height: 1.2, color: context.aeM(Colors.white, LysPalett.tittel)))),
                    ],
                  ),
                  if ((p.teaser ?? '').isNotEmpty) ...[const SizedBox(height: 4), Text(p.teaser!, style: inter(10.5, height: 1.4, color: context.aeM(const Color.fromRGBO(255, 255, 255, .66), LysPalett.sekundar)))],
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        A4MegCopy.a4_hylla_poeng_tx(p.pointPrice),
                        // `.mk8l`.
                        style: aeTab(inter(12, weight: FontWeight.w800, color: context.aeM(const Color(0xFFF7D57E), LysPalett.gullTekst))),
                      ),
                      // `.mk8w`.
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: context.aeM(const Color.fromRGBO(255, 255, 255, .08), LysPalett.dis),
                          border: Border.all(color: context.aeM(const Color.fromRGBO(255, 255, 255, .16), const Color(0x00E7F5FA))),
                        ),
                        child: Text(
                          A4MegCopy.a4_hylla_krav(p.tierName, p.pointsToUnlock),
                          style: inter(9.5, weight: FontWeight.w800, color: context.aeM(const Color.fromRGBO(255, 255, 255, .8), LysPalett.sekundar)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The 60-day note with the varde (L7700).
class _Vilkaar extends StatelessWidget {
  const _Vilkaar({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AePress(
    key: const Key('hylla-vilkaar'),
    onTap: onTap,
    dy: 0,
    scale: .98,
    child: CssBox(
      radius: BorderRadius.circular(20),
      // `.mk8x`.
      bg: context.aeM(const [
        CssLinear(165, [Color.fromRGBO(255, 255, 255, .1), Color.fromRGBO(255, 255, 255, .04)]),
      ], _kortLys),
      shadows: context.aeM(const [CssShadow.inset(0, 1.5, 0, 0, Color.fromRGBO(255, 255, 255, .2))], LysPalett.kortskygge),
      border: Border.all(color: context.aeM(const Color.fromRGBO(255, 255, 255, .14), LysPalett.kantFarge)),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          SizedBox(width: 24, height: 30, child: bergenSvg('meg_varde3d', fit: BoxFit.contain)),
          const SizedBox(width: 11),
          Expanded(
            // `.mk86`.
            child: Text(A4MegCopy.a4_hylla_60, style: inter(11.5, height: 1.45, color: context.aeM(const Color.fromRGBO(255, 255, 255, .8), LysPalett.sekundar))),
          ),
          const SizedBox(width: 11),
          AeIkon('M9 6l6 6-6 6', size: 13, stroke: 2.6, color: context.aeM(Colors.white, LysPalett.fjord)),
        ],
      ),
    ),
  );
}

/// «Hylla di er tom, foreløpig» (new Bergen L7764–7783): two dashed empty
/// slots floating (`mineTomSvev 5s`), Ægil with a voucher (`aegStaa 3.4s`),
/// the line (how many prizes the points already reach), «N poeng å bruke» and
/// «Finn en premie».
class _MineTom extends StatelessWidget {
  const _MineTom({required this.poeng, required this.klare, required this.onFinn});

  final int poeng;
  final int klare;
  final VoidCallback onFinn;

  static String _nf(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');

  Widget _plass(Color kant, Color fyll, double delay) => LfLoop(
    builder: (context, t, child) {
      final p = kfLoop(t, delay, 5000) ?? 0;
      return Transform.translate(offset: Offset(0, kf(p, const [0, .5, 1], const [0, -6, 0], cssEaseInOut)), child: child);
    },
    child: CustomPaint(
      painter: _StipletKant(kant),
      child: Container(width: 62, height: 78, decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), color: fyll)),
    ),
  );

  @override
  Widget build(BuildContext context) => LfRise(
    dur: 450,
    child: CssBox(
      key: const Key('hylla-mine-tom'),
      radius: BorderRadius.circular(22),
      clip: true,
      // Lys: «Mine premier · tom» keeps its inline dark glass in the design (no class); built like `.mk8i`
      // (`--lys-hvit`, `--lys-kant-farge`, the card shadow) under the same gold corner glow.
      bg: context.aeM(const [
        CssRadial([Color.fromRGBO(242, 193, 78, .16), Color.fromRGBO(242, 193, 78, 0)], stops: [0, .6], rx: .9, ry: .8, cx: 0, cy: 1),
        CssLinear(180, [Color.fromRGBO(255, 255, 255, .14), Color.fromRGBO(255, 255, 255, .05)]),
      ], const [
        CssRadial([Color.fromRGBO(242, 193, 78, .16), Color.fromRGBO(242, 193, 78, 0)], stops: [0, .6], rx: .9, ry: .8, cx: 0, cy: 1),
        CssSolid(LysPalett.hvit),
      ]),
      border: Border.all(color: context.aeM(const Color.fromRGBO(255, 255, 255, .18), LysPalett.kantFarge)),
      shadows: context.aeM(const [CssShadow.inset(0, 1.5, 0, 0, Color.fromRGBO(255, 255, 255, .26)), CssShadow(0, 18, 26, -18, Color.fromRGBO(4, 18, 26, .9))], LysPalett.kortskygge),
      child: Stack(
        children: [
          Positioned(
            right: -26,
            top: 10,
            child: IgnorePointer(
              child: Transform.rotate(
                angle: -8 * math.pi / 180,
                child: Row(
                  children: [
                    _plass(context.aeM(const Color.fromRGBO(255, 255, 255, .22), const Color.fromRGBO(30, 79, 92, .3)), context.aeM(const Color.fromRGBO(255, 255, 255, .03), LysPalett.disUll), 0),
                    const SizedBox(width: 8),
                    _plass(const Color.fromRGBO(246, 210, 122, .35), const Color.fromRGBO(242, 193, 78, .05), 1200),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 15, 15, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    SizedBox(
                      width: 84,
                      height: 92,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          const Positioned(
                            left: 8,
                            right: 8,
                            bottom: 0,
                            height: 9,
                            child: DecoratedBox(
                              decoration: BoxDecoration(gradient: RadialGradient(colors: [Color.fromRGBO(3, 14, 20, .55), Color.fromRGBO(3, 14, 20, 0)])),
                            ),
                          ),
                          Positioned(
                            left: 0,
                            bottom: 3,
                            width: 84,
                            child: LfLoop(
                              builder: (context, t, child) => Transform(alignment: Alignment.bottomCenter, transform: aegStaa(t, 3400), child: child),
                              child: Image.asset(aePose('voucher'), width: 84, fit: BoxFit.fitWidth),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(A4MegCopy.a4_hylla_tom_tittel, style: jakarta(16, em: -.015, height: 1.2, color: context.aeM(Colors.white, LysPalett.tittel))),
                            const SizedBox(height: 4),
                            Text(
                              klare > 0 ? A4MegCopy.a4_hylla_tom_nok(klare) : A4MegCopy.a4_hylla_tom_linje,
                              style: inter(11.5, height: 1.45, color: context.aeM(const Color.fromRGBO(255, 255, 255, .74), LysPalett.sekundar)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 30,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          // Lys: like the gold `.mkdd` chip (`--lys-gull-dis`, `rgba(74,48,10,.2)`, `--lys-gull-tekst`).
                          color: context.aeM(const Color.fromRGBO(242, 193, 78, .14), LysPalett.gullDis),
                          border: Border.all(color: context.aeM(const Color.fromRGBO(246, 210, 122, .45), const Color.fromRGBO(74, 48, 10, .2))),
                        ),
                        child: Row(
                          children: [
                            AeIkon('M12 2.8l2.8 6 6.5.7-4.9 4.4 1.4 6.4L12 17l-5.8 3.3 1.4-6.4-4.9-4.4 6.5-.7z', size: 12, stroke: 0, fill: context.aeM(const Color(0xFFF6D27A), LysPalett.gullTekst)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                A4MegCopy.a4_hylla_aa_bruke(_nf(poeng)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                softWrap: false,
                                style: aeTab(inter(11.5, weight: FontWeight.w800, color: context.aeM(const Color(0xFFF6D27A), LysPalett.gullTekst))),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AePress(
                      key: const Key('hylla-finn-premie'),
                      onTap: onFinn,
                      dy: 2,
                      child: CssBox(
                        height: 38,
                        radius: BorderRadius.circular(999),
                        bg: const [
                          CssLinear(180, [Color(0xFFF9A273), Color(0xFFF26D3D), Color(0xFFDD5A25)], [0, .56, 1]),
                        ],
                        shadows: const [CssShadow(0, 0, 0, 1, Color.fromRGBO(255, 255, 255, .4)), CssShadow(0, 2, 0, 0, Color(0xFFC4491A)), CssShadow(0, 8, 14, -8, Color.fromRGBO(200, 70, 25, .85))],
                        padding: const EdgeInsets.symmetric(horizontal: 15),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(A4MegCopy.a4_hylla_finn, style: inter(12.5, weight: FontWeight.w800)),
                            const SizedBox(width: 6),
                            const AeIkon('M12 5v14M6 13l6 6 6-6', size: 12, stroke: 2.8),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// `border: 1.5px dashed` on the floating empty slots.
class _StipletKant extends CustomPainter {
  const _StipletKant(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius((Offset.zero & size).deflate(.75), const Radius.circular(14));
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final m in (Path()..addRRect(rr)).computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, math.min(d + 4, m.length)), p);
      }
    }
  }

  @override
  bool shouldRepaint(_StipletKant o) => o.color != color;
}
