import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/kit/butikk_bilder.dart';
import 'package:aerend_customer/screens/bergen/meg/a3_services.dart';
import 'package:aerend_customer/screens/bergen/meg/bestillinger_screen.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_copy.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';

import '../a3/a3_fakes.dart';

/// V1-HIS-02 (the month header keeps its name) and V1-HIS-03 («Del kvittering» on a delivered order's sheet).
class _Ordrer extends OpsCustomerApi {
  _Ordrer(this.rows);

  final List<Map<String, dynamic>> rows;
  int pdfKall = 0;

  @override
  Future<List<Map<String, dynamic>>> orders({int limit = 50}) async => rows;

  @override
  Future<List<Map<String, dynamic>>> pointsLedger() async => const [];

  @override
  Future<List<int>?> receiptPdf(int orderId) async {
    pdfKall++;
    return null;
  }
}

Map<String, dynamic> _ordre(int id, {String state = 'delivered', num sum = 5562.5}) => {
  'order_id': id,
  'code': 'Æ-$id',
  'store': {'id': 6, 'name': 'Holy Cow'},
  'ordered_at': DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
  'total_pay': sum,
  'delivery_cost': 39,
  'state': state,
  'paid': true,
  'items': [
    {'product_id': 1, 'name': 'Classic', 'quantity': 1, 'unit_price': 99},
  ],
};

void main() {
  setUpAll(() => a3Bootstrap(prefs: {prefUserId: 656, prefAccessToken: 'tok', prefContactNumber: '41234567'}));
  tearDown(A3Services.reset);

  Future<_Ordrer> open(WidgetTester t, List<Map<String, dynamic>> rows) async {
    t.view.physicalSize = const Size(390, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    ButikkBilder.hent = (id) async => null;
    addTearDown(ButikkBilder.reset);
    final api = _Ordrer(rows);
    await t.pumpWidget(a3App(BestillingerScreen(api: api)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    await t.pump(const Duration(milliseconds: 400));
    return api;
  }

  testWidgets('V1-HIS-02: the month header shows its whole name beside a long count · sum', (tester) async {
    await open(tester, [_ordre(41), _ordre(42), _ordre(43)]);
    final mnd = find.byWidgetPredicate((w) => w is Text && w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('oh-maaned-') && !(w.key! as ValueKey<String>).value.startsWith('oh-maaned-sum-'));
    expect(mnd, findsOneWidget);
    final tekst = tester.widget<Text>(mnd);
    final ro = tester.renderObject<RenderParagraph>(find.descendant(of: mnd, matching: find.byType(RichText)));
    expect(ro.didExceedMaxLines, isFalse, reason: '«${tekst.data}» is cut');
    final full = TextPainter(text: TextSpan(text: tekst.data, style: tekst.style), textDirection: TextDirection.ltr, maxLines: 1)..layout();
    expect(ro.size.width, greaterThanOrEqualTo(full.width - .5), reason: '«${tekst.data}» needs ${full.width}, got ${ro.size.width}');
    // The count · sum ends at the row's right edge (the design's flush right).
    final sum = find.byWidgetPredicate((w) => w is Text && w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('oh-maaned-sum-'));
    final rad = tester.getRect(find.ancestor(of: mnd, matching: find.byType(Row)).first);
    expect(tester.getRect(sum).right, closeTo(rad.right, 1));
  });

  testWidgets('V1-HIS-03: a delivered order\'s sheet has «Del kvittering»; a cancelled one has not', (tester) async {
    final api = await open(tester, [_ordre(41), _ordre(44, state: 'cancelled')]);
    await tester.tap(find.byKey(const Key('oh-ordre-41')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('oh-ordre-del')), findsOneWidget);
    expect(find.text('Del kvittering'), findsOneWidget);
    await tester.tap(find.byKey(const Key('oh-ordre-del')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.pdfKall, 1);
    expect(find.text(SporingCopy.a1_sporing_kvittering_feil), findsOneWidget, reason: 'no PDF → the toast, as on Sporing');
    await tester.pump(const Duration(seconds: 5));

    Navigator.of(tester.element(find.byKey(const Key('oh-ordre-sheet')))).pop();
    await tester.pump(const Duration(milliseconds: 800));
    await tester.tap(find.byKey(const Key('oh-ordre-44')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('oh-ordre-del')), findsNothing);
  });
}
