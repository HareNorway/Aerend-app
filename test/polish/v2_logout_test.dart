import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aerend_customer/data/ops/favourite_products.dart';
import 'package:aerend_customer/data/ops/favourite_stores.dart';
import 'package:aerend_customer/screens/bergen/hjelp/support.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';

/// V2-KON-03: a logout keeps the phone's own settings and drops what belonged to the user.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('logout prefs: English picked by the user, Lys, Vibrasjon, Roligere and krysning survive; the session does not', () async {
    SharedPreferences.setMockInitialValues({
      prefSelectedLanguageCode: 'en',
      prefLanguagePickedByUser: true,
      'aerend.modus.v1': 'lys',
      'ae_vibrasjon': false,
      'a3_konto_rolig': true,
      'a3_konto_krysning_varsler_av': true,
      prefUserId: 663,
      prefAccessToken: 'tok',
    });
    await initSharedPreferences();
    await prefClearWithRemainSomeData();
    expect(prefGetInt(prefUserId), 0);
    expect(prefGetString(prefAccessToken), '');
    expect(prefGetBool(prefLanguagePickedByUser), isTrue);
    expect(prefGetString('aerend.modus.v1'), 'lys');
    expect(prefGetBoolOr('ae_vibrasjon', true), isFalse);
    expect(prefGetBool('a3_konto_rolig'), isTrue);
    expect(prefGetBool('a3_konto_krysning_varsler_av'), isTrue);
    // The next start keeps English (it used to migrate an unflagged «en» to Norwegian).
    await ensureLocalePrefsDefaults();
    expect(resolveSelectedLanguage(), 'en');
  });

  test('logout stores: support chats and hearts are emptied for the next user', () {
    FavouriteProducts.instance.ids.value = {1, 2};
    FavouriteStores.instance.ids.value = {95};
    SupportStore.instance.gjestToken = 'g';
    FavouriteProducts.instance.tomForNyBruker();
    FavouriteStores.instance.tomForNyBruker();
    SupportStore.instance.tomForNyBruker();
    expect(FavouriteProducts.instance.ids.value, isEmpty);
    expect(FavouriteStores.instance.ids.value, isEmpty);
    expect(SupportStore.instance.gjestToken, isNull);
    expect(SupportStore.instance.samtaler, isEmpty);
  });
}
