import 'package:aerend_customer/screens/bergen/hjem/hjem_varsler.dart';
import 'package:aerend_customer/screens/bergen/kit/bergen_fav_heart.dart' show FavCopy;
import 'package:aerend_customer/screens/bergen/meg/favoritter_screen.dart' show FavTekst;
import 'package:aerend_customer/screens/bergen/meg/konto_screen.dart' show KontoTekst;
import 'package:aerend_customer/screens/bergen/meg/konto_utseende.dart' show KontoUtseende;
import 'package:aerend_customer/screens/bergen/meg/meg_bergen.dart' show MegB8Copy;
import 'package:aerend_customer/screens/bergen/meg/meg_billett.dart' show GbCopy;
import 'package:aerend_customer/screens/bergen/meg/meg_copy.dart';
import 'package:aerend_customer/screens/bergen/meg/meg_copy_a4.dart';
import 'package:aerend_customer/screens/bergen/meg/min_bio.dart' show BioCopy, bioNivaaNavn;
import 'package:aerend_customer/utils/shared_pref_utill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// V2 English sweep: Meg, Konto, Varsler, Premiehylla, Favoritter, the Adresser and Gullbilletten sheets follow
/// the language; Norwegian stays as it was.
void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await initSharedPreferences();
  });

  Future<void> nb() => prefSetString(prefSelectedLanguageCode, 'nb');
  Future<void> en() => prefSetString(prefSelectedLanguageCode, 'en');

  test('Meg top and Min Bio card', () async {
    await nb();
    expect(MegB8Copy.gullbilletten, 'GULLBILLETTEN');
    expect(A4MegCopy.a4_meg_gi_faa(200, 200), 'Gi 200 · få 200 poeng');
    expect(A4MegCopy.a4_meg_del_uten_poeng, 'Del Ærend med en venn');
    expect(MegB8Copy.del, 'Del');
    expect(BioCopy.kortLinje, 'Mat, allergier og kosthold. Ægil leser og husker alt.');
    expect(bioNivaaNavn.first, 'Ny bekjent');
    expect(BioCopy.nivaa(0), 'Ny bekjent · 0/5');
    expect(A4MegCopy.nivaaVis('Sølv'), 'Sølv');

    await en();
    expect(MegB8Copy.gullbilletten, 'GOLDEN TICKET');
    expect(A4MegCopy.a4_meg_gi_faa(200, 200), 'Give 200 · get 200 points');
    expect(A4MegCopy.a4_meg_del_uten_poeng, 'Share Ærend with a friend');
    expect(MegB8Copy.del, 'Share');
    expect(MegB8Copy.poengKicker, 'POINTS, LEVEL AND COMPETITIONS');
    expect(BioCopy.kortLinje, 'Food, allergies and diet. Ægil reads and remembers it all.');
    expect(bioNivaaNavn.first, 'New acquaintance');
    expect(BioCopy.nivaa(0), 'New acquaintance · 0/5');
    expect(A4MegCopy.a4_meg_tips_bio, 'Tell me what you like and I will tailor the app to you.');
    expect(A4MegCopy.nivaaVis('Sølv'), 'Silver');
    expect(A4MegCopy.nivaaVis('Ulriken'), 'Ulriken');
    expect(A4MegCopy.a4_meg_til_neste(1425, 'Gull'), '1 425 points to Gold');
  });

  test('Konto', () async {
    await nb();
    expect(A3MegCopy.a3_meg_konto_title, 'Konto');
    expect(KontoTekst.utseende, 'Utseende');
    expect(KontoUtseende.fotnote, 'Hjem, sporing og Fjordfiske er fjordfarget i begge.');
    expect(A3MegCopy.a3_meg_konto_vipps_std, 'Standard — raskest i Norge');
    expect(KontoTekst.leggKort, 'Legg til kort');
    expect(KontoTekst.aerend, 'Nytt fra Ærend');

    await en();
    expect(A3MegCopy.a3_meg_konto_title, 'Account');
    expect(KontoTekst.utseende, 'Appearance');
    expect(KontoUtseende.fotnote, 'Home, tracking and Fjordfiske are fjord-coloured in both.');
    expect(A3MegCopy.a3_meg_konto_adresser, 'Addresses');
    expect(A3MegCopy.a3_meg_konto_vipps_std, 'Default — fastest in Norway');
    expect(KontoTekst.leggKort, 'Add card');
    expect(KontoTekst.applePaySub, 'Face ID when you pay');
    expect(A3MegCopy.a3_meg_konto_rolig, 'Calmer motion');
    expect(A3MegCopy.a3_meg_konto_logg_ut, 'Log out');
  });

  test('Varsler', () async {
    final naa = DateTime(2026, 10, 12, 22);
    await nb();
    expect(VarslerCopy.tittel, 'Varsler');
    expect(VarslerCopy.oppsummering(2), 'To ting siden sist.');
    expect(VarslerCopy.filterVis('Belønninger'), 'Belønninger');
    expect(VarslerCopy.handlingVis('Velg'), 'Velg');

    await en();
    expect(VarslerCopy.tittel, 'Notifications');
    expect(VarslerCopy.oppsummering(1), 'One thing since last time.');
    expect(VarslerCopy.oppsummering(3), 'Three things since last time.');
    expect(VarslerCopy.paaVei, 'ON ITS WAY');
    expect(VarslerCopy.iGaar, 'YESTERDAY');
    expect(VarslerCopy.kommer(DateTime(2026, 10, 13, 12, 31), DateTime(2026, 10, 13, 12, 47), henting: false), 'Arrives 12:31–12:47');
    expect(VarslerCopy.tid(DateTime(2026, 10, 3, 8, 10), naa), '3 Oct');
    expect(VarslerCopy.filterVis('Belønninger'), 'Rewards');
    // The filter keys stay Norwegian (stored and compared).
    expect(VarslerCopy.filtre.first, 'Alle');
    expect(VarslerCopy.handlingVis('Velg'), 'Choose');
    expect(VarslerCopy.innstillinger, 'Notification settings');
  });

  test('Premiehylla', () async {
    await nb();
    expect(A4MegCopy.a4_hylla_title, 'Premiehylla');
    expect(A4MegCopy.a4_hylla_sub, 'Bytt poeng i noe godt fra Bergen');
    expect(A4MegCopy.a4_hylla_aktive(3), '3 aktive');
    expect(A4MegCopy.a4_hylla_dager_igjen(34), '34 dager igjen');
    expect(A4MegCopy.a4_hylla_aapent('Sølv'), 'Åpent på Sølv');
    expect(A4MegCopy.a4_hylla_poeng_tx(1325), '1 325 poeng');

    await en();
    expect(A4MegCopy.a4_hylla_title, 'Prize shelf');
    expect(A4MegCopy.a4_hylla_sub, 'Trade points for something good from Bergen');
    expect(A4MegCopy.a4_hylla_nivaa_kicker, 'TIER');
    expect(A4MegCopy.a4_hylla_maalet_ditt, 'YOUR GOAL');
    expect(A4MegCopy.a4_hylla_mine, 'My prizes');
    expect(A4MegCopy.a4_hylla_aktive(3), '3 active');
    expect(A4MegCopy.a4_hylla_chip_klar, 'Ready');
    expect(A4MegCopy.a4_hylla_dager_igjen(34), '34 days left');
    expect(A4MegCopy.a4_hylla_dager_igjen(1), '1 day left');
    expect(A4MegCopy.a4_hylla_aapent('Sølv'), 'Open at Silver');
    expect(A4MegCopy.a4_hylla_klare(4), '4 ready to claim');
    expect(A4MegCopy.a4_hylla_hent, 'Claim');
    expect(A4MegCopy.a4_hylla_poeng_tx(1325), '1 325 points');
    expect(A4MegCopy.a4_hylla_hvordan('send'), 'Packed and sent by post');
  });

  test('Favoritter', () async {
    await nb();
    expect(A3MegCopy.a3_meg_fav_title, 'Favoritter');
    expect(FavTekst.butikker, 'Butikker');
    expect(FavTekst.ingenButikker, 'Ingen favorittbutikker ennå');
    expect(FavTekst.antallProdukter(1), '1 favorittprodukt');
    expect(FavCopy.feil, 'Fikk ikke lagret akkurat nå. Prøv igjen.');

    await en();
    expect(A3MegCopy.a3_meg_fav_title, 'Favourites');
    expect(FavTekst.butikker, 'Stores');
    expect(FavTekst.produkter, 'Products');
    expect(FavTekst.ingenButikker, 'No favourite stores yet');
    expect(FavTekst.ingenButikkerLinje, 'Tap the heart in a store and it lands here with «Order again».');
    expect(FavTekst.finnButikker, 'Find stores');
    expect(FavTekst.antallProdukter(1), '1 favourite product');
    expect(FavCopy.feil, "Couldn't save right now. Try again.");
  });

  test('Adresser and Gullbilletten sheets', () async {
    await nb();
    expect(A4MegCopy.a4_meg_adresser_linje, 'Dørteksten tolkes til chips. Samtykke styrer om budene ser den.');
    expect(A4MegCopy.a4_meg_adresser_bare, 'bare for deg');
    expect(A4MegCopy.a4_meg_billett_title, 'Gullbilletten din');
    expect(GbCopy.avCap(0, 5), '0 av 5 denne måneden');
    expect(GbCopy.pluss(200), '+200 poeng');
    expect(A4MegCopy.a4_meg_vilkaar_rader(null).first.first, 'Verving');

    await en();
    expect(A4MegCopy.a4_meg_adresser_linje, 'The door note is turned into chips. Consent decides whether couriers see it.');
    expect(A4MegCopy.a4_meg_adresser_bare, 'only for you');
    expect(A4MegCopy.a4_meg_billett_title, 'Your golden ticket');
    expect(
      A4MegCopy.a4_meg_billett_linje(200, 200),
      'Give 200 points, get 200 points when your friend gets their first order delivered. The points land on both of you at the same time.',
    );
    expect(MegB8Copy.delingskode, 'YOUR SHARE CODE');
    expect(MegB8Copy.duOgVennenN(200), 'You and your friend get 200 points each');
    expect(MegB8Copy.kopier, 'Copy');
    expect(GbCopy.billetteneDine, 'YOUR TICKETS');
    expect(GbCopy.avCap(0, 5), '0 of 5 this month');
    expect(GbCopy.vennerVervet, 'friends invited');
    expect(GbCopy.hentetInn(0, 200), '0 points earned · 200 for each new one');
    expect(GbCopy.nesteVenn, 'Next friend');
    expect(GbCopy.pluss(200), '+200 points');
    expect(A4MegCopy.a4_meg_vilkaar, 'Terms');
    expect(A4MegCopy.a4_meg_del_billetten, 'Share the golden ticket');
    expect(A4MegCopy.a4_meg_kopiert('AE-1234'), 'Golden ticket AE-1234 is copied');
    expect(A4MegCopy.a4_meg_vilkaar_rader(null).first.first, 'Referrals');
  });
}
