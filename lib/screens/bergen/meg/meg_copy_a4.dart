// ignore_for_file: constant_identifier_names, non_constant_identifier_names
import '../../../data/aegil/aegil_app_models.dart';
import '../../../utils/shared_pref_utill.dart' show resolveSelectedLanguage;

/// Copy for the rebuilt Meg tab (agil-4). Keys `a4_meg_*`; the design's
/// wording (`Ærend Kunde Bergen.dc.html` `meg` ≈L5912–6124 and the Ark
/// sheets `slikPoeng`, `nivaa`, `ligaNavn`, `kodeInnst`, `anledninger`,
/// `ukeshandel`, `nivaa4`, `sprak`, `support`, `ai`) verbatim.
abstract final class A4MegCopy {
  // T3 (Vivo, English mode): the Meg list's rows were Norwegian-only while the rows around them followed the language.
  static bool get _en {
    try {
      return resolveSelectedLanguage() == 'en';
    } catch (_) {
      return false;
    }
  }

  static String _t(String no, String en) => _en ? en : no;

  // Hero bubble (maalBoble)
  static String a4_meg_boble_til(int n, String label) => _t('${_nf(n)} poeng til ${label.toLowerCase()}.', '${_nf(n)} points to ${label.toLowerCase()}.');
  static String a4_meg_boble_klar(String label) => _t('$label er klar å hente.', '$label is ready to claim.');
  static String get a4_meg_boble_ingen => _t('Sett et mål på Premiehylla.', 'Set a goal on the prize shelf.');

  // Header
  static String a4_meg_fra(String name, String bydel) => '$name fra $bydel';
  static const String a4_meg_bydel = 'Møhlenpris';
  static const String a4_meg_region = 'Bergenhus';
  static const String a4_meg_premie_levering = 'Premie: gratis levering';
  static String a4_meg_premie(String navn) => 'Premie: ${navn.isEmpty ? navn : navn[0].toLowerCase() + navn.substring(1)}';
  static const String a4_meg_gullbilletten = 'Gullbilletten';
  static String a4_meg_gi_faa(int give, int get) => 'Gi $give · få $get poeng';
  // With points off there is no reward to promise (T3 PTS-A12).
  static const String a4_meg_del_uten_poeng = 'Del Ærend med en venn';
  static String a4_meg_gi_faa_kode(int give, int get, String code) => 'Gi $give poeng, få $get poeng · $code';
  static const String a4_meg_del = 'Del';
  static String a4_meg_del_tekst(int points, String code, String? link) => 'Her er en gullbillett til Ærend: bruk koden $code, så får vi $points poeng hver når din første bestilling er levert.${link == null ? '' : ' $link'}';
  static String a4_meg_kopiert(String code) => 'Gullbilletten $code er kopiert';

  // Poeng card
  static const String a4_meg_ditt_nivaa = 'DITT NIVÅ';
  static String a4_meg_til_neste(int n, String next) => '${_nf(n)} poeng til $next';
  static String get a4_meg_hoyeste => _t('Høyeste nivå', 'Highest level');
  static const String a4_meg_naa = 'NÅ';
  static const String a4_meg_poeng_bruke = 'POENG Å BRUKE';
  static String a4_meg_opptjent(int n) => 'Opptjent i alt: ${_nf(n)} poeng';
  static const String a4_meg_poeng = 'poeng';
  static String a4_meg_kommer(int n) => '+${_nf(n)} kommer når ordren er levert';
  /// Points spec P4: the balance expires after 12 months without a delivered order (`/points/me` `expiring_soon`).
  static String a4_meg_utloper(int n, DateTime d) =>
      '${_nf(n)} poeng utløper ${d.day}. ${cus_meg_maaneder[d.month - 1].toLowerCase()} · en levert ordre før det beholder dem';
  static String a4_meg_maal(String label, int igjen) => 'Mål: ${label.toLowerCase()} · ${_nf(igjen)} poeng igjen';
  static String a4_meg_maal_klar(String label) => 'Mål: ${label.toLowerCase()} · klar';
  static const String a4_meg_hent_premien = 'Hent premien';
  static const String a4_meg_premiehylla = 'Premiehylla';
  static const String a4_meg_slik = 'Slik får\ndu poeng';

  // Meg-rader
  static const String a4_meg_rad_nivaa = 'Nivå';
  static const String a4_meg_nivaa_note = 'Nivået påvirkes aldri av at du bruker poeng';
  static String a4_meg_avstand(int n, String next) => _t('${_nf(n)} til $next', '${_nf(n)} to $next');
  static const String a4_meg_rad_liga = 'Bergen-ligaen';
  static const String a4_meg_liga_med = 'Du klatrer denne måneden';
  static const String a4_meg_liga_ute = 'Ikke med · bli med når du vil';
  static const String a4_meg_bli_med = 'Bli med';
  static String a4_meg_plass(int rank) => '$rank. plass';
  static const String a4_meg_oppdrag = 'UKENS OPPDRAG';
  static const String a4_meg_godta = 'Godta';
  static const String a4_meg_ikke_dette = 'Ikke dette';
  static String a4_meg_oppdrag_status(int progress, int target) => '$progress av $target';
  static String a4_meg_oppdrag_ditt(String title) => 'Oppdraget er ditt · $title';
  static const String a4_meg_oppdrag_nei = 'Greit · nytt oppdrag neste uke';
  static String a4_meg_pluss(int n) => '+$n poeng';
  // Customer Step 12: the Ukens oppdrag row, its sheet and the month's summary.
  static const String cus_meg_oppdrag_rad = 'Ukens oppdrag';
  static String cus_meg_oppdrag_under(String title, int points) => '$title · +${_nf(points)} poeng';
  static const String cus_meg_oppdrag_ferdig = 'Fullført';
  static const String cus_meg_oppdrag_tatt = 'Du er i gang';
  static const String cus_meg_oppdrag_nytt = 'Nytt';
  static const String cus_meg_oppdrag_ark_linje = 'Ægil velger ett oppdrag i uka ut fra det du liker. Ett nei i uka, så kommer et nytt neste mandag.';
  static const String cus_meg_oppdrag_slik = 'Slik teller det';
  static String cus_meg_oppdrag_poeng(int points) => '+${_nf(points)} poeng når ordren er levert';
  static const String cus_meg_oppdrag_status = 'Status';
  static const String cus_meg_oppdrag_feil = 'Fikk ikke svar fra Ægil akkurat nå.';
  static String cus_meg_oppdrag_nytt_toast(String title) => 'Greit · nytt oppdrag: $title';
  static String cus_meg_oppsummering_rad(String maaned) => '$maaned i poeng';
  static String cus_meg_oppsummering_under(int earned, int spent, int savedKr) => '+${_nf(earned)} opptjent · ${_nf(spent)} brukt · Ægil sparte deg ${_nf(savedKr)} kr';
  static const String cus_meg_oppsummering_linje = 'Det som skjedde med poengene dine denne måneden. Nivået påvirkes aldri av at du bruker poeng.';
  static const String cus_meg_opps_opptjent = 'Opptjent';
  static const String cus_meg_opps_brukt = 'Brukt';
  static const String cus_meg_opps_utlopt = 'Utløpt';
  static const String cus_meg_opps_nivaa = 'Nivå';
  static const String cus_meg_opps_liga = 'Bergen-ligaen';
  static const String cus_meg_opps_liga_ute = 'Ikke med denne måneden';
  static const String cus_meg_opps_oppdrag = 'Beste oppdrag';
  static const String cus_meg_opps_sparte = 'Ægil sparte deg';
  static String cus_meg_opps_kr(int kr) => '${_nf(kr)} kr';
  static String cus_meg_opps_poeng(int n) => '${_nf(n)} poeng';
  static String cus_meg_opps_handlinger(int n) => n == 1 ? '1 handling fra Ægil' : '$n handlinger fra Ægil';
  static const List<String> cus_meg_maaneder = ['Januar', 'Februar', 'Mars', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Desember'];
  /// «2026-10» → «Oktober».
  static String cus_meg_maaned(String ym) {
    final m = int.tryParse(ym.length >= 7 ? ym.substring(5, 7) : '') ?? 0;
    return m >= 1 && m <= 12 ? cus_meg_maaneder[m - 1] : ym;
  }
  // Customer Step 12: the claim's «Angre» (Points spec §4.3, 24 h before fulfilment).
  static const String cus_hylla_angre = 'Angre';
  static String cus_hylla_angre_til(String kl) => 'Poengene kommer tilbake · til kl $kl';
  static const String cus_hylla_angre_cta = 'Angre premien';
  static String cus_hylla_angret(int poeng) => 'Angret · ${_nf(poeng)} poeng er tilbake';
  static const String cus_hylla_angre_feil = 'Fikk ikke angret akkurat nå.';
  static const String cus_hylla_maal_feil = 'Fikk ikke satt målet akkurat nå.';

  // Innstillinger-rader
  static const String a4_meg_anledninger = 'Anledninger';
  static const String a4_meg_anledninger_paaminnelse = 'én påminnelse sju dager før';
  static const String a4_meg_anledninger_tom = 'Ingen ennå · legg til en dato';
  static const String a4_meg_ukeshandel = 'Ukeshandel';
  static const String a4_meg_ukeshandel_sub = 'Handleliste · Middag denne uken · Ukens kurv';
  static const String a4_meg_saa_mye = 'Så mye kan Ægil gjøre';
  static String a4_meg_nivaa_n(int n, String name) => 'Nivå $n · $name';
  static const String a4_meg_nivaa4 = 'Nivå 4 →';
  static const String a4_meg_fast = 'Fast bestilling';
  static const String a4_meg_krev_kode = 'Krev alltid kode ved levering';
  static const String a4_meg_kode_paa = 'På · budet leverer bare til deg';
  static String a4_meg_kode_av(int kr) => 'Av · kreves over $kr kr';
  /// «Husk døra mi» (backend plan Step 6 consent; row added in the Step 9
  /// follow-up).
  static const String a4_meg_husk_dora = 'Husk døra mi';
  static const String a4_meg_dora_paa = 'På · budet ser notatet om døra di';
  static const String a4_meg_dora_av = 'Av · ingen notater om døra di';
  static const String a4_meg_dora_lagret_paa = 'Budet kan nå huske døra di';
  static const String a4_meg_dora_lagret_av = 'Budet lagrer ikke notater om døra di';
  static const String a4_meg_lagret_feil = 'Fikk ikke lagret. Prøv igjen.';
  static const String a4_meg_paa = 'På';
  static const String a4_meg_nytt_pill = 'Nytt';
  static const List<String> _tallord = ['Ingen', 'Én', 'To', 'Tre', 'Fire', 'Fem', 'Seks', 'Sju', 'Åtte', 'Ni', 'Ti'];
  /// «Fire nye. Du styrer selv hva som varsles.»
  static String a4_meg_varsler_linje(int n) =>
      '${n == 0 ? 'Ingenting nytt' : n < _tallord.length ? '${_tallord[n]} ${n == 1 ? 'ny' : 'nye'}' : '$n nye'}. Du styrer selv hva som varsles.';
  static const List<List<String>> a4_meg_varsel_innst = [
    ['Premier', 'Si fra når en premie er klar'],
    ['Nivå', 'Si fra ved opprykk og gjennomgang'],
    ['Ligaen', 'Si fra ved månedsslutt'],
  ];
  static const String a4_meg_av = 'Av';
  static String a4_meg_varsel_lagret(String navn, bool paa) => 'Varsler om ${navn.toLowerCase()}: ${paa ? 'på' : 'av'}';
  static String get a4_meg_adresser => _t('Adresser', 'Addresses');
  static const String a4_meg_kort_tittel = 'Kort legger du til i kassen';
  static const String a4_meg_kort_linje = 'Velg «Kort» når du betaler. Kortet lagres hos Stripe, aldri hos Ærend.';
  static const String a4_meg_kort_ok = 'Skjønner';
  static String get a4_meg_adresser_bare => _t('bare for deg', 'only for you');
  static String a4_meg_steder(int n) => _t(n == 1 ? '1 sted' : '$n steder', n == 1 ? '1 place' : '$n places');
  static String get a4_meg_adresser_tom => _t('Legg til adresse', 'Add address');
  static const String a4_meg_adresser_dor = 'Adresser og dørtekst';
  static String get a4_meg_ordrer => _t('Ordrehistorikk', 'Order history');
  static String get a4_meg_ordrer_tom => _t('Ingen bestillinger ennå', 'No orders yet');
  // V2-NET-02: the server has not answered yet (offline, 5xx) — not «no orders».
  static String get v2_meg_ordrer_ukjent => _t('Fikk ikke hentet bestillingene', 'Could not load your orders');
  // V2-NET-05: Gullbilletten has no code (no answer, none saved).
  static String get v2_meg_billett_feil => _t('Fikk ikke hentet gullbilletten. Prøv igjen.', 'Could not load your golden ticket. Try again.');
  static String a4_meg_ordrer_sub(int n, String sist) => _t('$n ${n == 1 ? 'bestilling' : 'bestillinger'} · sist $sist', '$n ${n == 1 ? 'order' : 'orders'} · last $sist');
  static String a4_meg_sparte(int kr) => 'Ægil sparte deg ${_nf(kr)} kr';
  static String a4_meg_tillit_sub(int n) => 'Tillitsregnskap · $n råd mot egen interesse';
  static const String a4_meg_support = 'Support';
  static const String a4_meg_support_sub = 'Chat med Ærend · et menneske er alltid ett trykk unna';
  static String get a4_meg_konto => _t('Konto', 'Account');
  static String get a4_meg_konto_sub => _t('Innlogging, varsler og personvern', 'Sign-in, notifications and privacy');

  // Ægil's tips on the Meg hero (`megBobleTx`, one per tap on him).
  static String get a4_meg_tips_hylla => _t('Poengene bytter du i premier på hylla.', 'You trade your points for prizes on the shelf.');
  static String get a4_meg_tips_nivaa => _t('Du går opp i nivå når du handler hos butikkene i Bergen.', 'You level up when you shop at the stores in Bergen.');
  static String get a4_meg_tips_verv => _t('Verv en venn, så får dere poeng begge to.', 'Invite a friend and you both get points.');
  static String get a4_meg_tips_trykk => _t('Trykk på meg når du vil ha et nytt tips.', 'Tap me when you want a new tip.');
  // With points off: no points talk (T3 small fix #14).
  static String get a4_meg_tips_bio => _t('Fortell meg hva du liker, så tilpasser jeg appen til deg.', 'Tell me what you like and I will tailor the app to you.');
  static const String a4_meg_betaling = 'Betaling';
  static const String a4_meg_betaling_vipps = 'Vipps';
  static String get a4_meg_varsler => _t('Varsler', 'Notifications');
  static String get a4_meg_varsler_sub => _t('Oppdrag, premier og verving', 'Missions, prizes and referrals');
  static String get a4_meg_navn_liga => _t('Navn i ligaen', 'Name in the league');
  static String get a4_meg_navn_liga_ute => _t('Ikke med i Bergen-ligaen', 'Not in the Bergen league');
  static String get a4_meg_velg_navn => _t('Velg navn', 'Choose name');
  static String get a4_meg_spraak => _t('Språk', 'Language');
  static String get a4_meg_favoritter => _t('Favoritter', 'Favourites');
  static String get a4_meg_nytt => _t('Nytt fra butikkene', 'News from the shops');
  static String get a4_meg_bli_kjent => _t('Bli kjent med Ærend', 'Get to know Ærend');
  static String get a4_meg_bli_kjent_sub => _t('Ægil-runden · fem stopp i appen', 'The Ægil tour · five stops in the app');
  /// «i dag» / «today» for the Ordrehistorikk row (English: its own short forms; Norwegian: OhCopy.dag as given).
  static String sistDag(DateTime d, String nb) {
    if (!_en) return nb;
    final n = DateTime.now();
    final diff = DateTime(n.year, n.month, n.day).difference(DateTime(d.year, d.month, d.day)).inDays;
    const dager = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    if (diff <= 0) return 'today';
    if (diff == 1) return 'yesterday';
    if (diff < 7) return dager[d.weekday - 1];
    return '${d.day}.${d.month}.';
  }

  static String adrType(String t) => switch (t) { 'home' => _t('Hjem', 'Home'), 'work' => _t('Jobb', 'Work'), _ => _t('Annen', 'Other') };
  static String get a4_meg_hjelp => _t('Hjelp og kontakt', 'Help and contact');

  // Ark · Slik får du poeng (slikPoeng)
  static const String a4_meg_slik_title = 'Slik får du poeng';
  static const String a4_meg_slik_linje = 'Poengene dine gjør tre ting: du bruker dem på hylla, de bestemmer nivået ditt, og de rangerer deg i ligaen hvis du blir med.';
  static const List<List<String>> a4_meg_poengrater = [
    ['Handel', '1 poeng per krone du handler for'],
    ['Første gang hos en ny butikk', '+50 poeng, én gang per butikk'],
    ['Dagens napp', '+5 poeng for dagens første funn, opptil 50 i måneden'],
    ['Ægils oppdrag', '+50 poeng når du fullfører'],
    ['Verving', '+200 poeng når vennen får sin første ordre levert'],
  ];
  static const Map<String, String> a4_meg_nivaa_gaver = {
    'Bronse': 'Gratis levering',
    'Sølv': 'Seks kanelboller',
    'Gull': 'Fiskesuppe for to',
    'Platina': 'Din egen båt i Vågen',
  };
  static String a4_meg_fra_poeng(int n, String gift) => 'Fra ${_nf(n)} poeng opptjent · f.eks. $gift';
  static const String a4_meg_du_er_her = 'Du er her';

  // Ark · Slik får du poeng (new Bergen, dark): the rates from points/rules.
  static String a4_meg_rate_kjop(int n) => '$n poeng per 10 kr du handler for';
  static const String a4_meg_rate_kr = '1 per kr';
  static String a4_meg_rate_per10(int n) => '$n per 10 kr';
  // Points plan Step 1: the rate as the panel sets it, «1 poeng per N kr».
  static String a4_meg_rate_kr_per_point(int kr) => kr == 1 ? '1 poeng per krone du handler for' : '1 poeng per $kr kr du handler for';
  static String a4_meg_rate_chip(int kr) => kr == 1 ? '1 per kr' : '1 per $kr kr';
  static String a4_meg_rate_forste(int n) => '+$n poeng, én gang per butikk';
  // Points plan Step 14 (§4c): «+5 poeng for dagens første funn, opptil 50 i måneden».
  static String a4_meg_rate_napp(int n, [int? maanedTak]) => maanedTak != null && maanedTak > 0
      ? '+$n poeng for dagens første funn, opptil $maanedTak i måneden'
      : '+$n poeng for dagens første funn';
  static String a4_meg_rate_verving(int n) => '+$n poeng når vennen får sin første ordre levert';
  static String a4_meg_du_er(String tier) => 'Du er $tier';
  static String a4_meg_poeng_opptjent(int n) => '${_nf(n)} poeng opptjent';
  static const String a4_meg_slik_s1 = '1 · Slik tjener du poeng';
  static const String a4_meg_slik_s1_under = 'Kommer automatisk når ordren er levert';
  static const String a4_meg_slik_s2 = '2 · Nivåene';
  static const String a4_meg_slik_s2_under = 'Hvert nivå åpner en ny hylle med premier';
  static String a4_meg_tier_rad(String name, int n) => '$name · ${_nf(n)} poeng';
  static String a4_meg_tier_eks(String gift) => gift.isEmpty ? '' : 'f.eks. $gift';
  static String a4_meg_tier_igjen(int n) => '${_nf(n)} igjen';
  static const String a4_meg_naadd_chip = 'Nådd';

  // Premier · Mine premier tom (new Bergen L7759–7784).
  static const String a4_hylla_ingen_enna = 'Ingen ennå';
  static const String a4_hylla_tom_tittel = 'Hylla di er tom, foreløpig';
  static const String a4_hylla_tom_linje = 'Premiene du henter for poengene dine ligger her. Sett en som mål, så hjelper Ægil deg dit.';
  static String a4_hylla_tom_nok(int k) => 'Du har allerede nok poeng til $k ${k == 1 ? 'premie' : 'premier'}. Hent en, så ligger den her.';
  static String a4_hylla_aa_bruke(String n) => '$n poeng å bruke';
  static const String a4_hylla_finn = 'Finn en premie';
  static const String a4_meg_bruk_senker_aldri = 'Å bruke poeng senker aldri nivået';
  static const String a4_meg_bruk_senker_sub = 'Nivået følger poengene du har tjent opp, ikke saldoen din';

  // Ark · Nivå
  static const String a4_meg_nivaa_title = 'Nivå';
  static String a4_meg_nivaa_linje(String name) => 'Du er på $name.';

  // Ark · Navn i ligaen (ligaNavn / ligaBli)
  static const String a4_meg_liga_bli_title = 'Bli med i Bergen-ligaen';
  static const String a4_meg_liga_navn_linje = 'Ligaen viser bare navnet du velger her. Fullt navn, adresse og hva du kjøper vises aldri — og vi henter ingenting automatisk.';
  static const String a4_meg_liga_steg1 = '1 · Velg visningsnavn';
  // Bergen Step 10: the name you write (`lnFelt`) and «Vær anonym».
  static const String a4_meg_liga_steg1_ny = '1 · Navnet ditt i ligaen';
  static const String a4_meg_liga_steg1_under = 'Skriv det du vil hete, eller vær anonym.';
  static const String a4_meg_liga_visningsnavn = 'VISNINGSNAVN';
  static const String a4_meg_liga_navn_hint = 'F.eks. Didrik M.';
  static const String a4_meg_liga_slik_ser = 'Slik ser andre deg';
  static const String a4_meg_liga_skriv_navn = 'Skriv et navn';
  static const String a4_meg_liga_anonym = 'Vær anonym';
  static String a4_meg_liga_anonym_under(String navn) => 'Du vises som «$navn». Ingen kan se at det er deg.';
  static String a4_meg_liga_anonym_paa(String navn) => 'Du er anonym · vises som $navn';
  static const String a4_meg_liga_anonym_av = 'Navnet ditt vises igjen';
  static const String a4_meg_liga_skriv_forst = 'Skriv et visningsnavn først';
  static const String a4_meg_liga_skriv_eller_anonym = 'Skriv et visningsnavn, eller velg anonym';
  static const String a4_meg_liga_steg1_tom = 'Ingenting vises før du velger';
  static String a4_meg_liga_valgt(String n) => 'Valgt: $n';
  static const String a4_meg_liga_maa_velges = 'Må velges';
  static const String a4_meg_liga_valgt_pill = 'Valgt';
  static const String a4_meg_liga_steg2 = '2 · Hvem ser navnet';
  static const String a4_meg_liga_aldri = 'Dette ser andre aldri';
  static const String a4_meg_liga_aldri_sub = 'Fullt navn, adresse, hva du kjøper eller hvem du verver';
  static const String a4_meg_liga_velg_forst = 'Velg et visningsnavn først';
  static String a4_meg_liga_bli_som(String n) => 'Bli med som $n';
  static const String a4_meg_liga_meld_av = 'Meld deg av ligaen';
  static const String a4_meg_navn_fornavn = 'Bare fornavnet ditt';
  static const String a4_meg_navn_initial = 'Fornavn og initial';
  static const String a4_meg_navn_bydel = 'Fornavn og bydel';
  static const String a4_meg_navn_anonym = 'Helt anonymt — ingen kan se at det er deg';
  static const String a4_meg_syn_title = 'HVEM SER NAVNET';
  static const List<List<String>> a4_meg_ligasyn = [
    ['alle', 'Alle i Bergen', 'Navnet ditt står i topplisten for hele byen'],
    ['bydel', 'Bare min bydel', 'Bare klatrere i bydelen din ser navnet ditt'],
    ['skjult', 'Skjult', 'Du står som «Skjult klatrer» — plassen og premien er din likevel'],
  ];
  static const String a4_meg_lagre = 'Lagre';
  static const String a4_meg_lagret = 'Lagret';
  static const String a4_meg_liga_vilkaar = 'Vilkår';

  // Ark · Krev alltid kode (kodeInnst)
  static const String a4_meg_kode_linje = 'Budet leverer bare til deg. Uten svar går ordren tilbake til butikken — aldri ved døren.';
  static const String a4_meg_slaa_paa = 'Slå på';
  static const String a4_meg_slaa_av = 'Slå av';
  static const String a4_meg_kode_alltid = 'Kode kreves alltid';
  static String a4_meg_kode_bare(int kr) => 'Kode kreves bare over $kr kr';

  // Ark · Anledninger
  static const String a4_meg_anl_linje = 'Personer og datoer du legger inn. Lagres bare for én påminnelse sju dager før — aldri en nedtelling, aldri to push. Kan fjernes når som helst.';
  static const String a4_meg_anl_legg = 'Legg til anledning';
  static const String a4_meg_anl_legg_sub = 'Navn, dato og hva det er';
  static const String a4_meg_anl_hvem = 'Hvem';
  static const String a4_meg_anl_hva = 'Hva (f.eks. Bursdag)';
  static const String a4_meg_anl_dato = 'Velg dato';
  static const String a4_meg_anl_fjern = 'Fjern';
  static const String a4_meg_lukk = 'Lukk';

  // Ark · Ukeshandel / Nivå 4
  static const String a4_meg_handleliste = 'Handleliste';
  static const String a4_meg_handleliste_tom = 'Lista er tom. Si «legg til melk» til Ægil, så havner det her.';
  static const String a4_meg_se_ukens_kurv = 'Se ukens kurv';
  // Customer Step 8 (design `kArk ukeshandel`, steg liste / kurv).
  static String a4_meg_liste_linje(int n) => '$n ting · synkes med Ægil · trykk for å hake av';
  static String a4_meg_middag(String dag) => 'Middag $dag';
  static const String a4_meg_middag_velg = 'Velg';
  static const String a4_meg_middag_hopp = 'Hopp over';
  static const String a4_meg_middag_ingen = 'Ingen middag planlagt';
  static const String a4_meg_middag_tittel = 'Middag';
  static const String a4_meg_middag_linje = 'Retter du har fått levert før. Ægil legger den i ukens kurv.';
  static const String a4_meg_middag_tom = 'Ingen leverte middager ennå · bestill en, så dukker den opp her.';
  static const String a4_meg_middag_fjern = 'Ingen middag';
  static String a4_meg_ukens_kurv(String kr) => 'Ukens kurv · $kr';
  static const String a4_meg_uke_linje4 = 'Fast bestilling · bygget mandag 10:00 · du kan endre til 18:00 · tak 900 kr';
  static const String a4_meg_uke_linje3 = 'Ægil har lagt den i kurven · se over før du betaler';
  static const String a4_meg_uke_linje2 = 'Forslag · ingenting er lagt i kurven før du trykker';
  static const String a4_meg_uke_tom = 'Ingen ukeskurv ennå · Ægil bygger den mandag 10:00 fra lista og middagene.';
  static const String a4_meg_uke_bygg = 'Bygg den nå';
  static const String a4_meg_uke_bygget = 'Ukens kurv er bygget';
  static const String a4_meg_uke_bestilt = 'Ukens kurv er bestilt';
  static const String a4_meg_uke_tak = 'Over ukens tak · ta ut noe før kassen';
  static String a4_meg_bytte(String ny, String gammel) => 'Bytte: $ny i stedet for $gammel';
  static const String a4_meg_bytte_svar = 'Si ja eller nei til byttet først.';
  static const String a4_meg_bytte_ja = 'Ja';
  static const String a4_meg_bytte_nei = 'Nei';
  static String a4_meg_sparing(String kr) => 'Sparing $kr mot referansepris';
  static const String a4_meg_til_kassen = 'Til kassen';
  static const String a4_meg_legg_i_kurven = 'Legg i kurven';
  static const String a4_meg_ikke_denne_uken = 'Ikke denne uken';
  static const String a4_meg_uke_i_kurven = 'Ukens kurv er i kurven';
  static const String a4_meg_uke_hoppet = 'Hoppet over denne uken';
  static const String a4_meg_uke_fjernet = 'Tatt ut av ukens kurv';
  static String a4_meg_uke_butikk(int n, int av, String butikk) => 'Butikk $n av $av · $butikk';
  static const String a4_meg_uke_betal = 'Betal med Vipps';
  static const String a4_meg_uke_vipps_feil = 'Vipps åpnet ikke · ordren venter på betaling under Bestillinger';
  static const String a4_meg_nivaa4_title = 'Fast bestilling · nivå 4';
  static const String a4_meg_nivaa4_linje = 'Ægil bygger kurven mandag 10:00, du kan endre til 18:00, tak 900 kr. Krever en Vipps-avtale for gjentakende trekk.';
  static const List<List<String>> a4_meg_nivaa4_rader = [
    ['Dag og tid', 'Mandag 10:00 · gjennomgang til 18:00'],
    ['Tak', 'Aldri over 900 kr'],
    ['Vipps-avtale', 'Gjentakende trekk · kan avsluttes når som helst'],
  ];
  static const String a4_meg_avbryt = 'Avbryt';
  static const String a4_meg_til_aegil = 'Til Ægil-innstillingene';

  // Ark · Språk
  static const String a4_meg_spraak_linje = 'Gjelder appen. Butikknavn og adresser oversettes ikke.';
  static const Map<String, String> a4_meg_spraak_navn = {
    'no': 'Norsk bokmål',
    'nb': 'Norsk bokmål',
    'nn': 'Norsk nynorsk',
    'en': 'English',
    'sv': 'Svenska',
    'da': 'Dansk',
    'es': 'Español',
  };

  // Ark · Hjelp / Om Ægil
  static const String a4_meg_hjelp_title = 'Hjelp';
  static const String a4_meg_hjelp_linje = 'Ægil svarer først. Et menneske tar over når du ber om det.';
  static const String a4_meg_spor_aegil = 'Spør Ægil';
  static const String a4_meg_spor_aegil_sub = 'Om ordrer, saldo og butikker';
  static const String a4_meg_menneske = 'Snakk med et menneske';
  static const String a4_meg_menneske_sub = 'Svar innen 2 timer';
  static const String a4_meg_om_aegil = 'Om Ægil';
  static const String a4_meg_om_aegil_linje = 'Ægil er en assistent laget av Ærend, ikke et menneske. Ægil gjør ingenting med pengene dine uten et trykk fra deg under nivå 3, og alt Ægil gjør kan angres i 7 dager. Ærend-innlegg i feeden skrives aldri i Ægils stemme.';

  // Ark · Gullbilletten din (billett) / Vilkår
  static const String a4_meg_billett_title = 'Gullbilletten din';
  static String a4_meg_billett_linje(int them, int me) => 'Gi $them poeng, få $me poeng når vennen din får sin første bestilling levert. Poengene lander på begge samtidig.';
  static const String a4_meg_delingskode = 'DIN DELINGSKODE';
  static const String a4_meg_vilkaar = 'Vilkår';
  static const String a4_meg_del_billetten = 'Del gullbilletten';
  static const String a4_meg_billettene_dine = 'BILLETTENE DINE';
  static const String a4_meg_ingen_grense = 'Ingen grense';
  static String a4_meg_maks_mnd(int n) => 'Maks $n i måneden';
  static const String a4_meg_venner_vervet = 'venner vervet';
  static String a4_meg_vervet_poeng(int points, int per) => '${_nf(points)} poeng hentet inn · $per for hver ny';
  static const String a4_meg_ingen_merke = 'INGEN MERKE ENNÅ';
  static String a4_meg_naadd(String name) => '${name.toUpperCase()} NÅDD';
  static String a4_meg_neste_billett(String name, int at, int bonus) => '$name ved $at vervede · +${_nf(bonus)} bonus';
  static const String a4_meg_toppen = 'Du har nådd toppen av billettstigen';
  static String a4_meg_igjen(int n) => '$n igjen';
  static const String a4_meg_neste_venn = 'Neste venn';
  static const String a4_meg_lastet_ned = 'Lastet ned';
  static String a4_meg_verv_mnd(int n, int cap) => n == 0 ? 'Ingen vervet denne måneden ennå — del billetten, så teller neste bestilling.' : 'Du har vervet $n denne måneden${cap > 0 ? ' av maks $cap' : ''}.';
  static const String a4_meg_vilkaar_title = 'Vilkår for poeng';
  static const String a4_meg_vilkaar_linje = 'Poeng er ikke penger og kan ikke veksles i kroner.';
  // Points plan Step 10 (points spec §9): the Gullbillett terms from the server's numbers (`points/me/referral`); the
  // ladder is retired. Without the payload the spec's defaults are shown.
  // Points plan Step 13: the boat in Vågen.
  static String a4_meg_baat_rad(String? navn) => navn == null || navn.isEmpty ? 'Båten din i Vågen' : 'Båten din · $navn';
  static String a4_meg_baat_under(String? state, bool vist) => switch (state) {
        null => 'Gi den et navn',
        'pending' => 'Navnet venter på godkjenning',
        'rejected' => 'Navnet ble ikke godkjent · prøv et annet',
        _ => vist ? 'Ligger i Vågen på Hjem' : 'Vises på Hjem når du er Platina',
      };
  static const String a4_meg_baat_tittel = 'Gi båten din et navn';
  static const String a4_meg_baat_linje = 'Høyst 20 tegn. En person godkjenner navnet før båten vises.';
  static const String a4_meg_baat_lagre = 'Lagre navnet';
  static const String a4_meg_baat_sendt = 'Navnet er sendt til godkjenning';
  static const String a4_meg_baat_feil = 'Navnet kan ikke brukes';

  // Points plan follow-up (points spec §6.2 send).
  static const String a4_hylla_send_adresse = 'Hvor skal premien sendes?';
  static const String a4_hylla_send_adresse_sub = 'Butikken pakker og sender den når du har bekreftet adressen.';
  static const String a4_hylla_send_bekreft = 'Bekreft adressen';
  static const String a4_hylla_send_navn = 'Navn';
  static const String a4_hylla_send_gate = 'Gateadresse';
  static const String a4_hylla_send_postnr = 'Postnummer';
  static const String a4_hylla_send_sted = 'Sted';
  static const String a4_hylla_send_mangler = 'Fyll ut navn, adresse, postnummer og sted';
  static String a4_hylla_send_bekreftet(String butikk) => butikk.isEmpty ? 'Adressen er sendt til butikken' : 'Adressen er sendt til $butikk';
  static const String a4_hylla_send_paa_vei = 'På vei';
  static String a4_hylla_send_sporing(String nr) => 'Sporingsnummer $nr';
  static const String a4_hylla_send_uten_sporing = 'Butikken har sendt den';
  static const String a4_hylla_send_mottatt = 'Jeg har fått den';
  static const String a4_hylla_send_kos = 'Kos deg med premien';

  // Points plan Step 12: a premiekupong from Ukens led.
  static const String a4_hylla_kupong_tittel = 'Bruk premiekupongen?';
  static String a4_hylla_kupong_linje(String premie, String hylle) => '$premie for 0 poeng. Kupongen gjelder én premie opp til $hylle-hylla.';
  static const String a4_hylla_kupong_bruk = 'Bruk kupongen';
  static const String a4_hylla_kupong_ikke = 'Ikke nå';
  static String a4_hylla_kupong_hentet(String premie) => '$premie er din · 0 poeng';

  // Points plan Step 12: «Slik får du poeng» › Fjordløpet.
  static String a4_meg_rate_fjordlopet(List<int> p, int pb, int cap) =>
      'Mens du venter: ${p[0]} / ${p[1]} / ${p[2]} poeng for Bøye 1, Bøye 2 og Bryggen, +$pb for ny rekord, høyst $cap per bestilling. Gis når ærendet er levert.';

  static List<List<String>> a4_meg_vilkaar_rader(Referral? r) {
    final hver = r?.pointsForMe ?? 200;
    final kr = ((r?.minOrderOre ?? 15000) / 100).floor();
    final mnd = r?.monthlyCap ?? 5;
    final aar = r?.yearlyCap ?? 25;
    return [
      ['Verving', '$hver poeng til hver når vennens første ordre med minst $kr kr i varer er levert'],
      ['Grenser', '$mnd venner med poeng i måneden og $aar i året. Flere kan bli med, uten poeng. Samme nummer, kort eller telefon gir ingen poeng.'],
      // Points plan Step 14 (§4c, points spec §3): the inactivity rule.
      ['Poeng', 'Utløper ikke så lenge du har fått levert en ordre de siste 12 månedene'],
      ['Ligaen', 'Krever at du melder deg på, og viser bare navnet du selv velger'],
    ];
  }

  // Ark · Nivå (detail)
  static String a4_meg_poeng_til(String next) => 'poeng til $next';
  static const String a4_meg_hoyeste_linje = 'poeng opptjent — høyeste nivå';
  static String a4_meg_opptjent_12(int n) => 'Opptjent siste 12 måneder: ${_nf(n)}';
  static const String a4_meg_da_aapner = 'Da åpner disse på hylla di:';
  // Points plan Step 2 (the 24des level sheet `phNiv`): the next shelf, the pace and the margin, all from the API.
  static String a4_meg_aapner_paa(String neste) => 'Dette åpner på $neste';
  static String a4_meg_tempo(int perMonth, int months) =>
      'Med rundt ${_nf(perMonth)} poeng i måneden er du der om ca. ${months == 1 ? 'én måned' : '$months måneder'}.';
  static const String a4_meg_tempo_topp = 'Du har det høyeste nivået.';
  static String a4_meg_margin(int n, String tier) => '${_nf(n)} poeng over grensen for $tier';
  static const String a4_meg_hele_hylla = 'Hele hylla er åpen for deg.';
  static String a4_meg_vurdering(String date, String tier) => 'Neste vurdering $date · du holder $tier.';
  static String a4_meg_vurdering_gap(String date, int gap, String tier) => 'Neste vurdering $date · du er ${_nf(gap)} poeng unna å bli på $tier.';
  static const String a4_meg_nivaa_note_punkt = 'Nivået påvirkes aldri av at du bruker poeng.';

  // Ark · Ukeshandel / Hjelp / Språk / Betaling / Adresser
  static const String a4_meg_aegil_la_til = 'Ægil la til';
  static const String a4_meg_kjopt = 'Kjøpt';
  static const String a4_meg_om_aegil_sub = 'AI-opplysning · vilkår';
  static const List<List<String>> a4_meg_spraak_valg = [
    ['no', 'Norsk bokmål'],
    ['en', 'English'],
    ['sv', 'Svenska'],
    ['da', 'Dansk'],
    ['es', 'Español'],
  ];
  static const String a4_meg_betaling_linje = 'Vipps er standard. Kort brukes bare hvis Vipps feiler.';
  static const String a4_meg_betaling_standard = 'Standard — raskest i Norge';
  static const String a4_meg_reserve = 'Reserve';
  static const String a4_meg_betaling_kort = 'Kort og betalingsmåter';
  static const String a4_meg_adresser_linje = 'Dørteksten tolkes til chips. Samtykke styrer om budene ser den.';

  // Premiehylla (design `Premiehylla` ≈L6177)
  static const String a4_hylla_kode = 'Kode';
  static String a4_hylla_dager_igjen(int n) => '$n dager igjen';
  static String a4_hylla_aktive(int n) => '$n ${n == 1 ? 'aktiv' : 'aktive'}';
  static const String a4_hylla_intro_l = 'Prisene står i poeng. Sett én som mål, så følger Ægil deg dit.';
  static const String a4_hylla_velger_linje_l = 'En premie som passer deg';
  static const String a4_hylla_nivaa_kicker = 'NIVÅ';
  static String a4_hylla_poeng_tx(int n) => '${_nf(n)} poeng';
  static const String a4_hylla_chip_klar = 'Klar';
  static const String a4_hylla_chip_sendt = 'Sendt';
  static const String a4_hylla_chip_brukt = 'Brukt';
  static const String a4_hylla_chip_utlopt = 'Utløpt';
  // Points plan Step 3 (points spec §6.3): the rest of Mine premier's states, the hold-to-claim and the celebration.
  static const String a4_hylla_chip_paavei = 'På vei';
  // Points plan Step 4 (`phBong`, auto): free delivery — where it applies, and the switch for the next order.
  static const String a4_hylla_auto_gjelder = 'Gjelder alle butikker i Ærend. Leveringen blir 0 kr';
  static const String a4_hylla_auto_bruk = 'Bruk på neste bestilling';
  static const String a4_hylla_auto_bruk_av = 'Spares til senere · du kan slå den på i kassen';
  static const String a4_hylla_chip_angret = 'Angret';
  static const String a4_hylla_chip_gitt = 'Gitt';
  static const String a4_hylla_chip_feilet = 'Feilet';
  static const String a4_hylla_chip_ferdig_tid = 'Ferdig';
  // A finished premie's line (T3: a used kode card still said «Kode vises her · vis den i butikken»).
  static String a4_hylla_ferdig(String status) => switch (status) {
        'brukt' => 'Premien er brukt',
        'angret' => 'Angret · poengene er tilbake',
        'gitt' => 'Gitt til klubben',
        'feilet' => 'Kunne ikke leveres · poengene er tilbake',
        _ => 'Utløpt · kan ikke brukes lenger',
      };
  static String a4_hylla_saldo(int n) => 'Saldo ${nf(n)}';
  static String a4_hylla_etter(int n) => 'Etter: ${nf(n)} poeng';
  static const String a4_hylla_hold = 'Hold for å hente';
  static const String a4_hylla_holder = 'Hold …';
  static const String a4_hylla_hold_hint = 'Hold inne til knappen er full';
  static const String a4_hylla_fest_kicker = 'PREMIE HENTET';
  static const String a4_hylla_fest_tittel = 'Den er din!';
  static const String a4_hylla_fest_lukk = 'Se Mine premier';
  static const String a4_premie_vilkaar_utsolgt = 'Utsolgt';
  static const String a4_premie_vilkaar_utsolgt_sub = 'Kommer tilbake neste måned';
  static const String a4_hylla_detaljer = 'Detaljer';
  static const String a4_hylla_utsolgt = 'UTSOLGT';
  static const String a4_hylla_maal_merke = 'MÅL';
  static const String a4_hylla_title = 'Premiehylla';
  static const String a4_hylla_sub = 'Bytt poeng i noe godt fra Bergen';
  static const String a4_hylla_maalet_ditt = 'MÅLET DITT';
  static const String a4_hylla_sett_maal = 'Sett en premie som mål';
  static String a4_hylla_klar(String label) => '$label er klar å hente';
  static String a4_hylla_til(int n, String label) => '${_nf(n)} poeng til ${label.toLowerCase()}';
  static const String a4_hylla_mine = 'Mine premier';
  static String a4_hylla_aapent(String tier) => 'Åpent på $tier';
  static String a4_hylla_klare(int n) => '$n klare å hente';
  static const String a4_hylla_intro = 'Hylla denne måneden. Prisene står i poeng — aldri i kroner. Sett én premie som mål, så følger Ægil deg dit.';
  static const String a4_hylla_hent = 'Hent';
  static const String a4_hylla_sett_som_maal = 'Sett som mål';
  static const String a4_hylla_er_maal_kn = 'Dette er målet ditt';
  static const String a4_hylla_er_maal = 'Er allerede målet ditt';
  static String a4_hylla_satt_maal(int igjen) => 'Satt som mål · ${_nf(igjen < 0 ? 0 : igjen)} poeng igjen';
  static const String a4_hylla_utsolgt_mnd = 'Utsolgt denne måneden';
  static const String a4_hylla_hentet_mnd = 'Allerede hentet';
  static const String a4_hylla_hent_kupong = 'Hent med kupong';
  static String a4_hylla_utsolgt_toast(String name) => '$name er utsolgt denne måneden';
  static String a4_hylla_igjen(int n) => '${_nf(n)} poeng igjen';
  static const String a4_hylla_velger = 'Ægil velger';
  static const String a4_hylla_velger_linje = 'Verdi minst 300 kr · en premie som passer deg';
  static String a4_hylla_fra(int n) => 'Fra ${_nf(n)} poeng';
  static const String a4_hylla_velger_pris_tom = 'Ægil ser på hylla';
  static const String a4_hylla_la_aegil = 'La Ægil velge';
  static String a4_hylla_laast(String next) => 'Låst til $next';
  static String a4_hylla_laast_sub(String next) => 'Disse legger seg på hylla di når du når $next. Poengene du bruker nå senker aldri metallet ditt.';
  static String a4_hylla_krav(String tier, int til) => 'Fra $tier · ${_nf(til)} poeng til';
  static const String a4_hylla_60 = 'Premier gjelder i 60 dager fra du henter dem. Utsolgte kommer tilbake neste måned.';
  static const String a4_hylla_dette_skjer = 'Dette skjer';
  static const String a4_hylla_gyldighet = 'Gyldighet';
  static const String a4_hylla_60_dager = 'Gjelder i 60 dager';
  static String a4_hylla_gyldig_dager(int d) => 'Gjelder i $d dager';

  // Ark · Vilkår for premier (new Bergen `premieVilkaar`, L20250; Gap Step 3)
  static const String a4_premie_vilkaar_title = 'Vilkår for premier';
  static const String a4_premie_vilkaar_linje = 'Poeng er ikke penger og kan ikke veksles i kroner.';
  static const String a4_premie_vilkaar_gyldighet = 'Gyldighet';
  static String a4_premie_vilkaar_gyldig(int d) => 'En hentet premie gjelder i $d dager';
  static const String a4_premie_vilkaar_partner = 'Partnerpremier';
  static const String a4_premie_vilkaar_partner_sub = 'Butikken står for varen, Ærend for poengprisen';
  static const String a4_premie_vilkaar_poeng = 'Poeng';
  static String a4_premie_vilkaar_poeng_sub(int m) => 'Utløper ikke så lenge du har fått levert en ordre de siste $m månedene';
  static const String a4_hylla_poeng_etter = 'Poeng etter';
  static String a4_hylla_hent_for(int n) => 'Hent for ${_nf(n)} poeng';
  static String a4_hylla_hentet(String name) => '$name ligger under Mine premier';
  static const String a4_hylla_feil = 'Kunne ikke hente premien akkurat nå.';
  // V2-NET-01: the shelf could not be read (offline, 5xx).
  static String get v2_hylla_feil_title => _t('Fikk ikke hentet premiehylla', 'Could not load the prize shelf');
  static String get v2_hylla_feil_text => _t('Sjekk nettet og prøv igjen.', 'Check your connection and try again.');
  static String get v2_hylla_feil_cta => _t('Prøv igjen', 'Try again');
  static const String a4_hylla_baat_linje = 'Båten din legges i Vågen på Hjem, med navnet på skroget. Navnet blir sett over av et menneske før båten legges ut.';
  static const String a4_hylla_baat_hint = 'Gi båten et navn';
  static const String a4_hylla_baat_skjer = 'Båten din legges i Vågen';
  static const String a4_hylla_baat_gyldig = 'Ligger der så lenge du er på Platina';
  static const String a4_hylla_baat_cta = 'Legg båten i Vågen';
  static const String a4_hylla_baat_navn_forst = 'Gi båten et navn først';

  static String _nf(int n) {
    final s = n.abs().toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
      b.write(s[i]);
    }
    return (n < 0 ? '-' : '') + b.toString();
  }

  static String nf(int n) => _nf(n);
}
