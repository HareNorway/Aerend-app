import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aerend_customer/screens/bergen/meg/favoritter_screen.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';

/// V2-ORE-01: money outside the order journey keeps its øre, as Kassen does.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({prefSelectedLanguageCode: 'no'});
    await initSharedPreferences();
  });

  test('Favoritter: 699,95 stays 699,95 (it read «700 kr»); thousands get a space', () {
    expect(FavTekst.kr(699.95), '699,95 kr');
    expect(FavTekst.kr(1299), '1 299 kr');
    expect(FavTekst.levering(39.5), 'Levering 39,50 kr');
    expect(FavTekst.bestillIgjen(249.95), 'Bestill igjen · 249,95 kr');
  });
}
