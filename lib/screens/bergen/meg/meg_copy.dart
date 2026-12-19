// ignore_for_file: constant_identifier_names, non_constant_identifier_names
/// Copy for the Meg screens (agil-3 Phase 7). Keys `a3_meg_*`; the design's
/// wording (`meg`, `favoritter`, `konto`, `varsler`, `borte`) verbatim.
// ignore: unused_import
import '../../../main.dart' show languages;
import '../../../utils/shared_pref_utill.dart' show resolveSelectedLanguage;

abstract final class A3MegCopy {
  // V2 English: Konto and Favoritter followed Norwegian only.
  static bool get _en {
    try {
      return resolveSelectedLanguage() == 'en';
    } catch (_) {
      return false;
    }
  }

  static String _t(String no, String en) => _en ? en : no;

  // Header (≈L5942)
  static String a3_meg_fra(String name, String bydel) => languages.meg_fra(name, bydel);
  static const String a3_meg_bydel_sub = 'Bergenhus';
  static const String a3_meg_premie_boble = 'Premie: gratis levering';
  static String get a3_meg_gullbillett => _t('Gullbilletten', 'Golden ticket');
  static String get a3_meg_gullbillett_sub => _t('Gi 200 · få 200 poeng', 'Give 200 · get 200 points');
  static String get a3_meg_del => _t('Del', 'Share');
  static String a3_meg_gullbillett_kode(int give, int get, String code) => languages.meg_gullbillett_kode(give, get, code);

  // Poeng card
  static const String a3_meg_ditt_nivaa = 'DITT NIVÅ';
  static const String a3_meg_poeng_bruke = 'POENG Å BRUKE';
  static const String a3_meg_hent_premien = 'Hent premien';
  static const String a3_meg_premiehylla = 'Premiehylla';
  static const String a3_meg_slik = 'Slik får du poeng';
  static const String a3_meg_nivaa_note = 'Nivået påvirkes aldri av at du bruker poeng';
  static String a3_meg_til_neste(int n, String next) => languages.meg_til_neste(n, next);
  static String a3_meg_venter(int n) => languages.meg_venter(n);
  static String a3_meg_opptjent(int n) => languages.meg_opptjent(n);

  // Meg-rader (≈L6031)
  static const String a3_meg_rad_nivaa = 'Nivå';
  static const String a3_meg_rad_liga = 'Bergen-ligaen';
  static const String a3_meg_rad_liga_bli = 'Bli med';
  static const String a3_meg_rad_oppdrag = 'UKENS OPPDRAG';
  static const String a3_meg_rad_godta = 'Godta';
  static const String a3_meg_rad_ikke = 'Ikke dette';
  static const String a3_meg_rad_favoritter = 'Favoritter';
  static const String a3_meg_rad_nytt = 'Nytt fra butikkene';
  static const String a3_meg_rad_hjelp = 'Hjelp og kontakt';
  static const String a3_meg_rad_konto = 'Konto';
  static const String a3_meg_rad_bestillinger = 'Bestillinger';
  static const String a3_meg_rad_varsler = 'Varsler';
  static String a3_meg_liga_plass(int rank) => languages.meg_liga_plass(rank);
  static String a3_meg_favoritter_antall(int n) => languages.meg_favoritter_antall(n);

  // Slik får du poeng (Ark)
  static const String a3_meg_slik_title = 'Slik får du poeng';
  static const List<String> a3_meg_slik_rader = [
    '1 poeng per 10 kr du handler',
    '+5 for dagens napp i Fjordfiske',
    '+200 når en venn bestiller første gang',
    'Ukens oppdrag gir bonus',
  ];

  // Favoritter (≈L6699)
  static String get a3_meg_fav_title => _t('Favoritter', 'Favourites');
  static String get a3_meg_fav_tom => _t('Ingen favoritter ennå', 'No favourites yet');
  static String get a3_meg_fav_tom_sub => _t('Trykk på hjertet der du liker deg — eller kast ut i Fjordfiske.', 'Tap the heart wherever you like it — or cast out in Fjordfiske.');
  static String get a3_meg_fav_kast => _t('Kast ut', 'Cast out');
  static String get a3_meg_fav_fot => _t('Favorittene dine dukker opp først i «Bestill igjen» — og gir poeng hver gang.', 'Your favourites show up first in «Order again» — and earn points every time.');

  // Konto (≈L6746)
  static String get a3_meg_konto_title => _t('Konto', 'Account');
  static String get a3_meg_konto_verifisert => _t('Vipps-verifisert', 'Vipps-verified');
  static String get a3_meg_konto_adresser => _t('Adresser', 'Addresses');
  static String get a3_meg_konto_legg_adresse => _t('Legg til adresse', 'Add address');
  static String get a3_meg_konto_betaling => _t('Betaling', 'Payment');
  static String get a3_meg_konto_vipps_std => _t('Standard — raskest i Norge', 'Default — fastest in Norway');
  static String get a3_meg_konto_innstillinger => _t('Innstillinger', 'Settings');
  static String get a3_meg_konto_varsler => _t('Varsler om krysningen', 'Notifications about the crossing');
  static String get a3_meg_konto_varsler_sub => _t('Live på låseskjermen', 'Live on the lock screen');
  static String get a3_meg_konto_rolig => _t('Roligere bevegelse', 'Calmer motion');
  static String get a3_meg_konto_rolig_sub => _t('Færre animasjoner i byen', 'Fewer animations in the city');
  // Kunde Glatt D5: the «Vibrasjon» switch.
  static String get a3_meg_konto_vibrasjon => languages.meg_konto_vibrasjon;
  static String get a3_meg_konto_vibrasjon_sub => languages.meg_konto_vibrasjon_sub;
  static String get a3_meg_konto_hjelp => _t('Hjelp og personvern', 'Help and privacy');
  static String get a3_meg_konto_data => _t('Dine data lagres i Norge', 'Your data is stored in Norway');
  static String get a3_meg_konto_logg_ut => _t('Logg ut', 'Log out');

  // Bestillinger
  static const String a3_meg_best_title = 'Bestillinger';
  static const String a3_meg_best_tom = 'Ingen bestillinger ennå';
  static const String a3_meg_best_tom_sub = 'Når du bestiller, finner du sporing og kvitteringer her.';
  static const String a3_meg_best_live = 'PÅ VEI NÅ';
  static const String a3_meg_best_igjen = 'Bestill igjen';
  static const String a3_meg_best_sporing = 'Vis sporing';

  // Varsler (≈L6809)
  static const String a3_meg_varsler_title = 'Varsler';
  static const String a3_meg_varsler_lukk = 'Lukk';
  static const String a3_meg_varsler_vis_sporing = 'Vis sporing';
  static const String a3_meg_varsler_ikke_slike = 'Ikke slike varsler';
  static const String a3_meg_varsler_fjern = 'Fjern';
  static const String a3_meg_varsler_tom = 'Ingenting nytt siden sist';
  static const String a3_meg_varsler_tom_sub = 'Fin utsikt.';
  static const String a3_meg_varsler_slaa_paa = 'Slå på varsler for tilbud';
  static const String a3_meg_varsler_angre = 'Angre';
  static const List<String> a3_meg_varsler_filtre = ['Alle', 'Ordre', 'Tilbud', 'Ægil'];
  static String a3_meg_varsler_fjernet(String t) => languages.meg_varsler_fjernet(t);

  // Mens du var borte (≈L7322)
  static const String a3_meg_borte_kicker = 'MENS DU VAR BORTE';
  static const String a3_meg_borte_title = 'Tre ting fra Ægil';
  static const String a3_meg_borte_se = 'Se de siste 30 dagene';
}
