// ignore_for_file: non_constant_identifier_names

import '../../../main.dart' show languages;
import '../../../utils/utils.dart';
import '../../../data/ops/dispatch_v1.dart';

/// Copy for the Kasse group (`kurv` ≈L4973–5250, the Adresse / Ny adresse /
/// Levering / Betaling sheets ≈L6913–7142, `kjopSteg2–4` ≈L5249,
/// Bestillingsdetaljer ≈L5641 in `Ærend Kunde Bergen.dc.html`).
/// AGIL-CONTRACT §3.2: class `KasseCopy`, keys `a1_kasse_*`, NO and EN.
abstract final class KasseCopy {
  // Points plan Step 4 (points spec §6.2 `auto`): the «Gratis levering» premie on the slip.
  static const String a1_kasse_premie = 'Gratis levering';
  static const String a1_kasse_premie_av = 'Gratis levering · av';
  // V1-KAS-01: the delivery line while the premie covers it (design `fraktRadTx`).
  static const String a1_kasse_premie_frakt = 'Premie: gratis levering';
  // Points plan follow-up (points spec §6.2 kode): a premie from this store on the order.
  static String a1_kasse_kodepremie(String premie) => 'Premie: $premie';
  static bool get _en => resolveSelectedLanguage() == 'en';
  static String _t(String no, String en) => _en ? en : no;

  /// Norwegian money: «1 299 kr», «139,30 kr».
  static String kr(num v) => '${tall(v)} kr';

  // ── Seilas · kassen ─────────────────────────────────────────────────────
  static String get a1_kasse_bryggen => languages.ops_kasse_bryggen;
  static String get a1_kasse_kassen => languages.ops_kasse_kassen;
  static String get a1_kasse_ror => languages.ops_kasse_ror;
  static String get a1_kasse_levering => languages.ops_kasse_levering;
  static String get a1_kasse_henting => languages.ops_kasse_henting;

  // ── Launch: the receipt and the status ────────────────────────────────
  static String a1_kasse_lagt_i(String navn) => _t('$navn er lagt i kurven', '$navn is in your basket');
  /// Bug-10: a − / + the server refused; the basket shows the server's numbers again.
  static String get a1_kasse_kurv_ikke_oppdatert => _t('Kurven ble ikke oppdatert. Prøv igjen.', 'The basket was not updated. Try again.');
  static String a1_kasse_kl(String t) => _t('Kl. $t', 'At $t');
  static String get a1_kasse_stengt => _t('Stengt nå', 'Closed now');
  static String get a1_kasse_betaling_avbrutt =>
      _t('Betalingen ble avbrutt. Ordren er ikke betalt.', 'The payment was cancelled. The order is not paid.');
  static String get a1_kasse_vipps_bekrefter => _t('Bekrefter betalingen …', 'Confirming the payment …');
  static String get a1_kasse_betaling_venter =>
      _t('Betalingen er ikke bekreftet ennå. Prøv igjen om litt.', 'The payment is not confirmed yet. Try again shortly.');
  static String a1_kasse_stengt_line(String? aapner) => aapner == null
      ? _t('Butikken tar ikke imot bestillinger nå', 'The store is not taking orders now')
      : _t('Åpner $aapner', 'Opens $aapner');
  static String a1_kasse_stengt_toast(String navn, String? aapner) => aapner == null
      ? _t('$navn er stengt nå', '$navn is closed now')
      : _t('$navn er stengt nå · åpner $aapner', '$navn is closed now · opens $aapner');
  /// T1 ORD-12: paused in the Partner app (Travelmodus) or by the auto-pause — «Åpner igjen 10:19» when the pause
  /// has an end, else «Åpner igjen snart» (Partner plan Step 4).
  static String a1_kasse_apner_igjen(String? kl) =>
      kl == null ? languages.ops_status_paused : _t('Åpner igjen $kl', 'Opens again $kl');
  static String a1_kasse_pause_toast(String navn, String? kl) => kl == null
      ? _t('$navn er stengt nå · åpner igjen snart', '$navn is closed now · opening again soon')
      : _t('$navn er stengt nå · åpner igjen $kl', '$navn is closed now · opens again $kl');
  static String a1_kasse_betaler_med(String m) => _t('Betaler med $m', 'Paying with $m');
  // Dispatch v1.1 (design pass, Step 2): the «Betalt» transition's lines in the ARB (`ops_kasse_*`).
  static String get a1_kasse_betalt => languages.ops_kasse_betalt;
  static String a1_kasse_betalt_sum(String kr) => languages.ops_kasse_betalt_sum(kr);

  /// D9: «Reservert · 112 kr» where the order is authorised, not charged (customer guide §4).
  static String a1_kasse_reservert_sum(String kr) => languages.ops_kasse_reservert_sum(kr);
  static String get a1_kasse_reservert => languages.ops_kasse_reservert;
  static String get a1_kasse_gjor_klar => languages.ops_kasse_gjor_klar;
  static String get a1_kasse_tom_status => _t('Kurven er tom', 'Your basket is empty');
  // V1-KAS-11: the receipt's delivery stamp while the quote is missing (no design).
  static String get a1_kasse_frakt_ukjent => _t('Beregnes', 'Calculating');
  // V1-KAS-10: the basket could not be read (no design: the empty state's card and CTA, other words).
  static String get a1_kasse_feil_title => _t('Fikk ikke hentet kurven', 'Could not load your basket');
  static String get a1_kasse_feil_text => _t('Varene ligger trygt i kurven. Sjekk nettet og prøv igjen.', 'Your items are still in the basket. Check your connection and try again.');
  static String get a1_kasse_feil_cta => _t('Prøv igjen', 'Try again');
  static String get a1_kasse_kvittering => _t('KVITTERING', 'RECEIPT');
  // Points spec P1 / T3 PTS-A01: the order earns Ærend-poeng (1 per 10 kr of goods), not kroner.
  static String a1_kasse_kr_tilbake(int n) => _t('+$n poeng', '+$n points');
  static String get a1_kasse_i_kroner => _t('når ordren er levert', 'when the order is delivered');
  static String get a1_kasse_dor_hint => _t('F.eks. 3. etasje, ring på Hansen', 'E.g. 3rd floor, ring Hansen');
  static String a1_kasse_frakt_over(String kr) => _t('Gratis over $kr', 'Free over $kr');
  static String a1_kasse_mot(int mangler, String butikk, String frakt) => _t(
    'Du mangler $mangler kr til gratis levering hos $butikk — men bare hvis du faktisk trenger noe mer. Ellers er $frakt billigere.',
    'You are $mangler kr from free delivery at $butikk — but only if you actually need something more. Otherwise $frakt is cheaper.',
  );
  static String a1_kasse_mot_cta(String navn, String kr) => _t('Legg til $navn · $kr', 'Add $navn · $kr');

  // ── empty ───────────────────────────────────────────────────────────────
  static String get a1_kasse_tom_kicker => languages.ops_kasse_tom_kicker;
  static String get a1_kasse_tom_title => languages.ops_kasse_tom_title;
  static String get a1_kasse_tom_cta => languages.ops_kasse_tom_cta;
  static String get a1_kasse_tom_tilbud => languages.ops_kasse_tom_tilbud;
  static String get a1_kasse_tom_rett => languages.ops_kasse_tom_rett;

  // ── lines ───────────────────────────────────────────────────────────────
  static String get a1_kasse_legg_mer => languages.ops_kasse_legg_mer;
  static String get a1_kasse_glemte_drikke => languages.ops_kasse_glemte_drikke;
  static String get a1_kasse_fjern => languages.ops_kasse_fjern;

  // ── Endre rows ──────────────────────────────────────────────────────────
  static String get a1_kasse_endre => languages.ops_kasse_endre;
  // Payments plan Step 3 (payments spec v1.3 §2.1): Bedriftskvittering.
  static String get a1_kasse_bedrift => languages.ops_kasse_bedrift;
  static String get a1_kasse_bedrift_line => languages.ops_kasse_bedrift_line;
  static String get a1_kasse_bedrift_navn => languages.ops_kasse_bedrift_navn;
  static String get a1_kasse_bedrift_orgnr => languages.ops_kasse_bedrift_orgnr;
  static String get a1_kasse_bedrift_feil => languages.ops_kasse_bedrift_feil;
  static String get a1_kasse_bedrift_fjern => languages.ops_kasse_bedrift_fjern;
  static String get a1_kasse_adr_tittel => languages.ops_kasse_adr_tittel;
  static String get a1_kasse_adr_velg => languages.ops_kasse_adr_velg;
  static String get a1_kasse_hent_tittel => languages.ops_kasse_hent_tittel;
  static String get a1_kasse_se_kart => languages.ops_kasse_se_kart;
  static String get a1_kasse_tid_asap => languages.ops_kasse_tid_asap;
  static String a1_kasse_tid_innen(String t, int a, int b) => languages.ops_kasse_tid_innen(t, a, b);
  static String get a1_kasse_betaling_ved => languages.ops_kasse_betaling_ved;
  static String get a1_kasse_vipps => languages.ops_kasse_vipps;
  static String get a1_kasse_kort => languages.ops_kasse_kort;
  static String get a1_kasse_beskjed_bud => languages.ops_kasse_beskjed_bud;
  static String get a1_kasse_beskjed_butikk => languages.ops_kasse_beskjed_butikk;
  static String get a1_kasse_hentetid => languages.ops_kasse_hentetid;
  static String get a1_kasse_hentetid_line => languages.ops_kasse_hentetid_line;

  // ── tips ────────────────────────────────────────────────────────────────
  static String get a1_kasse_tips_title => languages.ops_kasse_tips_title;
  static String get a1_kasse_tips_line => languages.ops_kasse_tips_line;
  static String get a1_kasse_tips_rad => languages.ops_kasse_tips_rad;

  // ── Partner Self-Delivery v2.1 §12.1: the store delivers — «sjåføren», and the tip goes to the store ──
  static String egen_leveres_av(String butikk) => languages.ops_sporing_leveres_av(butikk);
  static String egen_lev_sub(String butikk) => languages.ops_kasse_lev_sub_butikk(butikk);
  static String egen_middag_line(String kl) => languages.ops_kasse_lev_middag_line_butikk(kl);
  static String beskjed(bool egen) => egen ? languages.ops_kasse_beskjed_sjafor : a1_kasse_beskjed_bud;
  static String dor_del(bool egen) => egen ? languages.ops_kasse_dor_del_sjafor : a1_kasse_dor_del;
  static String dor_felt_label(bool egen) => egen ? languages.ops_kasse_dor_felt_label_sjafor : a1_kasse_dor_felt_label;
  static String dor_lagret(bool egen) => egen ? languages.ops_kasse_dor_lagret_sjafor : a1_kasse_dor_lagret;
  static String dor_ingen(bool egen) => egen ? languages.ops_kasse_dor_ingen_sjafor : a1_kasse_dor_ingen;
  static String dor_delt(bool egen) => egen ? languages.ops_kasse_dor_delt_sjafor : a1_kasse_dor_delt;
  static String dor_ikke_delt(bool egen) => egen ? languages.ops_kasse_dor_ikke_delt_sjafor : a1_kasse_dor_ikke_delt;
  static String kode_over(String kr, bool egen) => egen ? languages.ops_kasse_kode_over_sjafor(kr) : a1_kasse_kode_over(kr);
  static String kode_under(bool egen) => egen ? languages.ops_kasse_kode_under_sjafor : a1_kasse_kode_under;

  /// [butikk]: the store that delivers; null = an Ærend courier.
  static String tips_title(String? butikk) => butikk == null ? a1_kasse_tips_title : languages.ops_kasse_tips_title_butikk(butikk);
  static String tips_line(String? butikk) => butikk == null ? a1_kasse_tips_line : languages.ops_kasse_tips_line_butikk(butikk);
  static String tips_rad(String? butikk) => butikk == null ? a1_kasse_tips_rad : languages.ops_kasse_tips_rad_butikk(butikk);
  static String get egen_butikken => languages.ops_sporing_Butikken;

  // ── summary ─────────────────────────────────────────────────────────────
  static String get a1_kasse_sammendrag => languages.ops_kasse_sammendrag;
  static String get a1_kasse_varer => languages.ops_kasse_varer;
  static String get a1_kasse_frakt => languages.ops_kasse_frakt;
  static String get a1_kasse_frakt_fri => languages.ops_kasse_frakt_fri;
  static String get a1_kasse_avgifter => languages.ops_kasse_avgifter;
  static String get a1_kasse_rabatt => languages.ops_kasse_rabatt;
  static String a1_kasse_aegil_linjer(String navn, String sum) => languages.ops_kasse_aegil_linjer(navn, sum);
  static String get a1_kasse_angre => languages.ops_kasse_angre;
  static String get a1_kasse_angret => languages.ops_kasse_angret;
  static String get a1_kasse_tolk => languages.ops_kasse_tolk;
  static String get a1_kasse_kode => languages.ops_kasse_kode;
  static String get a1_kasse_kode_line => languages.ops_kasse_kode_line;
  static String get a1_kasse_gave_til => languages.ops_kasse_gave_til;
  static String get a1_kasse_gave_navn_hint => languages.ops_kasse_gave_navn_hint;
  static String get a1_kasse_overrask => languages.ops_kasse_overrask;
  static String get a1_kasse_overrask_line => languages.ops_kasse_overrask_line;
  static String get a1_kasse_si_fra => languages.ops_kasse_si_fra;
  static String get a1_kasse_si_fra_line => languages.ops_kasse_si_fra_line;
  static String get a1_kasse_a_betale => languages.ops_kasse_a_betale;
  static String get a1_kasse_totalt => languages.ops_kasse_totalt;
  static String get a1_kasse_inkl => languages.ops_kasse_inkl;
  static String a1_kasse_cashback(String kr) => languages.ops_kasse_cashback(kr);
  static String get a1_kasse_bergenske => languages.ops_kasse_bergenske;
  static String a1_kasse_krysser(String bud) => languages.ops_kasse_krysser(bud);
  static String a1_kasse_betal(String kr) => languages.ops_kasse_betal(kr);
  static String get a1_kasse_betal_vipps => languages.ops_kasse_betal_vipps;
  static String a1_kasse_min_ordre(String kr) => languages.ops_kasse_min_ordre(kr);
  static String a1_kasse_min_mangler(String kr) => _t('Mangler $kr', '$kr short');
  static String get a1_kasse_velg_adresse_forst => languages.ops_kasse_velg_adresse_forst;
  static String get a1_kasse_utenfor => languages.ops_kasse_utenfor;
  static String get a1_kasse_utenfor_line => languages.ops_kasse_utenfor_line;
  static String get a1_kasse_velg_henting => languages.ops_kasse_velg_henting;
  static String get a1_kasse_kort_legacy => languages.ops_kasse_kort_legacy;

  // ── sheets ──────────────────────────────────────────────────────────────
  static String get a1_kasse_adr_sheet_title => languages.ops_kasse_adr_sheet_title;
  static String get a1_kasse_adr_sheet_line => languages.ops_kasse_adr_sheet_line;
  static String get a1_kasse_adr_ny => languages.ops_kasse_adr_ny;
  static String get a1_kasse_adr_ny_line => languages.ops_kasse_adr_ny_line;
  static String get a1_kasse_adr_dor_kicker => languages.ops_kasse_adr_dor_kicker;
  static String get a1_kasse_adr_dor_line => languages.ops_kasse_adr_dor_line;
  static String get a1_kasse_ikke_dekket => languages.ops_kasse_ikke_dekket;
  static String get a1_kasse_si_fra_cta => languages.ops_kasse_si_fra_cta;
  static String get a1_kasse_sagt_fra => languages.ops_kasse_sagt_fra;
  static String get a1_kasse_lev_sheet_title => languages.ops_kasse_lev_sheet_title;
  static String get a1_kasse_lev_middag => languages.ops_kasse_lev_middag;
  static String get a1_kasse_lev_middag_line => languages.ops_kasse_lev_middag_line;
  static String get a1_kasse_lev_kveld => languages.ops_kasse_lev_kveld;
  static String get a1_kasse_lev_kveld_line => languages.ops_kasse_lev_kveld_line;
  static String get a1_kasse_bruk_dette => languages.ops_kasse_bruk_dette;
  // Design 21 Nov plan Step 3 (A3): the sheets' sub-lines, the pickup time lines and the pill.
  static String get a1_kasse_lev_sub_lev => languages.ops_kasse_lev_sub_lev;
  static String get a1_kasse_lev_sub_hent => languages.ops_kasse_lev_sub_hent;
  static String a1_kasse_tid_klar_ca(String t) => languages.ops_kasse_tid_klar_ca(t);
  static String get a1_kasse_hent_middag_line => languages.ops_kasse_hent_middag_line;
  static String get a1_kasse_snarest => languages.ops_kasse_snarest;
  static String a1_kasse_bekreft_lev(String tid) => languages.ops_kasse_bekreft_lev(tid);
  static String a1_kasse_bekreft_hent(String tid) => languages.ops_kasse_bekreft_hent(tid);
  static String get a1_kasse_bet_sheet_title => languages.ops_kasse_bet_sheet_title;
  static String get a1_kasse_bet_sheet_line => languages.ops_kasse_bet_sheet_line;
  /// Just «Vipps» — the phone number after it read as a random number at checkout.
  static String get a1_kasse_bet_vipps => 'Vipps';
  static String get a1_kasse_bet_kort => languages.ops_kasse_bet_kort;

  // ── purchase sequence ───────────────────────────────────────────────────
  static String get a1_kasse_bekreftet => languages.ops_kasse_bekreftet;
  static String get a1_kasse_bekreftet_line => languages.ops_kasse_bekreftet_line;
  static String get a1_kasse_folg => languages.ops_kasse_folg;
  static String get a1_kasse_billett_kicker => languages.ops_kasse_billett_kicker;
  static String get a1_kasse_verv => languages.ops_kasse_verv;
  static String a1_kasse_gi_faa(int kr) => languages.ops_kasse_gi_faa(kr);
  static String a1_kasse_billett_line(int kr) => languages.ops_kasse_billett_line(kr);
  static String get a1_kasse_del_billett => languages.ops_kasse_del_billett;
  static String get a1_kasse_kopier => languages.ops_kasse_kopier;
  static String get a1_kasse_kopiert => languages.ops_kasse_kopiert;
  static String get a1_kasse_lukk => languages.ops_kasse_lukk;

  // ── Bestillingsdetaljer ─────────────────────────────────────────────────
  static String get a1_kasse_best_sammendrag => languages.ops_kasse_best_sammendrag;
  static String get a1_kasse_best_detaljer => languages.ops_kasse_best_detaljer;
  static String get a1_kasse_best_bestilling => languages.ops_kasse_best_bestilling;
  static String get a1_kasse_best_betalt_vipps => languages.ops_kasse_best_betalt_vipps;
  static String get a1_kasse_best_betalt => languages.ops_kasse_best_betalt;
  static String get a1_kasse_best_kvittering => languages.ops_kasse_best_kvittering;
  static String get a1_kasse_best_klar => languages.ops_kasse_best_klar;
  static String get a1_kasse_best_status => languages.ops_kasse_best_status;
  static String get a1_kasse_best_din => languages.ops_kasse_best_din;
  static String get a1_kasse_best_total => languages.ops_kasse_best_total;
  static String get a1_kasse_best_betaling => languages.ops_kasse_best_betaling;
  static String get a1_kasse_best_butikken => languages.ops_kasse_best_butikken;
  static String get a1_kasse_best_ordrenr => languages.ops_kasse_best_ordrenr;
  static String get a1_kasse_best_aerend_id => languages.ops_kasse_best_aerend_id;
  static String get a1_kasse_best_tid => languages.ops_kasse_best_tid;
  static String get a1_kasse_best_kvitt => languages.ops_kasse_best_kvitt;
  static String get a1_kasse_best_meg => languages.ops_kasse_best_meg;
  static String get a1_kasse_best_kundeservice => languages.ops_kasse_best_kundeservice;
  static String get a1_kasse_best_se_alt => languages.ops_kasse_best_se_alt;
  static String a1_kasse_best_antall(int n) => languages.ops_kasse_best_antall(n);
  static String get a1_kasse_best_ikke_funnet => languages.ops_kasse_best_ikke_funnet;
  static String get a1_kasse_best_kopiert => languages.ops_kasse_best_kopiert;

  // ── Kurv 1:1 (design ≈L4973–5242): the slider, Flere valg, pickup notes ─
  static String get a1_kasse_dra_betal => languages.ops_kasse_dra_betal;
  static String get a1_kasse_slipp_betal => languages.ops_kasse_slipp_betal;
  static String a1_kasse_dra_betal_label(String kr) => languages.ops_kasse_dra_betal_label(kr);
  static List<String> get a1_kasse_hent_chips => [
    languages.ops_kasse_hent_chip_bestikk,
    languages.ops_kasse_hent_chip_servietter,
    languages.ops_kasse_hent_chip_ring,
    languages.ops_kasse_hent_chip_poser,
  ];
  static String a1_kasse_hent_beskjed_hint(String butikk) => languages.ops_kasse_hent_beskjed_hint(butikk);

  // Onboarding Step 7 (#18–#19): «Beskjed til butikken» for both modes, tips «Eget beløp».
  static String a1_kasse_bk_under_lev(String butikk) => languages.ops_kasse_bk_under_lev(butikk);
  static String a1_kasse_bk_under_hent(String butikk) => languages.ops_kasse_bk_under_hent(butikk);
  static List<String> get a1_kasse_lev_chips => [
    languages.ops_kasse_hent_chip_bestikk,
    languages.ops_kasse_hent_chip_servietter,
    languages.ops_kasse_lev_chip_saus,
    languages.ops_kasse_lev_chip_drikke,
    languages.ops_kasse_lev_chip_allergi,
  ];
  static String get a1_kasse_lev_chip_allergi => languages.ops_kasse_lev_chip_allergi;
  static String get a1_kasse_bk_plass_allergi => languages.ops_kasse_bk_plass_allergi;
  static String a1_kasse_lev_kvitt_n(int n, String butikk) => languages.ops_kasse_lev_kvitt_n(n, butikk);
  static String get a1_kasse_tips_eget => languages.ops_kasse_tips_eget;
  static String get a1_kasse_tips_eget_label => languages.ops_kasse_tips_eget_label;
  static String get a1_kasse_kr => languages.ops_kasse_kr;
  static String get a1_kasse_tom_beskjed => languages.ops_kasse_tom_beskjed;
  static String a1_kasse_hent_kvitt_klar(String tid, String navn) => languages.ops_kasse_hent_kvitt_klar(tid, navn);
  static String a1_kasse_hent_kvitt_n(int n, String tid) => languages.ops_kasse_hent_kvitt_n(n, tid);
  static String get a1_kasse_dor_del => languages.ops_kasse_dor_del;

  // Design 21 Nov plan Step 2 (A2): the collapsible «Beskjed til budet» / «Beskjed til butikken» rows.
  static String get a1_kasse_dor_under => languages.ops_kasse_dor_under;
  static String get a1_kasse_dor_felt_label => languages.ops_kasse_dor_felt_label;
  static List<String> get a1_kasse_dor_chips => [
    languages.ops_kasse_dor_chip_porten,
    languages.ops_kasse_dor_chip_ring,
    languages.ops_kasse_dor_chip_ikke_ring,
    languages.ops_kasse_dor_chip_legg,
  ];
  /// «Ring på» and «Ikke ring på» push each other out of the note.
  static Map<String, String> get a1_kasse_dor_chips_mot => {
    languages.ops_kasse_dor_chip_ring: languages.ops_kasse_dor_chip_ikke_ring,
    languages.ops_kasse_dor_chip_ikke_ring: languages.ops_kasse_dor_chip_ring,
  };
  static String get a1_kasse_dor_lagret => languages.ops_kasse_dor_lagret;
  static String get a1_kasse_dor_ingen => languages.ops_kasse_dor_ingen;
  static String a1_kasse_bk_lagret(String butikk) => languages.ops_kasse_bk_lagret(butikk);
  static String get a1_kasse_bk_ingen => languages.ops_kasse_bk_ingen;
  static String get a1_kasse_bk_tittel_hent => languages.ops_kasse_bk_tittel_hent;
  static String get a1_kasse_bk_under_tom_lev => languages.ops_kasse_bk_under_tom_lev;
  static String a1_kasse_bk_under_tom_hent(String tid) => languages.ops_kasse_bk_under_tom_hent(tid);
  static String a1_kasse_bk_klar(String tid) => languages.ops_kasse_bk_klar(tid);
  static String get a1_kasse_dor_delt => languages.ops_kasse_dor_delt;
  static String get a1_kasse_dor_ikke_delt => languages.ops_kasse_dor_ikke_delt;
  static String a1_kasse_kode_over(String kr) => languages.ops_kasse_kode_over(kr);
  static String get a1_kasse_kode_under => languages.ops_kasse_kode_under;
  static String get a1_kasse_en_mindre => languages.ops_kasse_en_mindre;
  static String get a1_kasse_en_mer => languages.ops_kasse_en_mer;
  static String a1_kasse_stk_pris(int n, String pris) => languages.ops_kasse_stk_pris(n, pris);
  static String get a1_kasse_hent_selv => languages.ops_kasse_hent_selv;
  static String get a1_kasse_frakt_chip_hent => languages.ops_kasse_frakt_chip_hent;
  static String a1_kasse_poeng_linje(int n) => languages.ops_kasse_poeng_linje(n);
  static String get a1_kasse_tom_beskjed_rad => languages.ops_kasse_tom_beskjed_rad;
  static String get a1_kasse_ror_avgang => languages.ops_kasse_ror_avgang;

  /// `l.pris.toLocaleString('nb-NO')` — 1 360, no decimals unless needed.
  static String tall(num v) {
    // V2-KON-04: the sign is written first and not counted as a digit
    // (−120 came out as «- 120», −120 000 as «- 120 000»).
    if (v < 0) return '-${tall(-v)}';
    final whole = v == v.roundToDouble();
    final s = whole ? v.toInt().toString() : v.toStringAsFixed(2);
    final parts = s.split('.');
    final out = StringBuffer();
    final digits = parts[0];
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) out.write(' ');
      out.write(digits[i]);
    }
    if (parts.length > 1) out.write(',${parts[1]}');
    return out.toString();
  }

  // ── Dispatch v1 (courier before kitchen; spec v2.2 §15, §15.2, Annex A; keys `ops_dispatch_*`) ─────────────
  /// «Hos deg 18:12–18:22» — the time row and the sheet.
  static String dsp_hos_deg(String vindu) => languages.ops_dispatch_hos_deg(vindu);
  static String get dsp_busy => languages.ops_dispatch_busy;
  static String get dsp_closed_title => languages.ops_dispatch_closed_title;
  static String get dsp_closed_line => languages.ops_dispatch_closed_line;
  static String get dsp_hent_selv => languages.ops_dispatch_collect_myself;
  static String get dsp_unavailable => languages.ops_dispatch_unavailable;
  // Dispatch v1.1 (design pass, Step 2; customer guide §3, §4).
  /// The sheet's sub-line in delivery when the gate is closed: «Ingen ledige bud akkurat nå.»
  static String get dsp_closed_sheet_line => languages.ops_dispatch_closed_sheet_line;

  // Quote reasons (2026-12-10): a closed gate names its cause — the store (closed, or closing before the food is
  // ready) or the couriers. [q] null or a courier reason → the courier texts above.
  /// The time row, the pay slider and the sheets' title: «Stengt nå» · «Butikken stenger snart» · «Ingen ledige bud …».
  static String dsp_stengt_tittel(DispatchQuote? q) => q?.reason == DispatchQuote.reasonStoreNotLive
      ? a1_kasse_stengt
      : q?.reason == DispatchQuote.reasonStoreClosing
          ? languages.ops_dispatch_store_closing_title
          : dsp_closed_title;

  /// The line under it: «Åpner 10:00» / «Åpner 10:00 i morgen» / «Butikken tar ikke imot bestillinger nå» · the closing
  /// line · the courier line ([ark]: the Levering sheet's own courier line).
  static String dsp_stengt_linje(DispatchQuote? q, {bool ark = false}) {
    if (q?.reason == DispatchQuote.reasonStoreClosing) return languages.ops_dispatch_store_closing_line;
    if (q?.reason != DispatchQuote.reasonStoreNotLive) return ark ? dsp_closed_sheet_line : dsp_closed_line;
    final at = q!.storeOpensAt;
    if (at == null) return a1_kasse_stengt_line(null);
    final idag = DispatchTid.oslo(DateTime.now());
    final dag = DispatchTid.oslo(at);
    final iMorgen = DateTime(dag.year, dag.month, dag.day).difference(DateTime(idag.year, idag.month, idag.day)).inDays >= 1;
    final kl = DispatchTid.klokke(at);
    return iMorgen ? languages.ops_dispatch_store_opens_tomorrow(kl) : languages.ops_dispatch_store_opens(kl);
  }

  /// The pay-time sheet (422 `DELIVERY_UNAVAILABLE`): the store's line and «Du er ikke belastet.», or the courier line.
  static String dsp_utilgjengelig(DispatchQuote? q) =>
      q != null && q.storeIsReason ? '${dsp_stengt_linje(q)}. ${languages.ops_dispatch_not_charged}' : dsp_unavailable;

  /// D9: the payment row where the order will be authorised: «Reserveres nå · trekkes når maten hentes».
  static String get dsp_pay_reserved_line => languages.ops_dispatch_pay_reserved_line;

  /// 409 `QUOTE_CHANGED`: the sheet «Tiden er oppdatert» with «Hos deg {vindu}» on its own line.
  static String get dsp_tid_oppdatert => languages.ops_dispatch_time_updated;
  static String get dsp_lukk => languages.ops_dispatch_close;

  /// The time sheet's pill while the removed «Så fort som mulig» is still the choice (closed): «Bekreft levering».
  static String get dsp_bekreft_levering => languages.ops_dispatch_confirm_delivery;
  static String get dsp_bekreft => languages.ops_dispatch_confirm;
  static String get dsp_avbryt => languages.ops_dispatch_cancel;
  static String get dsp_finner_tittel => languages.ops_dispatch_finding_title;
  static String dsp_finner_linje(String butikk) => languages.ops_dispatch_finding_line(butikk);
  static String get dsp_avbryt_bestillingen => languages.ops_dispatch_cancel_order;
  static String get dsp_avlyst_tittel => languages.ops_dispatch_none_title;
  static String get dsp_avlyst_linje => languages.ops_dispatch_none_line;
  static String get dsp_prov_igjen => languages.ops_dispatch_try_again;

  /// Customer Step 11 (v3 §11.4.6): the consequence stated at checkout when the code is on.
  static String get cus_kasse_kode_retur => _t('Leveres bare til deg · uten mottaker går bestillingen tilbake til butikken, aldri ved døren', 'Handed only to you · with no receiver the order returns to the store, never left at the door');
}
