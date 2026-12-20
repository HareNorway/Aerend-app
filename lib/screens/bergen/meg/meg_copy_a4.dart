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
  static String a4_meg_fra(String name, String bydel) => _t('$name fra $bydel', '$name from $bydel');
  static const String a4_meg_bydel = 'Møhlenpris';
  static const String a4_meg_region = 'Bergenhus';
  static String get a4_meg_premie_levering => _t('Premie: gratis levering', 'Prize: free delivery');
  static String a4_meg_premie(String navn) => _t('Premie: ${navn.isEmpty ? navn : navn[0].toLowerCase() + navn.substring(1)}', 'Prize: ${navn.isEmpty ? navn : navn[0].toLowerCase() + navn.substring(1)}');
  static String get a4_meg_gullbilletten => _t('Gullbilletten', 'Golden ticket');
  static String a4_meg_gi_faa(int give, int get) => _t('Gi $give · få $get poeng', 'Give $give · get $get points');
  // With points off there is no reward to promise (T3 PTS-A12).
  static String get a4_meg_del_uten_poeng => _t('Del Ærend med en venn', 'Share Ærend with a friend');
  static String a4_meg_gi_faa_kode(int give, int get, String code) => _t('Gi $give poeng, få $get poeng · $code', 'Give $give points, get $get points · $code');
  static String get a4_meg_del => _t('Del', 'Share');
  static String a4_meg_del_tekst(int points, String code, String? link) => _t(
      'Her er en gullbillett til Ærend: bruk koden $code, så får vi $points poeng hver når din første bestilling er levert.${link == null ? '' : ' $link'}',
      'Here is a golden ticket to Ærend: use the code $code and we both get $points points when your first order is delivered.${link == null ? '' : ' $link'}');
  static String a4_meg_kopiert(String code) => _t('Gullbilletten $code er kopiert', 'Golden ticket $code is copied');

  // Poeng card
  static String get a4_meg_ditt_nivaa => _t('DITT NIVÅ', 'YOUR TIER');
  static String a4_meg_til_neste(int n, String next) => _t('${_nf(n)} poeng til $next', '${_nf(n)} points to ${nivaaVis(next)}');
  static String get a4_meg_hoyeste => _t('Høyeste nivå', 'Highest level');
  static String get a4_meg_naa => _t('NÅ', 'NOW');
  static String get a4_meg_poeng_bruke => _t('POENG Å BRUKE', 'POINTS TO SPEND');
  static String a4_meg_opptjent(int n) => _t('Opptjent i alt: ${_nf(n)} poeng', 'Earned in total: ${_nf(n)} points');
  static String get a4_meg_poeng => _t('poeng', 'points');
  static String a4_meg_kommer(int n) => _t('+${_nf(n)} kommer når ordren er levert', '+${_nf(n)} coming when the order is delivered');
  /// Points spec P4: the balance expires after 12 months without a delivered order (`/points/me` `expiring_soon`).
  static String a4_meg_utloper(int n, DateTime d) => _t(
      '${_nf(n)} poeng utløper ${d.day}. ${cus_meg_maaneder[d.month - 1].toLowerCase()} · en levert ordre før det beholder dem',
      '${_nf(n)} points expire ${d.day} ${_maanederEn[d.month - 1]} · a delivered order before then keeps them');
  static String a4_meg_maal(String label, int igjen) => _t('Mål: ${label.toLowerCase()} · ${_nf(igjen)} poeng igjen', 'Goal: ${label.toLowerCase()} · ${_nf(igjen)} points left');
  static String a4_meg_maal_klar(String label) => _t('Mål: ${label.toLowerCase()} · klar', 'Goal: ${label.toLowerCase()} · ready');
  static String get a4_meg_hent_premien => _t('Hent premien', 'Claim the prize');
  static String get a4_meg_premiehylla => _t('Premiehylla', 'Prize shelf');
  static String get a4_meg_slik => _t('Slik får\ndu poeng', 'How to earn\npoints');

  // Meg-rader
  static String get a4_meg_rad_nivaa => _t('Nivå', 'Tier');
  static String get a4_meg_nivaa_note => _t('Nivået påvirkes aldri av at du bruker poeng', 'Spending points never lowers your tier');
  static String a4_meg_avstand(int n, String next) => _t('${_nf(n)} til $next', '${_nf(n)} to ${nivaaVis(next)}');
  /// V2 English: the server's tier names as labels (Bronse/Sølv/Gull/Platina); any other name is shown as sent.
  static String nivaaVis(String navn) => !_en
      ? navn
      : switch (navn.toLowerCase()) {
          'bronse' => 'Bronze',
          'sølv' || 'solv' => 'Silver',
          'gull' => 'Gold',
          'platina' => 'Platinum',
          _ => navn,
        };
  /// «poeng til » before the next tier's name on the Meg level card.
  static String get a4_meg_poeng_til_kort => _t('poeng til ', 'points to ');
  static const List<String> _maanederEn = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  static String get a4_meg_rad_liga => _t('Bergen-ligaen', 'Bergen league');
  static String get a4_meg_liga_med => _t('Du klatrer denne måneden', 'You are climbing this month');
  static String get a4_meg_liga_ute => _t('Ikke med · bli med når du vil', 'Not in · join whenever you like');
  static String get a4_meg_bli_med => _t('Bli med', 'Join');
  static String a4_meg_plass(int rank) => _t('$rank. plass', '#$rank');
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
  static String get cus_meg_oppdrag_feil => _t('Fikk ikke svar fra Ægil akkurat nå.', 'No answer from Ægil right now.');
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
  static String get cus_hylla_angre => _t('Angre', 'Undo');
  static String cus_hylla_angre_til(String kl) => _t('Poengene kommer tilbake · til kl $kl', 'The points come back · until $kl');
  static String get cus_hylla_angre_cta => _t('Angre premien', 'Undo the prize');
  static String cus_hylla_angret(int poeng) => _t('Angret · ${_nf(poeng)} poeng er tilbake', 'Undone · ${_nf(poeng)} points are back');
  static String get cus_hylla_angre_feil => _t('Fikk ikke angret akkurat nå.', "Couldn't undo right now.");
  static String get cus_hylla_maal_feil => _t('Fikk ikke satt målet akkurat nå.', "Couldn't set the goal right now.");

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
  static String get a4_meg_lagret_feil => _t('Fikk ikke lagret. Prøv igjen.', "Couldn't save. Try again.");
  static const String a4_meg_paa = 'På';
  static String get a4_meg_nytt_pill => _t('Nytt', 'New');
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
  static String get a4_hylla_ingen_enna => _t('Ingen ennå', 'None yet');
  static String get a4_hylla_tom_tittel => _t('Hylla di er tom, foreløpig', 'Your shelf is empty, for now');
  static String get a4_hylla_tom_linje => _t('Premiene du henter for poengene dine ligger her. Sett en som mål, så hjelper Ægil deg dit.', 'The prizes you claim with your points live here. Set one as a goal and Ægil helps you get there.');
  static String a4_hylla_tom_nok(int k) => _t('Du har allerede nok poeng til $k ${k == 1 ? 'premie' : 'premier'}. Hent en, så ligger den her.',
      'You already have enough points for $k ${k == 1 ? 'prize' : 'prizes'}. Claim one and it shows up here.');
  static String a4_hylla_aa_bruke(String n) => _t('$n poeng å bruke', '$n points to spend');
  static String get a4_hylla_finn => _t('Finn en premie', 'Find a prize');
  static String get a4_meg_bruk_senker_aldri => _t('Å bruke poeng senker aldri nivået', 'Spending points never lowers your tier');
  static String get a4_meg_bruk_senker_sub => _t('Nivået følger poengene du har tjent opp, ikke saldoen din', 'Your tier follows the points you have earned, not your balance');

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
  /// V2 English: a [a4_meg_ligasyn] row's label for display (the list itself stays Norwegian: the liga sheet reads it).
  static String a4_meg_syn_vis(String key, String no) => _t(no, switch (key) { 'alle' => 'Everyone in Bergen', 'bydel' => 'Only my district', 'skjult' => 'Hidden', _ => no });
  static const String a4_meg_lagre = 'Lagre';
  static String get a4_meg_lagret => _t('Lagret', 'Saved');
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
  static String get a4_meg_lukk => _t('Lukk', 'Close');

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
  static String get a4_meg_billett_title => _t('Gullbilletten din', 'Your golden ticket');
  static String a4_meg_billett_linje(int them, int me) => _t('Gi $them poeng, få $me poeng når vennen din får sin første bestilling levert. Poengene lander på begge samtidig.',
      'Give $them points, get $me points when your friend gets their first order delivered. The points land on both of you at the same time.');
  static String get a4_meg_delingskode => _t('DIN DELINGSKODE', 'YOUR SHARE CODE');
  static String get a4_meg_vilkaar => _t('Vilkår', 'Terms');
  static String get a4_meg_del_billetten => _t('Del gullbilletten', 'Share the golden ticket');
  static String get a4_meg_billettene_dine => _t('BILLETTENE DINE', 'YOUR TICKETS');
  static String get a4_meg_ingen_grense => _t('Ingen grense', 'No limit');
  static String a4_meg_maks_mnd(int n) => _t('Maks $n i måneden', 'Max $n a month');
  static String get a4_meg_venner_vervet => _t('venner vervet', 'friends invited');
  static String a4_meg_vervet_poeng(int points, int per) => _t('${_nf(points)} poeng hentet inn · $per for hver ny', '${_nf(points)} points earned · $per for each new one');
  static String get a4_meg_ingen_merke => _t('INGEN MERKE ENNÅ', 'NO BADGE YET');
  static String a4_meg_naadd(String name) => _t('${name.toUpperCase()} NÅDD', '${name.toUpperCase()} REACHED');
  static String a4_meg_neste_billett(String name, int at, int bonus) => _t('$name ved $at vervede · +${_nf(bonus)} bonus', '$name at $at invited · +${_nf(bonus)} bonus');
  static String get a4_meg_toppen => _t('Du har nådd toppen av billettstigen', 'You have reached the top of the ticket ladder');
  static String a4_meg_igjen(int n) => _t('$n igjen', '$n left');
  static String get a4_meg_neste_venn => _t('Neste venn', 'Next friend');
  static String get a4_meg_lastet_ned => _t('Lastet ned', 'Downloaded');
  static String a4_meg_verv_mnd(int n, int cap) => _t(
      n == 0 ? 'Ingen vervet denne måneden ennå — del billetten, så teller neste bestilling.' : 'Du har vervet $n denne måneden${cap > 0 ? ' av maks $cap' : ''}.',
      n == 0 ? 'No one invited this month yet — share the ticket and the next order counts.' : 'You have invited $n this month${cap > 0 ? ' of max $cap' : ''}.');
  static String get a4_meg_vilkaar_title => _t('Vilkår for poeng', 'Points terms');
  static String get a4_meg_vilkaar_linje => _t('Poeng er ikke penger og kan ikke veksles i kroner.', 'Points are not money and cannot be exchanged for kroner.');
  // Points plan Step 10 (points spec §9): the Gullbillett terms from the server's numbers (`points/me/referral`); the
  // ladder is retired. Without the payload the spec's defaults are shown.
  // Points plan Step 13: the boat in Vågen.
  static String a4_meg_baat_rad(String? navn) => navn == null || navn.isEmpty ? _t('Båten din i Vågen', 'Your boat in Vågen') : _t('Båten din · $navn', 'Your boat · $navn');
  static String a4_meg_baat_under(String? state, bool vist) => switch (state) {
        null => _t('Gi den et navn', 'Give it a name'),
        'pending' => _t('Navnet venter på godkjenning', 'The name is waiting for approval'),
        'rejected' => _t('Navnet ble ikke godkjent · prøv et annet', 'The name was not approved · try another'),
        _ => vist ? _t('Ligger i Vågen på Hjem', 'In Vågen on Home') : _t('Vises på Hjem når du er Platina', 'Shows on Home when you are Platinum'),
      };
  static String get a4_meg_baat_tittel => _t('Gi båten din et navn', 'Name your boat');
  static String get a4_meg_baat_linje => _t('Høyst 20 tegn. En person godkjenner navnet før båten vises.', '20 characters at most. A person approves the name before the boat is shown.');
  static String get a4_meg_baat_lagre => _t('Lagre navnet', 'Save the name');
  static String get a4_meg_baat_sendt => _t('Navnet er sendt til godkjenning', 'The name is sent for approval');
  static String get a4_meg_baat_feil => _t('Navnet kan ikke brukes', "That name can't be used");

  // Points plan follow-up (points spec §6.2 send).
  static String get a4_hylla_send_adresse => _t('Hvor skal premien sendes?', 'Where should the prize be sent?');
  static String get a4_hylla_send_adresse_sub => _t('Butikken pakker og sender den når du har bekreftet adressen.', 'The shop packs and sends it once you have confirmed the address.');
  static String get a4_hylla_send_bekreft => _t('Bekreft adressen', 'Confirm the address');
  static String get a4_hylla_send_navn => _t('Navn', 'Name');
  static String get a4_hylla_send_gate => _t('Gateadresse', 'Street address');
  static String get a4_hylla_send_postnr => _t('Postnummer', 'Postcode');
  static String get a4_hylla_send_sted => _t('Sted', 'Town');
  static String get a4_hylla_send_mangler => _t('Fyll ut navn, adresse, postnummer og sted', 'Fill in name, address, postcode and town');
  static String a4_hylla_send_bekreftet(String butikk) => butikk.isEmpty ? _t('Adressen er sendt til butikken', 'The address is sent to the shop') : _t('Adressen er sendt til $butikk', 'The address is sent to $butikk');
  static String get a4_hylla_send_paa_vei => _t('På vei', 'On its way');
  static String a4_hylla_send_sporing(String nr) => _t('Sporingsnummer $nr', 'Tracking number $nr');
  static String get a4_hylla_send_uten_sporing => _t('Butikken har sendt den', 'The shop has sent it');
  static String get a4_hylla_send_mottatt => _t('Jeg har fått den', "I've received it");
  static String get a4_hylla_send_kos => _t('Kos deg med premien', 'Enjoy your prize');

  // Points plan Step 12: a premiekupong from Ukens led.
  static String get a4_hylla_kupong_tittel => _t('Bruk premiekupongen?', 'Use the prize coupon?');
  static String a4_hylla_kupong_linje(String premie, String hylle) => _t('$premie for 0 poeng. Kupongen gjelder én premie opp til $hylle-hylla.', '$premie for 0 points. The coupon covers one prize up to the ${nivaaVis(hylle)} shelf.');
  static String get a4_hylla_kupong_bruk => _t('Bruk kupongen', 'Use the coupon');
  static String get a4_hylla_kupong_ikke => _t('Ikke nå', 'Not now');
  static String a4_hylla_kupong_hentet(String premie) => _t('$premie er din · 0 poeng', '$premie is yours · 0 points');

  // Points plan Step 12: «Slik får du poeng» › Fjordløpet.
  static String a4_meg_rate_fjordlopet(List<int> p, int pb, int cap) =>
      'Mens du venter: ${p[0]} / ${p[1]} / ${p[2]} poeng for Bøye 1, Bøye 2 og Bryggen, +$pb for ny rekord, høyst $cap per bestilling. Gis når ærendet er levert.';

  static List<List<String>> a4_meg_vilkaar_rader(Referral? r) {
    final hver = r?.pointsForMe ?? 200;
    final kr = ((r?.minOrderOre ?? 15000) / 100).floor();
    final mnd = r?.monthlyCap ?? 5;
    final aar = r?.yearlyCap ?? 25;
    return [
      [_t('Verving', 'Referrals'), _t('$hver poeng til hver når vennens første ordre med minst $kr kr i varer er levert', '$hver points each when your friend\'s first order with at least $kr kr of items is delivered')],
      [_t('Grenser', 'Limits'), _t('$mnd venner med poeng i måneden og $aar i året. Flere kan bli med, uten poeng. Samme nummer, kort eller telefon gir ingen poeng.', '$mnd friends with points a month and $aar a year. More can join, without points. The same number, card or phone gives no points.')],
      // Points plan Step 14 (§4c, points spec §3): the inactivity rule.
      [_t('Poeng', 'Points'), _t('Utløper ikke så lenge du har fått levert en ordre de siste 12 månedene', 'Never expire as long as you have had an order delivered in the last 12 months')],
      [_t('Ligaen', 'The league'), _t('Krever at du melder deg på, og viser bare navnet du selv velger', 'You have to sign up, and it only shows the name you choose')],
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
  static String get a4_meg_adresser_linje => _t('Dørteksten tolkes til chips. Samtykke styrer om budene ser den.', 'The door note is turned into chips. Consent decides whether couriers see it.');

  // Premiehylla (design `Premiehylla` ≈L6177)
  static String get a4_hylla_kode => _t('Kode', 'Code');
  static String a4_hylla_dager_igjen(int n) => _t('$n dager igjen', n == 1 ? '1 day left' : '$n days left');
  static String a4_hylla_aktive(int n) => _t('$n ${n == 1 ? 'aktiv' : 'aktive'}', '$n active');
  static String get a4_hylla_intro_l => _t('Prisene står i poeng. Sett én som mål, så følger Ægil deg dit.', 'Prices are in points. Set one as a goal and Ægil follows you there.');
  static String get a4_hylla_velger_linje_l => _t('En premie som passer deg', 'A prize that suits you');
  static String get a4_hylla_nivaa_kicker => _t('NIVÅ', 'TIER');
  static String a4_hylla_poeng_tx(int n) => _t('${_nf(n)} poeng', '${_nf(n)} points');
  static String get a4_hylla_chip_klar => _t('Klar', 'Ready');
  static String get a4_hylla_chip_sendt => _t('Sendt', 'Sent');
  static String get a4_hylla_chip_brukt => _t('Brukt', 'Used');
  static String get a4_hylla_chip_utlopt => _t('Utløpt', 'Expired');
  // Points plan Step 3 (points spec §6.3): the rest of Mine premier's states, the hold-to-claim and the celebration.
  static String get a4_hylla_chip_paavei => _t('På vei', 'On its way');
  // Points plan Step 4 (`phBong`, auto): free delivery — where it applies, and the switch for the next order.
  static String get a4_hylla_auto_gjelder => _t('Gjelder alle butikker i Ærend. Leveringen blir 0 kr', 'Valid at every shop in Ærend. Delivery becomes 0 kr');
  static String get a4_hylla_auto_bruk => _t('Bruk på neste bestilling', 'Use on next order');
  static String get a4_hylla_auto_bruk_av => _t('Spares til senere · du kan slå den på i kassen', 'Saved for later · you can switch it on at checkout');
  static String get a4_hylla_chip_angret => _t('Angret', 'Undone');
  static String get a4_hylla_chip_gitt => _t('Gitt', 'Given');
  static String get a4_hylla_chip_feilet => _t('Feilet', 'Failed');
  static String get a4_hylla_chip_ferdig_tid => _t('Ferdig', 'Done');
  // A finished premie's line (T3: a used kode card still said «Kode vises her · vis den i butikken»).
  static String a4_hylla_ferdig(String status) => switch (status) {
        'brukt' => _t('Premien er brukt', 'The prize is used'),
        'angret' => _t('Angret · poengene er tilbake', 'Undone · the points are back'),
        'gitt' => _t('Gitt til klubben', 'Given to the club'),
        'feilet' => _t('Kunne ikke leveres · poengene er tilbake', 'Could not be delivered · the points are back'),
        _ => _t('Utløpt · kan ikke brukes lenger', 'Expired · can no longer be used'),
      };
  static String a4_hylla_saldo(int n) => _t('Saldo ${nf(n)}', 'Balance ${nf(n)}');
  static String a4_hylla_etter(int n) => _t('Etter: ${nf(n)} poeng', 'After: ${nf(n)} points');
  static String get a4_hylla_hold => _t('Hold for å hente', 'Hold to claim');
  static String get a4_hylla_holder => _t('Hold …', 'Hold …');
  static String get a4_hylla_hold_hint => _t('Hold inne til knappen er full', 'Hold until the button is full');
  static String get a4_hylla_fest_kicker => _t('PREMIE HENTET', 'PRIZE CLAIMED');
  static String get a4_hylla_fest_tittel => _t('Den er din!', "It's yours!");
  static String get a4_hylla_fest_lukk => _t('Se Mine premier', 'See My prizes');
  static String get a4_premie_vilkaar_utsolgt => _t('Utsolgt', 'Sold out');
  static String get a4_premie_vilkaar_utsolgt_sub => _t('Kommer tilbake neste måned', 'Back next month');
  static String get a4_hylla_detaljer => _t('Detaljer', 'Details');
  static String get a4_hylla_utsolgt => _t('UTSOLGT', 'SOLD OUT');
  static String get a4_hylla_maal_merke => _t('MÅL', 'GOAL');
  static String get a4_hylla_title => _t('Premiehylla', 'Prize shelf');
  static String get a4_hylla_sub => _t('Bytt poeng i noe godt fra Bergen', 'Trade points for something good from Bergen');
  static String get a4_hylla_maalet_ditt => _t('MÅLET DITT', 'YOUR GOAL');
  static String get a4_hylla_sett_maal => _t('Sett en premie som mål', 'Set a prize as your goal');
  static String a4_hylla_klar(String label) => _t('$label er klar å hente', '$label is ready to claim');
  static String a4_hylla_til(int n, String label) => _t('${_nf(n)} poeng til ${label.toLowerCase()}', '${_nf(n)} points to ${label.toLowerCase()}');
  static String get a4_hylla_mine => _t('Mine premier', 'My prizes');
  static String a4_hylla_aapent(String tier) => _t('Åpent på $tier', 'Open at ${nivaaVis(tier)}');
  static String a4_hylla_klare(int n) => _t('$n klare å hente', '$n ready to claim');
  static String get a4_hylla_intro => _t('Hylla denne måneden. Prisene står i poeng — aldri i kroner. Sett én premie som mål, så følger Ægil deg dit.', "This month's shelf. Prices are in points — never in kroner. Set one prize as your goal and Ægil follows you there.");
  static String get a4_hylla_hent => _t('Hent', 'Claim');
  static String get a4_hylla_sett_som_maal => _t('Sett som mål', 'Set as goal');
  static String get a4_hylla_er_maal_kn => _t('Dette er målet ditt', 'This is your goal');
  static String get a4_hylla_er_maal => _t('Er allerede målet ditt', 'Already your goal');
  static String a4_hylla_satt_maal(int igjen) => _t('Satt som mål · ${_nf(igjen < 0 ? 0 : igjen)} poeng igjen', 'Set as goal · ${_nf(igjen < 0 ? 0 : igjen)} points left');
  static String get a4_hylla_utsolgt_mnd => _t('Utsolgt denne måneden', 'Sold out this month');
  static String get a4_hylla_hentet_mnd => _t('Allerede hentet', 'Already claimed');
  static String get a4_hylla_hent_kupong => _t('Hent med kupong', 'Claim with coupon');
  static String a4_hylla_utsolgt_toast(String name) => _t('$name er utsolgt denne måneden', '$name is sold out this month');
  static String a4_hylla_igjen(int n) => _t('${_nf(n)} poeng igjen', '${_nf(n)} points left');
  static String get a4_hylla_velger => _t('Ægil velger', 'Ægil picks');
  static String get a4_hylla_velger_linje => _t('Verdi minst 300 kr · en premie som passer deg', 'Worth at least 300 kr · a prize that suits you');
  static String a4_hylla_fra(int n) => _t('Fra ${_nf(n)} poeng', 'From ${_nf(n)} points');
  static String get a4_hylla_velger_pris_tom => _t('Ægil ser på hylla', 'Ægil is looking at the shelf');
  static String get a4_hylla_la_aegil => _t('La Ægil velge', 'Let Ægil pick');
  static String a4_hylla_laast(String next) => _t('Låst til $next', 'Locked until ${nivaaVis(next)}');
  static String a4_hylla_laast_sub(String next) => _t('Disse legger seg på hylla di når du når $next. Poengene du bruker nå senker aldri metallet ditt.',
      'These land on your shelf when you reach ${nivaaVis(next)}. The points you spend now never lower your metal.');
  static String a4_hylla_krav(String tier, int til) => _t('Fra $tier · ${_nf(til)} poeng til', 'From ${nivaaVis(tier)} · ${_nf(til)} points to go');
  static String get a4_hylla_60 => _t('Premier gjelder i 60 dager fra du henter dem. Utsolgte kommer tilbake neste måned.', 'Prizes are valid for 60 days from when you claim them. Sold-out ones come back next month.');
  static String get a4_hylla_dette_skjer => _t('Dette skjer', 'What happens');
  static String get a4_hylla_gyldighet => _t('Gyldighet', 'Validity');
  static String get a4_hylla_60_dager => _t('Gjelder i 60 dager', 'Valid for 60 days');
  static String a4_hylla_gyldig_dager(int d) => _t('Gjelder i $d dager', d == 1 ? 'Valid for 1 day' : 'Valid for $d days');

  // Ark · Vilkår for premier (new Bergen `premieVilkaar`, L20250; Gap Step 3)
  static String get a4_premie_vilkaar_title => _t('Vilkår for premier', 'Prize terms');
  static String get a4_premie_vilkaar_linje => _t('Poeng er ikke penger og kan ikke veksles i kroner.', 'Points are not money and cannot be exchanged for kroner.');
  static String get a4_premie_vilkaar_gyldighet => _t('Gyldighet', 'Validity');
  static String a4_premie_vilkaar_gyldig(int d) => _t('En hentet premie gjelder i $d dager', d == 1 ? 'A claimed prize is valid for 1 day' : 'A claimed prize is valid for $d days');
  static String get a4_premie_vilkaar_partner => _t('Partnerpremier', 'Partner prizes');
  static String get a4_premie_vilkaar_partner_sub => _t('Butikken står for varen, Ærend for poengprisen', 'The shop provides the item, Ærend sets the points price');
  static String get a4_premie_vilkaar_poeng => _t('Poeng', 'Points');
  static String a4_premie_vilkaar_poeng_sub(int m) => _t('Utløper ikke så lenge du har fått levert en ordre de siste $m månedene', 'Never expire as long as you have had an order delivered in the last $m months');
  static String get a4_hylla_poeng_etter => _t('Poeng etter', 'Points after');
  static String a4_hylla_hent_for(int n) => _t('Hent for ${_nf(n)} poeng', 'Claim for ${_nf(n)} points');
  static String a4_hylla_hentet(String name) => _t('$name ligger under Mine premier', '$name is under My prizes');
  static String get a4_hylla_feil => _t('Kunne ikke hente premien akkurat nå.', "Couldn't claim the prize right now.");
  // V2-NET-01: the shelf could not be read (offline, 5xx).
  static String get v2_hylla_feil_title => _t('Fikk ikke hentet premiehylla', 'Could not load the prize shelf');
  static String get v2_hylla_feil_text => _t('Sjekk nettet og prøv igjen.', 'Check your connection and try again.');
  // V3-P9-10: lists that could not be read (no answer), not «none yet».
  static String get v3_kv_feil => _t('Fikk ikke hentet kvitteringene', 'Could not load your receipts');
  static String get v3_liga_feil => _t('Fikk ikke hentet ligaen', 'Could not load the league');
  static String get v3_fav_feil => _t('Fikk ikke hentet favorittene', 'Could not load your favourites');
  static String get v2_hylla_feil_cta => _t('Prøv igjen', 'Try again');
  static String get a4_hylla_baat_linje => _t('Båten din legges i Vågen på Hjem, med navnet på skroget. Navnet blir sett over av et menneske før båten legges ut.', 'Your boat is placed in Vågen on Home, with the name on the hull. A person checks the name before the boat goes out.');
  static String get a4_hylla_baat_hint => _t('Gi båten et navn', 'Name the boat');
  static String get a4_hylla_baat_skjer => _t('Båten din legges i Vågen', 'Your boat is placed in Vågen');
  static String get a4_hylla_baat_gyldig => _t('Ligger der så lenge du er på Platina', 'Stays there as long as you are Platinum');
  static String get a4_hylla_baat_cta => _t('Legg båten i Vågen', 'Put the boat in Vågen');
  // V2 English: the prize sheet's name counter and how a prize is delivered (PremieArk.hvordan).
  static String a4_hylla_baat_tegn(int n, int maks) => _t('$n av $maks tegn', '$n of $maks characters');
  static String a4_hylla_hvordan(String art) => switch (art) {
        'auto' => _t('Brukes automatisk på neste levering', 'Used automatically on your next delivery'),
        'send' => _t('Pakkes og sendes med Posten', 'Packed and sent by post'),
        'gave' => _t('Gis til klubben du velger', 'Given to the club you choose'),
        'baat' => _t('Båten din legges i Vågen', 'Your boat is placed in Vågen'),
        'velger' => _t('Ægil velger en premie til deg', 'Ægil picks a prize for you'),
        _ => _t('Kode vises her · vis den i butikken', 'The code shows here · show it in the shop'),
      };
  static String get a4_hylla_baat_navn_forst => _t('Gi båten et navn først', 'Name the boat first');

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
