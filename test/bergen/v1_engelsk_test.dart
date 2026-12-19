import 'package:aerend_customer/screens/bergen/adresse/adr_ark.dart' show adrMerkeVis;
import 'package:aerend_customer/screens/bergen/meg/bestillinger_screen.dart' show OhCopy;
import 'package:aerend_customer/screens/bergen/sporing/sporing_copy.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// V1 Step 9 (English sweep): the server's Norwegian `stage_label`, Ordrehistorikk and Kassen's address type follow
/// the language; Norwegian stays as it was.
void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await initSharedPreferences();
  });

  test('stage label: Norwegian as sent, English by the app', () async {
    await prefSetString(prefSelectedLanguageCode, 'nb');
    expect(SporingCopy.stadieEtikett('Tilberedes', stage: 1, pickup: false), 'Tilberedes');
    expect(SporingCopy.stadieEtikett('Klar · finner bud', stage: 1, pickup: false), 'Klar · finner bud');
    expect(SporingCopy.stadieEtikett('', stage: 2, pickup: false), '');

    await prefSetString(prefSelectedLanguageCode, 'en');
    expect(SporingCopy.stadieEtikett('Tilberedes', stage: 1, pickup: false), 'Preparing');
    expect(SporingCopy.stadieEtikett('På vei', stage: 2, pickup: false), 'On its way');
    expect(SporingCopy.stadieEtikett('Klar for henting', stage: 2, pickup: true), 'Ready for pickup');
    expect(SporingCopy.stadieEtikett('Klar · budet henter', stage: 1, pickup: false), 'Ready · courier collecting');
    expect(SporingCopy.stadieEtikett('Avbestilt', stage: 0, pickup: false), 'Cancelled');
    // An unknown label: the step's own name.
    expect(SporingCopy.stadieEtikett('Noe nytt', stage: 3, pickup: false), 'Delivered');
    expect(SporingCopy.stadieEtikett('', stage: 2, pickup: false), '');
  });

  test('Ordrehistorikk copy follows the language', () async {
    final d = DateTime(DateTime.now().year, 12, 1);
    await prefSetString(prefSelectedLanguageCode, 'nb');
    expect(OhCopy.tittel, 'Ordrehistorikk');
    expect(OhCopy.under(28, 1132), '28 bestillinger · 1 132 Ærend Poeng opptjent');
    expect(OhCopy.antVarer(2), '2 varer');
    expect(OhCopy.maaned(d), 'Desember');

    await prefSetString(prefSelectedLanguageCode, 'en');
    expect(OhCopy.tittel, 'Order history');
    expect(OhCopy.under(28, 1132), '28 orders · 1 132 Ærend Points earned');
    expect(OhCopy.antVarer(1), '1 item');
    expect(OhCopy.bestillIgjen, 'Order again');
    expect(OhCopy.maaned(d), 'December');
    expect(OhCopy.dag(DateTime.now().subtract(const Duration(days: 1))), 'yesterday');
  });

  test('Kassen address type follows the language', () async {
    await prefSetString(prefSelectedLanguageCode, 'nb');
    expect(adrMerkeVis('home'), 'Hjem');
    await prefSetString(prefSelectedLanguageCode, 'en');
    expect(adrMerkeVis('home'), 'Home');
    expect(adrMerkeVis('work'), 'Work');
  });
}
