import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_panel.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';

/// Payments v2.1 §4 (customer guide p.5): the order's payment line follows the server's `payment_state` —
/// «Reservert med Vipps» while the payment is only authorised, «Betalt med Vipps» once captured, «Ikke belastet» when
/// the order was stopped before pickup; an older server (no `payment_state`) keeps «Betalt med …».
void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await initSharedPreferences();
  });

  Map<String, dynamic> json(String? state) => {
        'order_id': 0,
        'payment_method': 'vipps',
        'total_pay': 200,
        if (state != null) 'payment_state': state,
      };

  test('reserved, paid, not charged and an older server', () {
    expect(SpOrdre.fraJson(json('reserved')).betaltMed, 'Reservert med Vipps');
    expect(SpOrdre.fraJson(json('paid')).betaltMed, 'Betalt med Vipps');
    expect(SpOrdre.fraJson(json('not_charged')).betaltMed, 'Ikke belastet');
    expect(SpOrdre.fraJson(json(null)).betaltMed, 'Betalt med Vipps');
  });
}
