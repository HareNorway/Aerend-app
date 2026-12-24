// ignore_for_file: non_constant_identifier_names

import '../../../data/ops/betaling_merke.dart';
import '../../../data/ops/dispatch_v1.dart';
import '../../../main.dart' show languages;
import '../../../utils/utils.dart';
import '../hjelp/support.dart' show SupportConfig;

/// Copy for the Sporing group (`sporing` ≈L5287–5760, the completion layer
/// ≈L7294, `sheetHjelp` ≈L7000–7130, `levert` ≈L5881 in
/// `Ærend Kunde Bergen.dc.html`). AGIL-CONTRACT §3.2: class `SporingCopy`,
/// keys `a1_sporing_*`, NO and EN. The spec §7 key
/// `order_status_finding_courier` is used verbatim (contract §3.4).
abstract final class SporingCopy {
  static bool get _en => resolveSelectedLanguage() == 'en';
  static String _t(String no, String en) => _en ? en : no;

  // ── top line ────────────────────────────────────────────────────────────
  static String a1_sporing_live(String stadie) => languages.ops_sporing_live(stadie);
  static String get order_status_finding_courier => languages.order_status_finding_courier;
  static String a1_sporing_om_min(int n) => languages.ops_sporing_om_min(n);
  static String get a1_sporing_kommer => languages.ops_sporing_kommer;
  static String get a1_sporing_klar_naa => languages.ops_sporing_klar_naa;
  static String a1_sporing_klar_kl(String t) => languages.ops_sporing_klar_kl(t);
  static String a1_sporing_hentes_hos(String s) => languages.ops_sporing_hentes_hos(s);
  static String get a1_sporing_star_klar => languages.ops_sporing_star_klar;
  static String get a1_sporing_hentet_takk => languages.ops_sporing_hentet_takk;
  static String get a1_sporing_butikken_paa_vei => languages.ops_sporing_butikken_paa_vei;
  static String a1_sporing_levert_av(String s) => languages.ops_sporing_levert_av(s);
  static String a1_sporing_leveres_av(String s) => languages.ops_sporing_leveres_av(s);

  /// Partner Self-Delivery v2.1 §9: an Ærend courier took over the store's delivery; said once for the order.
  static String get budTarOver => languages.ops_sporing_bud_tar_over;
  static String get a1_sporing_levert_for_tiden => languages.ops_sporing_levert_for_tiden;
  static String a1_sporing_levert_min_for(int m) => _t('Levert · ${minutterOrd(m)} før tiden', 'Delivered · ${minutterOrd(m)} early');
  static String get a1_sporing_avbestilt => languages.ops_sporing_avbestilt;

  /// 03 test pass (CUS-A24): «Avbestilt» with the reason as written and, for a paid order, «Refusjon er startet».
  static String avbestiltLinje(String? grunn, String? refusjon) {
    String setning(String t) => RegExp(r'[.!?…]$').hasMatch(t) ? t : '$t.';
    final deler = [
      if (grunn != null && grunn.trim().isNotEmpty) setning(grunn.trim()) else a1_sporing_avbestilt,
      if (refusjon != null && refusjon.trim().isNotEmpty) refusjon.trim(),
    ];
    return deler.join(' ');
  }

  /// 03 test pass (C1): the store has said «Klar» on a delivery order.
  /// [budPaa] false: no courier has taken the order yet (dispatch is still looking), so nobody is «collecting it now».
  static String klarLinje(bool partner, String? store, {bool budPaa = true}) {
    final s = store ?? _t('butikken', 'the shop');
    if (partner) return _t('Maten er klar. $s kjører den ut om litt.', 'The food is ready. $s drives it out shortly.');
    return budPaa
        ? _t('Maten er klar hos $s — budet henter den nå.', 'The food is ready at $s — the courier is collecting it now.')
        : _t('Maten er klar hos $s — vi finner et bud som henter den.', 'The food is ready at $s — we are finding a courier to collect it.');
  }
  /// The counter scene's bubble for a delivery order the store has made ready (the bag waits in the counter).
  static String klarBoble({required bool partner, required bool budPaa, String? store}) => partner
      ? _t('Posen står klar. ${store ?? 'Butikken'} kjører snart.', 'The bag is ready. ${store ?? 'The shop'} drives it out soon.')
      : budPaa
      ? _t('Posen står klar. Budet henter den.', 'The bag is ready. The courier is collecting it.')
      : _t('Posen står klar. Vi finner et bud.', 'The bag is ready. We are finding a courier.');
  static String a1_sporing_gave_venter(String navn) => languages.ops_sporing_gave_venter(navn);

  // ── Dispatch v1: before pickup, courier before kitchen (spec v2.2 §15.1–15.2, Annex A.1; `ops_dispatch_*`) ──
  /// held: «Budet er booket. {butikk} begynner på maten {kl}, så den er fersk når budet kommer.»
  static String dsp_held(String butikk, String kl) => languages.ops_dispatch_track_held(butikk, kl);

  /// assigned, stage Bekreftet: «{butikk} har fått bestillingen.»
  static String dsp_har_bestillingen(String butikk) => languages.ops_dispatch_track_has_order(butikk);

  /// assigned, stage Tilberedes: «{butikk} lager maten. Et bud er klart til å hente den.»
  static String dsp_bud_klart(String butikk) => languages.ops_dispatch_track_assigned(butikk);

  /// assigned and the food ready (no spec line of its own; the two halves of A.1's lines, see the step report).
  static String get dsp_klar_bud_klart => languages.ops_dispatch_track_ready_assigned;

  /// The courier fell away: «{butikk} lager maten. Vi finner et nytt bud.» / «Maten er klar. Vi finner et nytt bud.»
  static String dsp_nytt_bud(String butikk) => languages.ops_dispatch_track_new_courier(butikk);
  static String get dsp_nytt_bud_klar => languages.ops_dispatch_track_new_courier_ready;

  /// The chip «Maten er klar».
  static String get dsp_chip_maten_klar => languages.ops_dispatch_chip_food_ready;

  // ── Dispatch v1.1: the courier phase on this screen (customer guide §5; `ops_dispatch_*`) ──────────────────────
  /// The pill and «Ordrestatus» after the call-off: «Avlyst».
  static String get dsp_avlyst_pille => languages.ops_dispatch_status_called_off;

  /// Ægil after the call-off: «Vi fant ikke bud. Du er ikke belastet.»
  static String get dsp_avlyst_aegil => languages.ops_dispatch_none_aegil;

  /// Kassen's toast after «Avbryt bestillingen»: «Bestillingen er avbrutt. Du er ikke belastet.»
  static String get dsp_avbrutt_toast => languages.ops_dispatch_cancelled_toast;

  // ── Dispatch v3 Step 7: no courier yet, «Jeg henter selv» (customer guide §5, §10; `ops_dispatch_*`) ──────────
  /// The card: «Vi har ikke funnet et bud ennå» / «Ny tid: {vindu}. Beklager at det tar tid.»
  static String get dsp_ingen_bud_tittel => languages.ops_dispatch_no_courier_title;
  static String dsp_ingen_bud_linje(String vindu) => languages.ops_dispatch_no_courier_line(vindu);

  /// The card's keys and link: «Jeg henter selv», «Greit», «Kontakt kundeservice».
  static String get dsp_jeg_henter_selv => languages.ops_dispatch_collect_instead;
  static String get dsp_greit => languages.ops_dispatch_ok;
  static String get dsp_kundeservice => languages.ops_dispatch_contact_support;

  /// The chip beside the time block: «Ny tid».
  static String get dsp_chip_ny_tid => languages.ops_dispatch_chip_new_time;

  /// Ægil: «Vi har ikke funnet et bud ennå. Jeg sier fra med en gang et bud har tatt turen.»
  static String get dsp_ingen_bud_aegil => languages.ops_dispatch_no_courier_aegil;

  /// The kitchen bubble: «Maten lages. Vi leter fortsatt etter et bud.» / «Maten er klar. Nå venter vi bare på et bud.»
  static String get dsp_kjokken_leter => languages.ops_dispatch_kitchen_still_looking;
  static String get dsp_kjokken_venter => languages.ops_dispatch_kitchen_waiting;

  /// Ægil after «Jeg henter selv» before «Klar»: «Du henter selv hos {butikk}. Du betaler ikke for levering.»
  static String dsp_henter_selv(String butikk) => languages.ops_dispatch_collect_aegil(butikk);

  /// Dispatch v1.1 (customer guide §6; plan Step 4.1): ONE rule for the three places — the badge in
  /// «Bestillingsdetaljer» ([merke]), the heading ([overskrift]) and the badge ([sammendrag]) in «Ordresammendrag».
  /// [navn] is the method («Vipps», «Kort», «Apple Pay»; null when unknown), [klokke] today's time (the order's), used
  /// when the server's badge carries none. No badge from the server: today's «Betalt» texts.
  ///
  /// | state | badge | heading | summary badge |
  /// |---|---|---|---|
  /// | reserved | «Reservert» | «Reservert med Vipps» | «Reservert 18:04» |
  /// | paid | «Betalt» | «Betalt med Vipps» | «Betalt 18:04» |
  /// | not_charged | «Ikke belastet» | «Vipps» | «Ikke belastet» |
  static ({String merke, String overskrift, String sammendrag}) betaling(BetalingMerke m, {String? navn, required String klokke}) {
    // Review R-K K4/K8: the time is the payment time (guide §6: «Reservert 18:04» and later «Betalt 18:04» are the same
    // moment), in Oslo time as every dispatch clock (CONTRACT-V1). The server's `at` for «paid» is the capture.
    final kl = m.at == null || m.tilstand == BetalingTilstand.betalt ? klokke : DispatchTid.klokke(m.at!);
    final medOrd = navn == null ? null : (navn == 'Vipps' || navn.contains('Pay') ? navn : navn.toLowerCase());
    return switch (m.tilstand) {
      BetalingTilstand.reservert => (
        merke: languages.ops_kasse_reservert,
        overskrift: medOrd == null ? languages.ops_kasse_reservert : languages.ops_pay_reserved_with(medOrd),
        sammendrag: languages.ops_pay_reserved_at(kl),
      ),
      BetalingTilstand.ikkeBelastet => (
        merke: languages.ops_pay_not_charged,
        overskrift: navn ?? a1_sporing_betaling,
        sammendrag: languages.ops_pay_not_charged,
      ),
      BetalingTilstand.betalt || null => (
        merke: a1_sporing_betalt_ord,
        overskrift: navn == null ? a1_sporing_betalt_ord : a1_sporing_betalt_med(navn),
        sammendrag: a1_sporing_betalt_kl(klokke),
      ),
    };
  }

  /// «18:04» in the phone's time (as the order sheet's other times).
  static String spKlokkeLokal(DateTime t) {
    final l = t.toLocal();
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }

  // ── stages ──────────────────────────────────────────────────────────────
  static List<String> stages(bool pickup) => pickup
      ? [_t('Bekreftet', 'Confirmed'), _t('Tilberedes', 'Preparing'), _t('Klar for henting', 'Ready for pickup'), _t('Hentet', 'Picked up')]
      : [_t('Bekreftet', 'Confirmed'), _t('Tilberedes', 'Preparing'), _t('På vei', 'On its way'), _t('Levert', 'Delivered')];

  /// V1 Step 9 (English sweep): the server's `stage_label` is Norwegian only (`CustomerTrackingReadModel::LABELS`
  /// and its «Klar · …» / «Avbestilt» labels). Norwegian shows it as sent; English shows the app's own words for
  /// the labels the server knows, else the step's name by [stage]. An empty label stays empty (the caller's fallback).
  static String stadieEtikett(String serverLabel, {required int stage, required bool pickup}) {
    final l = serverLabel.trim();
    if (!_en || l.isEmpty) return serverLabel;
    final kjent = switch (l) {
      'Bekreftet' => 'Confirmed',
      'Tilberedes' => 'Preparing',
      'På vei' => 'On its way',
      'Levert' => 'Delivered',
      'Klar for henting' => 'Ready for pickup',
      'Hentet' => 'Picked up',
      'Avbestilt' => 'Cancelled',
      'Klar' => 'Ready',
      'Klar · budet henter' => 'Ready · courier collecting',
      'Klar · finner bud' => 'Ready · finding a courier',
      'Klar · butikken kjører snart' => 'Ready · the shop delivers soon',
      _ => null,
    };
    if (kjent != null) return kjent;
    final navn = stages(pickup);
    return navn[stage.clamp(0, navn.length - 1)];
  }

  static String a1_sporing_steg(int n, int of) => languages.ops_sporing_steg(n, of);
  static String a1_sporing_pluss_poeng(int n) => languages.ops_sporing_pluss_poeng(n);

  // ── Ægil-veileder ───────────────────────────────────────────────────────
  static String get a1_sporing_aegil => languages.ops_sporing_aegil;
  static String get a1_sporing_aegil_folger => languages.ops_sporing_aegil_folger;
  static String a1_sporing_neste(String navn) => languages.ops_sporing_neste(navn);
  static String get a1_sporing_oppdrag_fullfort => languages.ops_sporing_oppdrag_fullfort;
  static String get a1_sporing_finner_bud_hint => languages.ops_sporing_finner_bud_hint;

  /// Ægil's lines per stage (Launch L19409–19427): first person, with the
  /// store, the street, the minutes left, the pickup name and the window
  /// when they are known.
  static List<String> lines(bool pickup, {bool kode = false, bool partner = false, bool bike = true, String? store, String? gate, int? minutter, String? navn, String? vindu, String? klokke}) {
    final s = store ?? _t('butikken', 'the shop');
    final min = minutter == null ? '' : ' ${_minutter(minutter)} ${_t('til', 'to')} ${gate ?? _t('deg', 'you')}.';
    if (pickup) {
      return [
        _t('Jeg rodde inn til Bryggen og leverte bestillingen. Kokken hos $s leser den nå.', 'I rowed in and delivered the order. The kitchen at $s is reading it now.'),
        _t('Du kan gå ut døren nå — maten er snart klar.', 'You can head out now — the food is nearly ready.'),
        _t(
          'Maten er ferdig! Hent den i disken hos $s${gate == null ? '' : ', $gate'}${kode ? ' — vis koden din' : navn == null ? '' : ' — si «$navn»'}.',
          'The food is ready! Pick it up at the counter at $s${gate == null ? '' : ', $gate'}${kode ? ' — show your code' : navn == null ? '' : ' — say «$navn»'}.',
        ),
        _t('Hentet${klokke == null ? '' : ' $klokke'}. Håper det smaker.', 'Picked up${klokke == null ? '' : ' $klokke'}. Enjoy.'),
      ];
    }
    if (partner) {
      return [
        _t('Bestillingen er hos $s. Kokken leser den nå — de leverer selv i kveld.', 'The order is with $s. The kitchen is reading it — they deliver themselves tonight.'),
        _t('Kokken har satt i gang. $s kjører den ut selv når den er klar.', 'The kitchen has started. $s drives it out when it is ready.'),
        _t('$s er på vei med bestillingen.${vindu == null ? '' : ' De regner med $vindu.'}', '$s is on its way with the order.${vindu == null ? '' : ' They expect $vindu.'}'),
        _t('Levert av $s. Håper det smaker.', 'Delivered by $s. Enjoy.'),
      ];
    }
    return [
      _t('Jeg rodde inn til Bryggen og leverte bestillingen. Kokken hos $s leser den nå.', 'I rowed in and delivered the order. The kitchen at $s is reading it now.'),
      _t('Kokken har satt i gang — grillen står på og maten steker.', 'The kitchen has started — the grill is on and the food is sizzling.'),
      bike ? _t('Jeg sykler fra $s nå.$min', 'I am cycling from $s now.$min') : _t('Jeg kjører fra $s nå.$min', 'I am driving from $s now.$min'),
      _t('Levert. Håper det smaker.', 'Delivered. Enjoy.'),
    ];
  }

  /// «fire minutter» — the small numbers in words, as the prototype says them.
  static String minutterOrd(int n) => _minutter(n).toLowerCase().replaceFirst(RegExp(r'^\w'), _minutter(n)[0].toLowerCase());

  /// «Fire minutter» — capitalised, for the start of a sentence.
  static String _minutter(int n) {
    const no = ['Null', 'Ett', 'To', 'Tre', 'Fire', 'Fem', 'Seks', 'Sju', 'Åtte', 'Ni', 'Ti', 'Elleve', 'Tolv'];
    const en = ['Zero', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten', 'Eleven', 'Twelve'];
    if (n >= 0 && n < no.length) return _t('${no[n]} ${n == 1 ? 'minutt' : 'minutter'}', '${en[n]} ${n == 1 ? 'minute' : 'minutes'}');
    return _t('$n minutter', '$n minutes');
  }

  // ── stage cards ─────────────────────────────────────────────────────────
  static String get a1_sporing_mottatt => languages.ops_sporing_mottatt;
  static String get a1_sporing_tilberedes_kicker => languages.ops_sporing_tilberedes_kicker;
  static String get a1_sporing_paa_komfyren => languages.ops_sporing_paa_komfyren;
  static String a1_sporing_min_igjen(int m) => languages.ops_sporing_min_igjen(m);
  static String get a1_sporing_klar_kicker => languages.ops_sporing_klar_kicker;
  static String a1_sporing_disken(String navn) => languages.ops_sporing_disken(navn);
  static String get a1_sporing_vis_veien => languages.ops_sporing_vis_veien;
  static String get a1_sporing_forseglet => languages.ops_sporing_forseglet;
  static String get a1_sporing_ankommer_om => languages.ops_sporing_ankommer_om;
  static String get a1_sporing_haaper => languages.ops_sporing_haaper;
  static String get a1_sporing_spart_tid => languages.ops_sporing_spart_tid;
  static String get a1_sporing_kart_kommer => languages.ops_sporing_kart_kommer;
  static String get a1_sporing_ingen_kart_partner => languages.ops_sporing_ingen_kart_partner;

  // ── Avslutt ─────────────────────────────────────────────────────────────
  static String get a1_sporing_avslutt => languages.ops_sporing_avslutt;
  static String get a1_sporing_fjordfiske => languages.ops_sporing_fjordfiske;
  static String get a1_sporing_mens_du_venter => languages.ops_sporing_mens_du_venter;
  static String get a1_sporing_sammendrag => languages.ops_sporing_sammendrag;
  static String get a1_sporing_detaljer => languages.ops_sporing_detaljer;
  static String get a1_sporing_hjelp => languages.ops_sporing_hjelp;

  // ── completion layer ────────────────────────────────────────────────────
  static String get a1_sporing_bankid => languages.ops_sporing_bankid;
  static String get a1_sporing_kode_tittel => languages.ops_sporing_kode_tittel;
  static String get a1_sporing_kode_under => languages.ops_sporing_kode_under;
  static String get a1_sporing_kode_offline => languages.ops_sporing_kode_offline;
  static String get a1_sporing_kode_no_door => languages.ops_sporing_kode_no_door;
  static String get a1_sporing_kode_laast => languages.ops_sporing_kode_laast;
  static String get a1_sporing_kode_bekreftet => languages.ops_sporing_kode_bekreftet;
  static String reasonCopy(String key) {
    switch (key) {
      case 'a1_sporing_kode_reason_value':
        return _t('Denne leveringen har høy verdi, så vi ber om kode ved døren.', 'This delivery is high value, so we ask for a code at the door.');
      case 'a1_sporing_kode_reason_age_restricted':
        return _t('Varene har aldersgrense, så budet må sjekke kode ved levering.', 'The goods are age restricted, so the courier checks a code at delivery.');
      case 'a1_sporing_kode_reason_customer_choice':
        return _t('Du har valgt kode ved levering.', 'You chose a code at delivery.');
      case 'a1_sporing_kode_reason_pickup':
        return _t('Vis koden i disken når du henter.', 'Show the code at the counter when you collect.');
      case 'a1_sporing_kode_reason_business':
        return _t('Levering til bedriftsadresse krever kode.', 'Delivery to a business address needs a code.');
      default:
        return _t('Vi ber om kode ved døren på denne leveringen.', 'We ask for a code at the door on this delivery.');
    }
  }

  static String a1_sporing_valg_tittel(String butikk) => languages.ops_sporing_valg_tittel(butikk);
  static String get a1_sporing_valg_line => languages.ops_sporing_valg_line;
  static String get a1_sporing_vent => languages.ops_sporing_vent;
  static String get a1_sporing_avbestill => languages.ops_sporing_avbestill;
  static String get a1_sporing_venter => languages.ops_sporing_venter;
  static String get a1_sporing_refundert => languages.ops_sporing_refundert;
  static String get a1_sporing_uten_nett => languages.ops_sporing_uten_nett;

  // ── notifications (store-delivered variant) ─────────────────────────────
  static String get a1_sporing_notif_store_on_the_way => languages.ops_sporing_notif_store_on_the_way;
  static String get a1_sporing_notif_store_delivered => languages.ops_sporing_notif_store_delivered;

  // ── Hjelp ───────────────────────────────────────────────────────────────
  static String a1_sporing_hjelp_ring(String rolle) => languages.ops_sporing_hjelp_ring(rolle);
  static String a1_sporing_hjelp_melding(String rolle) => languages.ops_sporing_hjelp_melding(rolle);
  static String get a1_sporing_hjelp_ring_kort => languages.ops_sporing_hjelp_ring_kort;
  static String get a1_sporing_hjelp_send => languages.ops_sporing_hjelp_send;
  static String a1_sporing_hjelp_kort_bud(int min, String siden, String rating) => languages.ops_sporing_hjelp_kort_bud(min, siden, rating);
  static String get a1_sporing_hjelp_kort_bud_enkel => languages.ops_sporing_hjelp_kort_bud_enkel;
  static String get a1_sporing_hjelp_kort_butikk => languages.ops_sporing_hjelp_kort_butikk;
  static String get a1_sporing_hjelp_vanlige => languages.ops_sporing_hjelp_vanlige;
  static String get a1_sporing_hjelp_dor => languages.ops_sporing_hjelp_dor;
  static String get a1_sporing_hjelp_dor_line => languages.ops_sporing_hjelp_dor_line;
  static String get a1_sporing_hjelp_mangler => languages.ops_sporing_hjelp_mangler;
  static String get a1_sporing_hjelp_mangler_line => languages.ops_sporing_hjelp_mangler_line;
  static String get a1_sporing_hjelp_kundeservice => languages.ops_sporing_hjelp_kundeservice;
  static String get a1_sporing_hjelp_kundeservice_line => languages.ops_sporing_hjelp_kundeservice_line;
  static String get a1_sporing_ring_kobler => languages.ops_sporing_ring_kobler;
  static String get a1_sporing_ring_maskert => languages.ops_sporing_ring_maskert;
  static String get a1_sporing_ring_ingen => languages.ops_sporing_ring_ingen;
  static String get a1_sporing_demp => languages.ops_sporing_demp;
  static String get a1_sporing_avslutt_samtale => languages.ops_sporing_avslutt_samtale;
  static String get a1_sporing_hoyttaler => languages.ops_sporing_hoyttaler;
  static String get a1_sporing_tilbake => languages.ops_sporing_tilbake;
  static String get a1_sporing_aktiv => languages.ops_sporing_aktiv;
  static String get a1_sporing_skriver => languages.ops_sporing_skriver;
  static String get a1_sporing_meld_hint => languages.ops_sporing_meld_hint;
  static String get a1_sporing_send => languages.ops_sporing_send;
  static List<String> get a1_sporing_hurtig => _en ? const ['Ring on the door', 'Leave it at the door', 'I am 2 min late'] : const ['Ring på', 'Sett den utenfor døra', 'Jeg er 2 min sen'];
  static String a1_sporing_dor_tittel(String navn) => languages.ops_sporing_dor_tittel(navn);
  static String get a1_sporing_lev_adresse => languages.ops_sporing_lev_adresse;
  static String get a1_sporing_veibeskrivelse => languages.ops_sporing_veibeskrivelse;
  static String get a1_sporing_dor_hint => languages.ops_sporing_dor_hint;
  static String a1_sporing_send_til(String navn) => languages.ops_sporing_send_til(navn);
  static String a1_sporing_ring_navn(String navn) => languages.ops_sporing_ring_navn(navn);
  static String get a1_sporing_skriv_selv => languages.ops_sporing_skriv_selv;
  static String get a1_sporing_hva_mangler => languages.ops_sporing_hva_mangler;
  static String get a1_sporing_mangler_line => languages.ops_sporing_mangler_line;
  static String get a1_sporing_mangler_refusjon => languages.ops_sporing_mangler_refusjon;
  static String a1_sporing_meld_mangler(int n) => _t(n == 0 ? 'Velg det som mangler' : 'Meld $n som mangler', n == 0 ? 'Pick what is missing' : 'Report $n missing');
  static String get a1_sporing_ks_tittel => languages.ops_sporing_ks_tittel;
  static String get a1_sporing_ks_line => languages.ops_sporing_ks_line;
  static String get a1_sporing_ks_chat => languages.ops_sporing_ks_chat;
  static String get a1_sporing_ks_chat_line => languages.ops_sporing_ks_chat_line;
  static String get a1_sporing_ks_ring => languages.ops_sporing_ks_ring;
  static String get a1_sporing_ks_ring_line => languages.ops_sporing_ks_ring_line;
  static String a1_sporing_ks_ordre(String nr) => languages.ops_sporing_ks_ordre(nr);
  static String get a1_sporing_ks_nummer => languages.ops_sporing_ks_nummer;
  static String get a1_sporing_sendt_tittel => languages.ops_sporing_sendt_tittel;
  static String a1_sporing_sendt_tekst(String rolle) => languages.ops_sporing_sendt_tekst(rolle);
  static String get a1_sporing_meldt_tittel => languages.ops_sporing_meldt_tittel;
  static String get a1_sporing_ferdig => languages.ops_sporing_ferdig;
  static String get a1_sporing_butikken => languages.ops_sporing_butikken;
  static String get a1_sporing_bud => languages.ops_sporing_bud;
  static String get a1_sporing_Butikken => languages.ops_sporing_Butikken;
  static String get a1_sporing_Budet => languages.ops_sporing_Budet;

  // ── Levert ──────────────────────────────────────────────────────────────
  static String get a1_sporing_levert_punkt => languages.ops_sporing_levert_punkt;
  static String get a1_sporing_poeng_for_ordren => languages.ops_sporing_poeng_for_ordren;
  static String a1_sporing_liga_gap(int n, int plass) => languages.ops_sporing_liga_gap(n, plass);
  static String a1_sporing_forste_gang(int n, String butikk) => languages.ops_sporing_forste_gang(n, butikk);
  static String get a1_sporing_en_gang => languages.ops_sporing_en_gang;
  static String a1_sporing_levert_til_deg(String hvem) => languages.ops_sporing_levert_til_deg(hvem);
  static String a1_sporing_levert_til_deg_uten(String hvem) => languages.ops_sporing_levert_til_deg_uten(hvem);
  static String a1_sporing_takk(String navn) => languages.ops_sporing_takk(navn);
  static String get a1_sporing_hvordan => languages.ops_sporing_hvordan;
  static String get a1_sporing_takk_vurdering => languages.ops_sporing_takk_vurdering;
  static String get a1_sporing_noe_galt => languages.ops_sporing_noe_galt;
  static String get a1_sporing_ikke_funnet => languages.ops_sporing_ikke_funnet;

  /// V1-NET-04: no tracking yet and the read failed on the way (offline, 5xx) — not «Fant ikke bestillingen».
  static String get v1_sporing_feil_title => _t('Fikk ikke hentet bestillingen', 'Could not load your order');
  static String get v1_sporing_feil_text => _t('Sjekk nettet. Vi prøver igjen av oss selv.', 'Check your connection. We keep trying.');
  static String get v1_sporing_feil_cta => _t('Prøv igjen', 'Try again');
  static String get a1_sporing_laster => languages.ops_sporing_laster;

  // ── demo panel ──────────────────────────────────────────────────────────
  static String get a1_sporing_demo_ny => languages.ops_sporing_demo_ny;
  static String get a1_sporing_demo_neste => languages.ops_sporing_demo_neste;
  static String get a1_sporing_demo_usett => languages.ops_sporing_demo_usett;
  static String get a1_sporing_demo_kode_ok => languages.ops_sporing_demo_kode_ok;
  static String get a1_sporing_demo_pin_feil => languages.ops_sporing_demo_pin_feil;
  static String get a1_sporing_demo_offline => languages.ops_sporing_demo_offline;

  // ── Launch (Step 8): the scene screen, the sheets and Levert ────────────
  static String get a1_sporing_live_ord => 'LIVE';
  static String get a1_sporing_tilbake_knapp => _t('Tilbake', 'Back');
  static String get a1_sporing_hjelp_knapp => _t('Hjelp', 'Help');
  static String a1_sporing_levert_av_label(String s) => _t('Levert av $s', 'Delivered by $s');
  static String get a1_sporing_mottatt_stempel => 'MOTTATT';
  static String get a1_sporing_klar_stempel => 'KLAR';
  static String get a1_sporing_tilberedes_stempel => 'TILBEREDES';
  static String a1_sporing_kl_stempel(String t) => _t('kl. $t', 'at $t');
  static String get a1_sporing_koker => _t('Det koker greit her på kjøkkenet, men jeg er i rute!', 'It is busy in the kitchen, but I am on schedule!');
  static String get a1_sporing_hentet_boble => _t('Hentet! Takk for at du kom innom. Håper det smaker.', 'Collected! Thanks for coming by. Enjoy.');
  static String get a1_sporing_i_disken_kode => _t('Den står i disken. Vis koden din, så får du den.', 'It is at the counter. Show your code and it is yours.');
  static String a1_sporing_i_disken_si(String navn) => _t('Den står i disken. Si «$navn» så får du den.', 'It is at the counter. Say «$navn» and it is yours.');
  static String get a1_sporing_ankommer => _t('Ankommer om', 'Arriving in');
  /// V1-SPO-06: the help sheet's courier line («4 min unna»).
  static String a1_sporing_min_unna(int min) => _t('$min min unna', '$min min away');
  /// V1-SPO-05: the label over «Straks» (no «om»).
  static String get a1_sporing_ankommer_straks => _t('Ankommer', 'Arriving');
  static String a1_sporing_km_igjen(String km) => _t('$km km igjen', '$km km left');
  // Battery plan Step 7 (courier battery spec §4.3): the courier's position is older than 30 s.
  static String a1_sporing_sist_oppdatert(int sek) => sek < 60
      ? _t('Sist oppdatert for $sek s siden', 'Last updated $sek s ago')
      : _t('Sist oppdatert for ${sek ~/ 60} min siden', 'Last updated ${sek ~/ 60} min ago');
  static String get a1_sporing_hjem_etikett => _t('hjem', 'home');
  static String get a1_sporing_god_appetitt => _t('God appetitt!', 'Enjoy your meal!');
  static String get a1_sporing_haaper_smaker => _t('Håper det smaker.', 'Hope it tastes good.');
  static String get a1_sporing_levert_haaper => _t('Levert.\nHåper det smaker.', 'Delivered.\nHope it tastes good.');
  static String get a1_sporing_spart => 'SPART TID';
  static String a1_sporing_steg_av(int n, int of) => _t('Steg $n av $of', 'Step $n of $of');
  static String get a1_sporing_folger => _t('· følger ærendet ditt', '· following your errand');
  static String a1_sporing_neste_poeng(String navn, int poeng) => _t('Neste: $navn · +$poeng poeng', 'Next: $navn · +$poeng points');
  static String get a1_sporing_fullfort => _t('Oppdrag fullført', 'Errand complete');
  static String a1_sporing_fullfort_poeng(int poeng) => _t('Oppdrag fullført · +$poeng poeng totalt', 'Errand complete · +$poeng points in all');
  static String get a1_sporing_avslutt_bestillingen => _t('Avslutt bestillingen', 'Finish the order');
  static String get a1_sporing_mens_du_venter_kort => _t('mens du venter', 'while you wait');
  // «Fjordløpet · flis» (design latest, device report 2026-11-30).
  static String get a1_sporing_lopet_poeng => _t('Tjen Ærend-poeng', 'Earn Ærend points');
  static String get a1_sporing_lopet_premier => _t('Vinn ukens premier', 'Win this week’s prizes');
  static String get a1_sporing_lopet_aria =>
      _t('Fjordløpet · spill mens du venter, tjen Ærend-poeng og vinn premier', 'Fjordløpet · play while you wait, earn Ærend points and win prizes');
  static String get a1_sporing_vis_veien_knapp => _t('Vis veien', 'Show the way');
  static String a1_sporing_min_aa_gaa(String adr, int min) => _t('$adr · $min min å gå', '$adr · $min min walk');
  static String get a1_sporing_chat_bud => _t('Chat med budet', 'Chat with the courier');
  static String get a1_sporing_ring_butikken => _t('Ring butikken', 'Call the shop');
  // The Bestillingsdetaljer sheet.
  static String get a1_sporing_ordresammendrag => _t('Ordresammendrag', 'Order summary');
  static String get a1_sporing_bestillingsdetaljer => _t('Bestillingsdetaljer', 'Order details');
  static String a1_sporing_ordre_over(String kode, String modus) => _t('Ordre $kode · $modus', 'Order $kode · $modus');
  static String get a1_sporing_levering_ord => _t('levering', 'delivery');
  static String get a1_sporing_henting_ord => _t('henting', 'pickup');
  static String get a1_sporing_leveres_til => _t('Leveres til', 'Delivered to');
  static String get a1_sporing_hentes_hos_stor => _t('Hentes hos', 'Picked up at');
  static String get a1_sporing_ring_paa => _t('Ring på', 'Ring the bell');
  static String a1_sporing_ring_paa_hos(String navn) => _t('Ring på hos $navn', 'Ring the bell at $navn');
  static String a1_sporing_du_henter(String navn) => _t('Du henter i disken · si «$navn»', 'You pick up at the counter · say «$navn»');
  static String get a1_sporing_bestilling_stor => _t('Bestilling', 'Order');
  static String a1_sporing_varer(int n) => _t('$n ${n == 1 ? 'vare' : 'varer'}', '$n ${n == 1 ? 'item' : 'items'}');
  static String get a1_sporing_se_alt => _t('Se alt', 'See all');
  static String get a1_sporing_betalt_med_vipps => _t('Betalt med Vipps', 'Paid with Vipps');
  static String a1_sporing_betalt_med(String hva) => _t('Betalt med ${hva == 'Vipps' || hva.contains('Pay') ? hva : hva.toLowerCase()}', 'Paid with $hva');
  static String a1_sporing_betalt_kl(String t) => _t('Betalt $t', 'Paid $t');
  static String get a1_sporing_kvittering => _t('Kvittering', 'Receipt');
  static String get a1_sporing_klar_knapp => _t('Klar', 'Done');
  static String get a1_sporing_ordrestatus => _t('Ordrestatus', 'Order status');
  static String get a1_sporing_din_bestilling => _t('Din bestilling', 'Your order');
  static String get a1_sporing_totalsum => _t('Totalsum', 'Total');
  static String get a1_sporing_betaling => _t('Betaling', 'Payment');
  static String get a1_sporing_betalt_ord => _t('Betalt', 'Paid');
  static String get a1_sporing_butikken_tittel => _t('Butikken', 'The shop');
  static String get a1_sporing_ordrenummer => _t('Ordrenummer', 'Order number');
  static String get a1_sporing_aerend_id => 'Ærend-ID';
  static String get a1_sporing_tidsstempel => _t('Tidsstempel', 'Timestamp');
  static String get a1_sporing_kvittering_stor => _t('Kvittering', 'Receipt');
  static String get a1_sporing_meg_bestillinger => _t('Meg · Bestillinger', 'Me · Orders');
  static String get a1_sporing_kontakt_kundeservice => _t('Kontakt kundeservice', 'Contact customer service');
  static String get a1_sporing_kvittering_feil => _t('Kvitteringen kan ikke lages akkurat nå', "The receipt can't be made right now");
  static String a1_sporing_kvittering_sendt(String epost) => _t('Kvittering sendt til $epost', 'Receipt sent to $epost');
  // Levert.
  static String a1_sporing_min_for_tiden(String t, int m) => _t('$t · ${minutterOrd(m)} før tiden', '$t · ${minutterOrd(m)} early');
  static String a1_sporing_balansen(String n) => _t('Balansen din: $n poeng', 'Your balance: $n points');
  static String get a1_sporing_poeng_ord => _t('poeng', 'points');
  static String get a1_sporing_takk_til_budet => _t('Takk til budet', 'Thank the courier');
  static String a1_sporing_tips_linje(String navn) =>
      _t('$navn får hele beløpet, med én gang. Frivillig og aldri forventet.', '$navn gets the whole amount, right away. Voluntary and never expected.');
  static String a1_sporing_tips_til(String navn) => _t('100 % til $navn', '100 % to $navn');
  static String a1_sporing_tips_sendt(int kr, String navn) => _t('Tips $kr kr sendt til $navn', 'Tip $kr kr sent to $navn');
  static String get a1_sporing_ikke_naa => _t('Ikke nå', 'Not now');
  static String get a1_sporing_hvordan_gikk_leveringen => _t('Hvordan gikk leveringen?', 'How did the delivery go?');
  static String a1_sporing_ett_trykk(String butikk, String navn) => _t('Ett trykk. Går til $butikk og $navn, aldri til andre kunder.', 'One tap. Goes to $butikk and $navn, never to other customers.');
  static String get a1_sporing_alt_stemte => _t('Alt stemte', 'Everything was right');
  static String get a1_sporing_noe_var_galt => _t('Noe var galt', 'Something was wrong');
  static String get a1_sporing_takk_sendt => _t('Takk · sendt', 'Thanks · sent');
  static String get a1_sporing_ks_hei => _t('Hei, dette er Ærend i Bergen. Vi har mottatt saken. Hva kan vi hjelpe med?', 'Hi, this is Ærend in Bergen. We have received the case. How can we help?');
  static String get a1_sporing_ks_ordre_for => _t('Ordre ', 'Order ');
  static String get a1_sporing_ks_ordre_hale => _t(' er allerede lagt ved, så du slipper å forklare.', ' is already attached, so you need not explain.');
  static String a1_sporing_lokalt(String butikk, int n) =>
      _t('Du støttet en lokal butikk i Bergen — ditt $n. lokale ærend denne måneden.', 'You supported a local shop in Bergen — your $n. local errand this month.');
  static String get a1_sporing_levert_poeng_toast => _t('Levert · poeng lagt til', 'Delivered · points added');
  // Help sheet (Launch wording).
  /// «sykler» / «sykler siden mars» (courier.since; the year when not this year).
  static String a1_sporing_sykler_siden(DateTime? siden) {
    if (siden == null) return _t('sykler', 'cycles');
    const no = ['januar', 'februar', 'mars', 'april', 'mai', 'juni', 'juli', 'august', 'september', 'oktober', 'november', 'desember'];
    const en = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
    final aar = siden.year == DateTime.now().year ? '' : ' ${siden.year}';
    return _t('sykler siden ${no[siden.month - 1]}$aar', 'cycling since ${en[siden.month - 1]}$aar');
  }
  static String a1_sporing_er_budet(String navn) => _t('$navn er budet ditt', '$navn is your courier');
  /// The contact card while the store has the order (`contact.message_target` = store: before pickup, no courier yet).
  static String a1_sporing_har_bestillingen(String butikk) => _t('$butikk har bestillingen din', '$butikk has your order');
  static String a1_sporing_leverer_selv(String s) => _t('$s leverer selv', '$s delivers itself');
  static String get a1_sporing_ring_kort => _t('Ring', 'Call');
  static String get a1_sporing_send_melding => _t('Send melding', 'Send a message');
  static String get a1_sporing_feil_vare => _t('Feil vare', 'Wrong item');
  static String get a1_sporing_fikk_noe_annet => _t('Fikk noe annet', 'Got something else');
  static String get a1_sporing_kom_aldri => _t('Kom aldri', 'Never arrived');
  static String get a1_sporing_staar_som_levert => _t('Står som levert', 'Marked as delivered');
  static String get a1_sporing_snakk_med => _t('Snakk med Ærend i Bergen', 'Talk to Ærend in Bergen');
  static String get a1_sporing_ks_aapent => _t('Kundeservice · åpent til 23:00', 'Customer service · open until 23:00');
  static String get a1_sporing_ringer => _t('Ringer …', 'Calling …');
  static String a1_sporing_samtale_med(String navn) => _t('Samtale med $navn', 'Call with $navn');
  static String get a1_sporing_tilbake_til_hjelp => _t('Tilbake til hjelp', 'Back to help');
  static String get a1_sporing_aktiv_naa => _t('Aktiv nå · svarer raskt', 'Active now · replies quickly');
  static String a1_sporing_skriv_til(String navn) => _t('Skriv til $navn …', 'Write to $navn …');
  static List<String> get a1_sporing_hurtig_launch =>
      _en ? const ['I am outside', 'Ring the bell', 'How long?', 'Leave it at the door'] : const ['Jeg står utenfor', 'Ring på', 'Hvor lang tid?', 'Legg den ved døra'];
  /// «Melding til butikken» while the store has the order: the line under the title and the quick replies about the order.
  static String get a1_sporing_til_butikken_linje => _t('Går til butikken · svaret kommer i Varsler', 'Goes to the shop · the answer comes in Notifications');
  static List<String> get a1_sporing_hurtig_butikk =>
      _en ? const ['When is it ready?', 'Can I add something?', 'Can I change the order?', 'Please add cutlery'] : const ['Når er den klar?', 'Kan jeg legge til noe?', 'Kan jeg endre bestillingen?', 'Husk bestikk, takk'];
  static String a1_sporing_dette_ser(String navn) => _t('Dette er det $navn ser nå.', 'This is what $navn sees now.');
  static String a1_sporing_send_veibeskrivelsen(String navn) => _t('Send veibeskrivelsen til $navn', 'Send the directions to $navn');
  static String get a1_sporing_hva_var_feil => _t('Hvilken vare var feil?', 'Which item was wrong?');
  static String get a1_sporing_feil_line => _t('Trykk på det som ikke stemte. Vi ordner resten.', 'Tap what was wrong. We handle the rest.');
  static String get a1_sporing_mangler_line_launch => _t('Trykk på det som ikke kom. Vi ordner resten.', 'Tap what did not arrive. We handle the rest.');
  static String a1_sporing_svarer_innen(int min) =>
      _t('Vi ser på det og svarer innen $min min. Du følger saken på bestillingen.', 'We look at it and answer within $min min. You follow the case on the order.');
  static String a1_sporing_meld_fra_om(int n) =>
      _t(n == 0 ? 'Velg det som mangler' : 'Meld fra om $n ${n == 1 ? 'vare' : 'varer'}', n == 0 ? 'Pick what is missing' : 'Report $n ${n == 1 ? 'item' : 'items'}');
  static String get a1_sporing_aerend_i_bergen => _t('Ærend i Bergen', 'Ærend in Bergen');
  /// Hours and answer time from `support/config` (backend plan Step 5).
  static String get a1_sporing_aapent_til {
    final til = '${SupportConfig.stenger.toString().padLeft(2, '0')}:00';
    final min = SupportConfig.svarMin;
    return SupportConfig.aapen()
        ? _t('Åpent til $til · svarer innen $min min', 'Open until $til · replies within $min min')
        : _t('Stengt nå · åpner ${SupportConfig.aapnerKl}', 'Closed now · opens ${SupportConfig.aapnerKl}');
  }

  static String get a1_sporing_chat_med_oss => _t('Chat med oss', 'Chat with us');

  /// «Raskest» plus who is on call (`support.on_call`); no names when none are set.
  static String get a1_sporing_raskest {
    final v = SupportConfig.paaVakt;
    if (v.isEmpty) return _t('Raskest', 'Fastest');
    final no = v.length == 1 ? v.first : '${v.sublist(0, v.length - 1).join(', ')} og ${v.last}';
    final en = v.length == 1 ? v.first : '${v.sublist(0, v.length - 1).join(', ')} and ${v.last}';
    return _t('Raskest · $no er på vakt', 'Fastest · $en ${v.length == 1 ? 'is' : 'are'} on duty');
  }
  static String get a1_sporing_ring_nummer => _t('Ring 55 00 12 34', 'Call 55 00 12 34');
  /// «Ring 55 00 12 34» with the number from `support/config` (backend plan Step 5).
  static String a1_sporing_ring_nummer_til(String tlf) => _t('Ring $tlf', 'Call $tlf');
  static String get a1_sporing_vanlig_takst => _t('Vanlig takst · ca. 1 min ventetid', 'Standard rate · about 1 min wait');
  static String get a1_sporing_vi_har_mottatt => _t('Vi har mottatt saken.', 'We have received the case.');
  static String a1_sporing_fikk_beskjeden(String navn) => _t('$navn har fått beskjeden', '$navn got the message');
  static String get a1_sporing_veibeskrivelse_sendt => _t('Veibeskrivelsen er sendt. Svar kommer vanligvis innen ett minutt.', 'The directions were sent. A reply usually comes within a minute.');
  static String get a1_sporing_uten_nett_kode => _t('Uten nett vises bare PIN.', 'Without a connection only the PIN shows.');
  static String a1_sporing_leverer_bare(String navn) => _t('$navn leverer bare til deg.', '$navn delivers only to you.');
  static String a1_sporing_gir_bare_ut(String butikk) => _t('$butikk gir bare ut posen til deg.', '$butikk hands the bag only to you.');
  static String get a1_sporing_vis_disken => _t('VIS DENNE I DISKEN', 'SHOW THIS AT THE COUNTER');
  static String get a1_sporing_vis_sjaforen => _t('VIS DENNE TIL SJÅFØREN', 'SHOW THIS TO THE DRIVER');
  static String get a1_sporing_vis_budet => _t('VIS DENNE TIL BUDET', 'SHOW THIS TO THE COURIER');
  static String get a1_sporing_bankid_verifisert => _t('BankID-verifisert', 'BankID verified');

  // ── Customer Step 10: «Utført av Ærend AI» (contract §5, DoneByAi text keys) and the notice card ──
  static String get cus_ai_utfort_eyebrow => _t('Utført av Ærend AI', 'Done by Ærend AI');
  static const Map<String, (String, String)> _utfort = {
    'ai_done_reassigned': ('Utført av Ærend AI: et nytt bud er spurt', 'Done by Ærend AI: a new courier was asked'),
    'ai_done_store_nudged': ('Utført av Ærend AI: vi ringte butikken', 'Done by Ærend AI: we called the store'),
    'ai_done_delay_notice': ('Utført av Ærend AI: du fikk ny tid', 'Done by Ærend AI: you got a new time'),
    'ai_done_courier_released': ('Utført av Ærend AI: budet ble frigitt med ventekompensasjon', 'Done by Ærend AI: the courier was released with waiting pay'),
    'ai_done_cancelled_with_policy': ('Utført av Ærend AI: ordren ble kansellert med full refusjon', 'Done by Ærend AI: the order was cancelled with a full refund'),
  };

  /// The line for a text key, else the server's own text (NO / EN).
  static String cus_ai_utfort(String key, String text, String textEn) {
    final k = _utfort[key];
    return k == null ? _t(text, textEn) : _t(k.$1, k.$2);
  }

  static String cus_varsel_vent_vindu(String vindu) => _t('Vent · $vindu', 'Wait · $vindu');
  static String get cus_varsel_avbestill_full => _t('Avbestill · full refusjon', 'Cancel · full refund');
  static String cus_varsel_butikk_linje(String butikk) => _t('$butikk leverer selv. Vent på det nye vinduet, eller avbestill med full refusjon. Ingenting skjer før du velger.', '$butikk delivers itself. Wait for the new window, or cancel with a full refund. Nothing happens until you choose.');
  static String cus_varsel_venter(String vindu) => _t('Vi venter · ny tid $vindu', 'We wait · new time $vindu');

  // ── Customer Step 11: partner-delivered tracking (self-delivery spec §5) ──
  static String get cus_sporing_butikken_regner => _t('Butikkens tid', "The store's time");
  static String get cus_sporing_butikkens_tid => _t('butikkens eget anslag', "the store's own estimate");

  // ── Live Tracking (step plan §7, ARB `ops_sporing_live_*`) ─────────────────────────────────────────────────

  /// Ægil's lines (v1.1 §14, MSA §16): templates filled by code from the snapshot, never a model call.
  static String live_line_to_store(String store) => languages.ops_sporing_live_line_to_store(store);
  static String live_line_at_store(String store) => languages.ops_sporing_live_line_at_store(store);

  /// «Jeg sykler / kjører / går fra {butikk} nå. {min} til {adresse}.» — the verb follows the vehicle.
  static String live_line_on_way(String? vehicle, String store, String min, String address) => switch (vehicle) {
    'car' || 'moped' => languages.ops_sporing_live_line_on_way_car(store, min, address),
    'foot' => languages.ops_sporing_live_line_on_way_foot(store, min, address),
    _ => languages.ops_sporing_live_line_on_way_bike(store, min, address),
  };
  static String live_line_waiting(String min, String address) => languages.ops_sporing_live_line_waiting(min, address);
  static String live_line_stop_first(String min) => languages.ops_sporing_live_line_stop_first(min);
  static String get live_line_near => languages.ops_sporing_live_line_near;
  static String live_line_at_door(String address) => languages.ops_sporing_live_line_at_door(address);
  static String get live_line_override => languages.ops_sporing_live_line_override;
  static String get live_line_lost => languages.ops_sporing_live_line_lost;
  static String get live_line_status => languages.ops_sporing_live_line_status;
  static String get live_line_globe_tip => languages.ops_sporing_live_line_globe_tip;
  static String live_line_globe(String distance) => languages.ops_sporing_live_line_globe(distance);

  /// «6 minutter» · «1 minutt» · «Under ett minutt» (MSA §5.3).
  static String live_min_words(int n) => n <= 0
      ? languages.ops_sporing_live_min_words_under
      : n == 1
      ? languages.ops_sporing_live_min_words_one
      : languages.ops_sporing_live_min_words_n(n);

  static String get live_stage_near => languages.ops_sporing_live_stage_near;
  static String get live_stage_door => languages.ops_sporing_live_stage_door;
  static String get live_time_door => languages.ops_sporing_live_time_door;
  static String get live_time_override => languages.ops_sporing_live_time_override;
  static String live_time_ca(String time) => languages.ops_sporing_live_time_ca(time);
  static String live_min_om(int n) => languages.ops_sporing_om_min(n);
  static String live_min_ca(int n) => languages.ops_sporing_live_min_ca(n);
  static String get live_min_under => languages.ops_sporing_live_min_under;
  static String get live_min_straks => languages.ops_sporing_live_min_straks;
  static String live_new_time(String time) => languages.ops_sporing_live_new_time(time);
  static String live_stale({int? s, int? min}) => min != null ? languages.ops_sporing_live_stale_min(min) : languages.ops_sporing_live_stale_s(s ?? 0);
  static String get live_stop_chip => languages.ops_sporing_live_stop_chip;
  static String live_box_km(String km) => languages.ops_sporing_live_box_km(km);
  static String live_box_m(int m) => languages.ops_sporing_live_box_m(m);
  static String get live_box_corner => languages.ops_sporing_live_box_corner;
  static String get live_box_outside => languages.ops_sporing_live_box_outside;
  static String live_box_min(int n) => n <= 0 ? languages.ops_sporing_live_box_under : languages.ops_sporing_live_box_min(n);
  static String get live_offline => languages.ops_sporing_live_offline;
  static String get live_door_title => languages.ops_sporing_live_door_title;
  static String live_door_text(String name, String address) => languages.ops_sporing_live_door_text(name, address);
  static String get live_door_title_far => languages.ops_sporing_live_door_title_far;
  static String live_door_text_far(String name) => languages.ops_sporing_live_door_text_far(name);
  static String get live_door_button => languages.ops_sporing_live_door_button;
  static String live_door_done_title(String name) => languages.ops_sporing_live_door_done_title(name);
  static String live_door_done_text(String name, String address) => languages.ops_sporing_live_door_done_text(name, address);
  static String live_coming_down_toast(String name) => languages.ops_sporing_live_coming_down_toast(name);
  static String get live_coming_down_error => languages.ops_sporing_live_coming_down_error;
  static String live_full_pill(String time, String distance, {bool ca = false}) =>
      ca ? languages.ops_sporing_live_full_pill_ca(time, distance) : languages.ops_sporing_live_full_pill(time, distance);
  static String get live_full_pill_door => languages.ops_sporing_live_full_pill_door;
  static String get live_full_pill_status => languages.ops_sporing_live_full_pill_status;
  static String live_full_live(String stage) => languages.ops_sporing_live_full_live(stage);
  static String get live_a11y_full_open => languages.ops_sporing_live_a11y_full_open;
  static String get live_a11y_full_close => languages.ops_sporing_live_a11y_full_close;
  static String get live_a11y_recenter => languages.ops_sporing_live_a11y_recenter;
  static String get live_a11y_globe_aegil => languages.ops_sporing_live_a11y_globe_aegil;
  static String get live_a11y_map => languages.ops_sporing_live_a11y_map;
  static String get live_map_data => languages.ops_sporing_live_map_data;

  /// The distance in words or numbers (v1.1 §5): «1,3 km», «450 m», «Rett rundt hjørnet», «Like utenfor».
  static String live_distance(int meter, {bool box = false}) {
    if (meter < 40) return live_box_outside;
    if (meter < 150) return live_box_corner;
    final km = meter >= 975;
    final dec = _en ? '.' : ',';
    final v = km ? ((meter / 100).round() / 10).toStringAsFixed(1).replaceAll('.', dec) : '${(meter / 50).round() * 50}';
    if (box) return km ? live_box_km(v) : live_box_m(int.parse(v));
    return km ? '$v km' : '$v m';
  }
}
