import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/networking/ops/cus_api.dart';
import 'package:aerend_customer/screens/bergen/hjelp/noe_galt_sheet.dart' show visNoeGaltC2;
import 'package:aerend_customer/screens/bergen/hjelp/support.dart';
import 'package:aerend_customer/screens/bergen/meg/meg_ark.dart';
import 'package:aerend_customer/ui/kit/kfolelse.dart';

import '../layout/reduced_motion_harness.dart';

/// Holds «Send» in «Tenker» until [svar] completes (then: not sent, back to «Hva skjedde?»).
class _Holder extends CusApi {
  final svar = Completer<void>();

  @override
  Future<({CusIssue? issue, String? feil})> issueOpen(int orderId, {String? type, String text = '', String? photoPath, bool append = false}) async {
    await svar.future;
    return (issue: null, feil: 'INVALID');
  }
}

final _status = CusIssueStatus.fromJson(const {
  'delivered': true, 'can_report': true, 'sla_minutes': 15,
  'types': [{'key': 'missing_item', 'label': 'Manglet noe'}, {'key': 'other', 'label': 'Annet'}],
});

/// V3-P5-R1: inside one Ark (the C2 «sak» sheet), «Send» → «Tenker» shrinks the body over 360 ms (it jumped); P5 off: it jumps.
void main() {
  setUpAll(() => bootstrapGlobals(locale: 'no'));

  Future<List<double>> sakTopp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1320, 2868);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final api = _Holder();
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => visNoeGaltC2(
                c,
                ordre: const SupportOrdre(id: 404, kode: 'Æ-2E6', butikk: 'Torgboden', total: 285, status: 'Levert', levert: true),
                status: _status,
                api: api,
                velgBilde: () async => null,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cus-sak-type-missing_item')));
    await tester.pumpAndSettle();
    double topp() => tester.getTopLeft(find.byType(MegArk)).dy;
    final t0 = topp();
    await tester.tap(find.byKey(const Key('cus-sak-send')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final tMid = topp();
    await tester.pump(const Duration(milliseconds: 600));
    final tEnd = topp();
    api.svar.complete();
    await tester.pumpAndSettle();
    return [t0, tMid, tEnd];
  }

  testWidgets('R1 P5 on: «Send» → «Tenker» shrinks the sak sheet over time', (tester) async {
    final r = await sakTopp(tester);
    expect(r[2], greaterThan(r[0] + 50));
    expect(r[1], greaterThan(r[0] + 5));
    expect(r[1], lessThan(r[2] - 5));
  });

  testWidgets('R1 P5 off: it jumps', (tester) async {
    KFolelse.sett(const {'folP5': false}, ombygg: false);
    final r = await sakTopp(tester);
    KFolelse.sett(const {}, ombygg: false);
    expect(r[2], greaterThan(r[0] + 50));
    expect(r[1], r[2]);
  });
}
