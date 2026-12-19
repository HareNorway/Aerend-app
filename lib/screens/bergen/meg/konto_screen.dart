import 'package:aerend_insights/aerend_insights.dart' show Insights;
import '../insights/innsikt_samtykke.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../networking/feed/feed_repo.dart';
import '../../../screens/common/home/home_repo.dart';
import '../../../utils/utils.dart';
import '../../common/auth/launch/lf_css.dart';
import '../../common/editProfile/edit_profile.dart';
import '../../common/home/bergen/bergen_adr_kilde.dart';
import '../../common/home/home_bloc.dart';
import '../adresse/adr_ark.dart' show visAdresseArk, adrMerkeVis;
import 'meg_sheets.dart' show MegSheets;
import '../../common/manageAddress/manage_address_dl.dart';
import '../../../networking/ops/cus_api.dart';
import '../../../services/customer/client_flags.dart';
import '../../../services/ntf/ntf_live_card.dart';
import '../../../ui/kit/ae_haptic.dart';
import 'betaling_screen.dart';
import '../aegil/aegil_bits.dart';
import 'a3_services.dart';
import '../kit/bergen_kit.dart';
import 'meg_copy.dart';
import 'meg_torg.dart';
import '../sporing/hjelp_sheet.dart';
import '../../../theme/lys/lys_palett.dart';
import '../../../theme/lys/modus_scope.dart';
import 'konto_utseende.dart';
import 'meg_ark.dart' show showMegArk, MegArkButton;
import '../../common/base_dl.dart' show BaseModel;
import '../../common/editProfile/edit_profile_repo.dart';
import '../kasse/kasse_sheets.dart' show kBetVipps, kBetKort, kBetApple, kBetGoogle, kPrefBetaling, kasseValgtBetaling, kasseBetalingNavn;

/// «Varsler om krysningen · Live på låseskjermen» off — the order's lock-screen card ([NtfLiveCard.av]).
const String kPrefA3KrysningAv = NtfLiveCard.prefAv;
const String kPrefA3Rolig = 'a3_konto_rolig';

/// Konto (`erKonto`, L8211–8270 in `Ærend Kunde Launch.dc.html`, design px):
/// the Torg header with «{navn} · Vipps-verifisert» (tap: edit the profile),
/// Adresser (the saved addresses as radios — a tap makes one the delivery
/// address, as Velg leveringsadresse does — and «Legg til adresse»),
/// Betaling (Vipps as the standard, the saved cards, Apple Pay), and
/// Innstillinger (varsler om krysningen, roligere bevegelse, hjelp og
/// personvern), then «Logg ut». The existing address, card and profile
/// screens do the editing; nothing here touches how an order is paid.
class KontoScreen extends StatefulWidget {
  const KontoScreen({super.key, this.feedRepo, this.cusApi, this.slettKonto});

  /// Injected in tests: the feed service behind «Nytt fra Ærend».
  final FeedRepo? feedRepo;

  /// Customer v2 Step 4, injected in tests: the saved cards behind cus.ai.linked_checkout.
  final CusApi? cusApi;

  /// V2-KON-02, injected in tests: deletes the account on the server (true = deleted).
  final Future<bool> Function()? slettKonto;

  @override
  State<KontoScreen> createState() => _KontoScreenState();
}

class _KontoScreenState extends State<KontoScreen> {
  /// Customer v2 Step 4: Meg → Betaling on the saved cards.
  bool get _lagret => ClientFlags.on(ClientFlags.aiLinkedCheckout);
  bool _krysning = true;

  /// «Nytt fra Ærend» (backend plan Step 9): a push when Ærend itself
  /// publishes. Opt-in, so off until the feed says otherwise.
  bool _aerend = false;
  bool _rolig = false;

  /// Kunde Glatt D5: «Vibrasjon» (default on).
  bool _vib = true;

  /// V2-KON-01: the chosen payment method (`kBet…`), the same one Kassen uses (design `velgBet`).
  int _bet = kasseValgtBetaling();
  int _valgt = 0;
  List<AddressListItem> _adresser = const [];
  List<String> _kort = const [];

  /// V2-NET-04: the address / card list did not answer (offline, 5xx) — not «none»: a retry row, not only «Legg til».
  bool _adrFeil = false, _kortFeil = false;

  @override
  void initState() {
    super.initState();
    try {
      _krysning = !prefGetBool(kPrefA3KrysningAv);
      _rolig = prefGetBool(kPrefA3Rolig);
      _vib = AeHaptikk.vibrasjon;
      _valgt = prefGetInt(prefNewDeliveryAddressId);
    } catch (_) {}
    A3Services.reducedMotion.value = _rolig;
    _hent();
    _hentAerend();
  }

  FeedRepo get _feed => widget.feedRepo ?? FeedRepo();

  Future<void> _hentAerend() async {
    try {
      final on = await _feed.fetchAerendFollow();
      if (mounted && on != _aerend) setState(() => _aerend = on);
    } catch (_) {}
  }

  /// Flipped at once; put back with a word if the feed says no.
  Future<void> _toggleAerend() async {
    final want = !_aerend;
    setState(() => _aerend = want);
    try {
      final on = await _feed.setAerendFollow(want);
      if (mounted && on != want) setState(() => _aerend = on);
    } catch (_) {
      if (!mounted) return;
      setState(() => _aerend = !want);
      openSimpleSnackbar(KontoTekst.aerendFeil);
    }
  }

  Future<void> _hent() async {
    final a = await a3Try(() => A3Services.addressList());
    // Customer v2 Step 4: the saved cards (Stripe) behind cus.ai.linked_checkout; the legacy list otherwise.
    final k = _lagret ? (await (widget.cusApi ?? CusApi()).savedCards())?.map((c) => c.navn).toList() : await a3Try(() => A3Services.cards());
    if (!mounted) return;
    setState(() {
      // V2-NET-04: a failed answer keeps what was shown and says so.
      _adrFeil = a == null;
      _kortFeil = k == null;
      if (a != null) _adresser = a;
      if (k != null) _kort = k;
    });
  }

  /// T3: the Bergen sheet «Hvor skal ærendet?» (as Hjem and Kassen), not the old «Ny adresse» screen.
  Future<void> _nyAdresse() async {
    final bloc = HomeBloc(context, this, false);
    try {
      await visAdresseArk(context, BergenAdrKilde(bloc), ny: true);
    } finally {
      bloc.dispose();
    }
    if (mounted) _hent();
  }

  Future<void> _push(Widget w) async {
    await Navigator.of(context).push(BergenRoutes.rute<void>((_) => w));
    if (!mounted) return;
    try {
      _valgt = prefGetInt(prefNewDeliveryAddressId);
    } catch (_) {}
    _hent();
  }

  /// The same as picking it in Velg leveringsadresse.
  /// Apple Pay on iOS, Google Pay on Android (as Kassen's Betaling sheet).
  int get _wallet => defaultTargetPlatform == TargetPlatform.android ? kBetGoogle : kBetApple;

  void _velgBet(int type) {
    if (_bet == type) return;
    setState(() => _bet = type);
    prefSetInt(kPrefBetaling, type);
  }

  Future<void> _velg(AddressListItem a) async {
    setState(() => _valgt = a.addressId);
    await prefSetInt(prefNewDeliveryAddressId, a.addressId);
    await prefSetString(prefNewDeliveryAddress, jsonEncode(a.toJson()));
    final la = double.tryParse(a.lat);
    final lo = double.tryParse(a.long);
    if (la != null && lo != null && la.abs() > 1e-7 && lo.abs() > 1e-7) {
      await prefSetLatLng(LatLng(la, lo));
    }
  }

  /// V2-KON-03: as Meg's «Logg ut» (the design has no confirm): the old cream LogoutSheet (two handles, purple
  /// title) is gone. One tap = one logout; the server call gets 5 s, then the app logs out anyway.
  bool _loggerUt = false;

  Future<void> _logout() async {
    if (_loggerUt) return;
    _loggerUt = true;
    try {
      await HomeRepo().callLogoutApi().timeout(const Duration(seconds: 5));
    } catch (_) {}
    if (!mounted) return;
    logout(context);
  }

  Future<void> _slettKonto() async {
    await visSlettKonto(
      context,
      slett: widget.slettKonto ?? _slettPaaServer,
      ferdig: () {
        if (mounted) logout(context);
      },
    );
  }

  static Future<bool> _slettPaaServer() async {
    try {
      final svar = BaseModel.fromJson(await EditProfileRepo().deleteAccountApi());
      return svar.status == 1;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final navn = a3Pref(prefUserName).trim().split(RegExp(r'\s+')).first;
    const vipps = KontoTekst.vipps;
    // The delivery address in use; the first one when none is picked yet.
    final valgt = _adresser.any((a) => a.addressId == _valgt) ? _valgt : (_adresser.isEmpty ? 0 : _adresser.first.addressId);

    return Scaffold(
      backgroundColor: const Color(0xFF173E48),
      body: LfFrame(
        child: MegTorgSkjerm(
          tittel: A3MegCopy.a3_meg_konto_title,
          pille: navn.isEmpty ? A3MegCopy.a3_meg_konto_verifisert : '$navn · ${A3MegCopy.a3_meg_konto_verifisert}',
          pilleKey: const Key('konto-profil'),
          onPille: () => _push(const EditProfile()),
          listKey: const Key('konto-liste'),
          // `.mk9x` / `.mk9w`: the glows go transparent in Lys.
          glod: [
            MegGlod(top: 40, left: -70, size: 250, color: context.aeM(const Color.fromRGBO(58, 125, 140, .26), const Color.fromRGBO(58, 125, 140, 0))),
            MegGlod(top: 380, right: -80, size: 260, color: context.aeM(const Color.fromRGBO(242, 193, 78, .3), const Color.fromRGBO(242, 193, 78, 0))),
          ],
          children: [
            // Lys plan Step 2: «Utseende» first, above Adresser.
            _Overskrift(KontoTekst.utseende, top: 0),
            const MegLysKort(key: Key('konto-utseende'), child: KontoUtseende()),
            _Overskrift(A3MegCopy.a3_meg_konto_adresser),
            MegLysKort(
              key: const Key('konto-adresser'),
              child: Column(
                children: [
                  for (final a in _adresser)
                    _Rad(
                      key: Key('konto-adresse-${a.addressId}'),
                      tittel: KontoTekst.adresse(a),
                      under: KontoTekst.merknad(a),
                      radio: a.addressId == valgt,
                      onTap: () => _velg(a),
                    ),
                  if (_adrFeil && _adresser.isEmpty)
                    _Rad(key: const Key('v2_konto_adr_feil'), tittel: KontoTekst.adrFeil, under: KontoTekst.provIgjen, pil: true, onTap: _hent),
                  _Rad(
                    key: const Key('konto-legg-adresse'),
                    tittel: A3MegCopy.a3_meg_konto_legg_adresse,
                    pluss: true,
                    siste: true,
                    onTap: _nyAdresse,
                  ),
                ],
              ),
            ),
            _Overskrift(A3MegCopy.a3_meg_konto_betaling),
            MegLysKort(
              key: const Key('konto-betaling'),
              child: Column(
                children: [
                  _Rad(key: const Key('konto-bet-vipps'), tittel: vipps, under: A3MegCopy.a3_meg_konto_vipps_std, radio: _bet == kBetVipps, onTap: () => _velgBet(kBetVipps)),
                  // V2-KON-01: a card row picks the card; tapped again (already chosen) it opens the cards.
                  for (final k in _kort)
                    _Rad(tittel: k, under: KontoTekst.kortUnder, radio: _bet == kBetKort, onTap: () => _bet == kBetKort ? (_lagret ? _push(BetalingScreen(api: widget.cusApi)) : MegSheets.kortIKassen(context)) : _velgBet(kBetKort)),
                  if (_kortFeil && _kort.isEmpty)
                    _Rad(key: const Key('v2_konto_kort_feil'), tittel: KontoTekst.kortFeil, under: KontoTekst.provIgjen, pil: true, onTap: _hent)
                  else if (_kort.isEmpty)
                    _Rad(key: const Key('konto-kort'), tittel: KontoTekst.leggKort, pluss: true, onTap: () => _lagret ? _push(BetalingScreen(api: widget.cusApi)) : MegSheets.kortIKassen(context)),
                  _Rad(
                    key: const Key('konto-bet-wallet'),
                    tittel: kasseBetalingNavn(_wallet),
                    under: _wallet == kBetApple ? KontoTekst.applePaySub : null,
                    radio: _bet == _wallet,
                    siste: true,
                    onTap: () => _velgBet(_wallet),
                  ),
                ],
              ),
            ),
            _Overskrift(A3MegCopy.a3_meg_konto_innstillinger),
            MegLysKort(
              child: Column(
                children: [
                  _Rad(
                    key: const Key('konto-krysning'),
                    tittel: A3MegCopy.a3_meg_konto_varsler,
                    under: A3MegCopy.a3_meg_konto_varsler_sub,
                    bryter: _krysning,
                    onTap: () {
                      setState(() => _krysning = !_krysning);
                      // Off takes the card that is up away too; on lets the next update show it.
                      unawaited(NtfLiveCard.settAv(!_krysning));
                    },
                  ),
                  _Rad(
                    key: const Key('konto-aerend'),
                    tittel: KontoTekst.aerend,
                    under: KontoTekst.aerendSub,
                    bryter: _aerend,
                    bryterKey: const Key('konto-aerend-switch'),
                    onTap: _toggleAerend,
                  ),
                  _Rad(
                    key: const Key('konto-rolig'),
                    tittel: A3MegCopy.a3_meg_konto_rolig,
                    under: A3MegCopy.a3_meg_konto_rolig_sub,
                    bryter: _rolig,
                    bryterKey: const Key('konto-rolig-switch'),
                    onTap: () {
                      setState(() => _rolig = !_rolig);
                      A3Services.reducedMotion.value = _rolig;
                      prefSetBool(kPrefA3Rolig, _rolig);
                    },
                  ),
                  _Rad(
                    key: const Key('konto-vibrasjon'),
                    tittel: A3MegCopy.a3_meg_konto_vibrasjon,
                    under: A3MegCopy.a3_meg_konto_vibrasjon_sub,
                    bryter: _vib,
                    bryterKey: const Key('konto-vibrasjon-switch'),
                    onTap: () {
                      setState(() => _vib = !_vib);
                      AeHaptikk.settVibrasjon(_vib);
                    },
                  ),
                  // Insights v1.0 Step 5 (spec §4, §12): one switch, and what is collected.
                  _Rad(
                    key: const Key('konto-innsikt'),
                    tittel: InnsiktSamtykke.bryter,
                    under: KontoTekst.innsiktSub,
                    bryter: Insights.i.consent == true,
                    bryterKey: const Key('konto-innsikt-switch'),
                    onTap: () {
                      final bool ja = Insights.i.consent != true;
                      unawaited(Insights.i.setConsent(ja));
                      setState(() {});
                    },
                  ),
                  _Rad(
                    key: const Key('konto-innsikt-hva'),
                    tittel: KontoTekst.innsiktHva,
                    pil: true,
                    onTap: () => InnsiktSamtykke.vis(context).then((_) {
                      if (mounted) setState(() {});
                    }),
                  ),
                  _Rad(
                    key: const Key('konto-hjelp'),
                    tittel: A3MegCopy.a3_meg_konto_hjelp,
                    under: A3MegCopy.a3_meg_konto_data,
                    pil: true,
                    siste: true,
                    onTap: () => HjelpScreen.apne(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            MegLysKort(
              child: _Rad(
                key: const Key('konto-logg-ut'),
                tittel: A3MegCopy.a3_meg_konto_logg_ut,
                farge: const Color(0xFFC4491A),
                siste: true,
                onTap: _logout,
              ),
            ),
            // V2-KON-02 (App Store 5.1.1(v)): delete the account from Konto. It was only behind the
            // name pill, in the old profile screen with a white Material dialog and raw error text.
            const SizedBox(height: 10),
            MegLysKort(
              child: _Rad(
                key: const Key('konto-slett'),
                tittel: KontoTekst.slett,
                under: KontoTekst.slettSub,
                farge: const Color(0xFFC4491A),
                siste: true,
                onTap: _slettKonto,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Overskrift extends StatelessWidget {
  const _Overskrift(this.tekst, {this.top = 16});
  final String tekst;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(6, top, 6, 8),
    // `.mkab .mkkt`: white on the fjord (since the Lys export), `--lys-tittel` in Lys.
    child: Text(tekst, style: jakarta(14, color: context.aeM(Colors.white, LysPalett.tittel))),
  );
}

/// One row of a Konto card (`padding:10px 0`, `gap:11px`, the hairline
/// under all but the last): a radio, a «+», or a switch / chevron at the end.
class _Rad extends StatelessWidget {
  const _Rad({
    super.key,
    required this.tittel,
    this.under,
    this.radio,
    this.pluss = false,
    this.bryter,
    this.bryterKey,
    this.pil = false,
    this.siste = false,
    this.farge,
    this.onTap,
  });

  final String tittel;
  final String? under;
  final bool? radio;
  final bool pluss;
  final bool? bryter;
  final Key? bryterKey;
  final bool pil;
  final bool siste;
  final Color? farge;
  final VoidCallback? onTap;

  static const Color _teal = Color(0xFF1E4F5C);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: aeTrykkTikk(onTap),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: siste ? null : const Border(bottom: BorderSide(color: Color.fromRGBO(35, 32, 29, .07))),
        ),
        child: Row(
          children: [
            if (radio != null) ...[
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _teal, width: 2)),
                alignment: Alignment.center,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: radio! ? _teal : const Color(0x001E4F5C)),
                ),
              ),
              const SizedBox(width: 11),
            ],
            if (pluss) ...[
              Container(
                width: 20,
                height: 20,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: Color.fromRGBO(30, 79, 92, .1)),
                alignment: Alignment.center,
                child: const AeIkon('M12 5v14M5 12h14', size: 11, stroke: 3, color: _teal),
              ),
              const SizedBox(width: 11),
            ],
            Expanded(
              child: pluss
                  ? Text(tittel, style: inter(12.5, weight: FontWeight.w800, color: _teal))
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tittel, maxLines: 2, overflow: TextOverflow.ellipsis, style: inter(12.5, weight: farge == null ? FontWeight.w700 : FontWeight.w800, color: farge ?? context.aeM(MegTorgSkjerm.blekk, LysPalett.brod))),
                        if (under != null) Text(under!, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(10.5, weight: FontWeight.w400, color: const Color(0xFF6E6862))),
                      ],
                    ),
            ),
            if (bryter != null) ...[const SizedBox(width: 11), _Bryter(key: bryterKey, paa: bryter!)],
            if (pil) ...[const SizedBox(width: 11), const AeIkon('M9 6l6 6-6 6', size: 13, stroke: 2, color: Color(0xFF6E6862))],
          ],
        ),
      ),
    );
  }
}

/// The switch (`44×26`, `#3F8F5F` when on, the white knob at 21 / 3,
/// `transition: .2s`).
class _Bryter extends StatelessWidget {
  const _Bryter({super.key, required this.paa});
  final bool paa;

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: paa,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.ease,
      width: 44,
      height: 26,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: paa ? const Color(0xFF3F8F5F) : const Color.fromRGBO(35, 32, 29, .15),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [BoxShadow(color: Color.fromRGBO(35, 32, 29, .15), offset: Offset(0, 2), blurRadius: 4, blurStyle: BlurStyle.inner)],
      ),
      child: Stack(
        children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 200),
            curve: Curves.ease,
            top: 3,
            left: paa ? 21 : 3,
            child: Container(
              width: 20,
              height: 20,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                boxShadow: [BoxShadow(color: Color.fromRGBO(35, 32, 29, .4), offset: Offset(0, 3), blurRadius: 6, spreadRadius: -2)],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Copy for Konto that A3MegCopy does not carry.
/// V2-KON-02: «Slette kontoen?» — the dark Meg Ark with the red key (as «Koble fra» / «Slett bioen»).
/// [slett] answers whether the server deleted the account; only then the sheet closes and [ferdig] runs
/// (log out). While it waits the key reads «Sletter …» and does nothing (no second delete); a failure keeps
/// the sheet open with a toast, never raw error text.
Future<void> visSlettKonto(BuildContext context, {required Future<bool> Function() slett, required VoidCallback ferdig}) async {
  var laster = false;
  var slettet = false;
  StateSetter? oppdater;
  await showMegArk<void>(
    context,
    key: const Key('konto-slett-ark'),
    mork: true,
    title: KontoTekst.slettTittel,
    subtitle: KontoTekst.slettLinje,
    body: (ctx, setState) {
      oppdater = setState;
      return const SizedBox.shrink();
    },
    primaryBuilder: (ctx) => MegArkButton(
      key: const Key('konto-slett-cta'),
      label: laster ? KontoTekst.sletter : KontoTekst.slett,
      rod: !laster,
      av: laster,
      onTap: () async {
        if (laster) return;
        oppdater?.call(() => laster = true);
        final ok = await slett();
        if (!ctx.mounted) return;
        if (ok) {
          slettet = true;
          Navigator.of(ctx).pop();
        } else {
          oppdater?.call(() => laster = false);
          showBergenToast(ctx, KontoTekst.slettFeil);
        }
      },
    ),
    secondary: MegArkButton(label: KontoTekst.avbryt, onTap: () => Navigator.of(context).pop()),
  );
  if (slettet) ferdig();
}

abstract final class KontoTekst {
  static bool get _en => resolveSelectedLanguage() == 'en';
  // V2-KON-02: delete account (nb + en).
  static String get slett => _en ? 'Delete account' : 'Slett konto';
  static String get slettSub => _en ? 'Your account and your data are deleted' : 'Kontoen og dataene dine slettes';
  static String get slettTittel => _en ? 'Delete your account?' : 'Slette kontoen?';
  static String get slettLinje => _en
      ? 'You are logged out, and the account cannot be restored.'
      : 'Du blir logget ut, og kontoen kan ikke hentes tilbake.';
  static String get avbryt => _en ? 'Cancel' : 'Avbryt';
  static String get sletter => _en ? 'Deleting …' : 'Sletter …';
  static String get slettFeil => _en ? "Couldn't delete the account. Try again." : 'Fikk ikke slettet kontoen. Prøv igjen.';
  static String get utseende => _en ? 'Appearance' : 'Utseende';
  // Insights v1.0 (spec §4): under the switch, and the link to what is collected (the consent text).
  static String get innsiktSub => _en ? 'Screens, buttons and search · never ads' : 'Skjermer, knapper og søk · aldri reklame';
  static String get innsiktHva => _en ? 'What do we collect?' : 'Hva samler vi inn?';
  static const String applePay = 'Apple Pay';
  static String get applePaySub => _en ? 'Face ID when you pay' : 'Face ID ved betaling';
  static String get kortUnder => _en ? 'Saved card' : 'Lagret kort';
  static String get leggKort => _en ? 'Add card' : 'Legg til kort';
  // V2-NET-04: the lists did not answer.
  static String get adrFeil => _en ? 'Could not load your addresses' : 'Fikk ikke hentet adressene';
  static String get kortFeil => _en ? 'Could not load your cards' : 'Fikk ikke hentet kortene';
  static String get provIgjen => _en ? 'Tap to try again' : 'Trykk for å prøve igjen';

  /// «Nytt fra Ærend» — the push when Ærend publishes in the feed.
  static String get aerend => _en ? 'News from Ærend' : 'Nytt fra Ærend';
  static String get aerendSub => _en ? 'A notification when Ærend posts something new' : 'Varsel når Ærend legger ut noe nytt';
  static String get aerendFeil => _en ? "Couldn't save the notification setting. Try again." : 'Fikk ikke lagret varselet. Prøv igjen.';

  /// Just «Vipps» — the phone number after it read as a random number (as at checkout).
  static const String vipps = 'Vipps';

  /// «Hjem · Nygårdsgaten 5, 3. etasje».
  static String adresse(AddressListItem a) {
    // V2 English: the type as the address sheet shows it in English (V1-EN-05); Norwegian as before.
    final type = _en ? adrMerkeVis(a.type) : switch (a.type) { home => 'Hjem', work => 'Jobb', _ => 'Annen' };
    final linje = _rens(a.address).replaceAll(RegExp(r'(,\s*N/A)+$', caseSensitive: false), '');
    final flat = _rens(a.flatNo);
    return '$type · $linje${flat.isEmpty ? '' : ', $flat'}';
  }

  /// The landmark («Ring på hos Didrik»), unless it is empty or repeats the address.
  static String? merknad(AddressListItem a) {
    final m = _rens(a.landmark);
    if (m.isEmpty || a.address.toLowerCase().startsWith(m.toLowerCase())) return null;
    return m;
  }

  static String _rens(String s) => s.trim().toUpperCase() == 'N/A' ? '' : s.trim();
}
