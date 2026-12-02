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

  // The customer guide p.5 (§6) table, row by row: badge · summary heading · summary badge.
  test('reserved, paid, not charged and an older server', () {
    final reserved = SpOrdre.fraJson(json('reserved'));
    expect([reserved.betalingPille, reserved.betaltMed, reserved.betalingPilleKl('18:04')], ['Reservert', 'Reservert med Vipps', 'Reservert 18:04']);
    final paid = SpOrdre.fraJson(json('paid'));
    expect([paid.betalingPille, paid.betaltMed, paid.betalingPilleKl('18:04')], ['Betalt', 'Betalt med Vipps', 'Betalt 18:04']);
    final none = SpOrdre.fraJson(json('not_charged'));
    expect([none.betalingPille, none.betaltMed, none.betalingPilleKl('18:04')], ['Ikke belastet', 'Vipps', 'Ikke belastet']);
    final older = SpOrdre.fraJson(json(null));
    expect([older.betalingPille, older.betaltMed, older.betalingPilleKl('18:04')], ['Betalt', 'Betalt med Vipps', 'Betalt 18:04']);
  });
}
