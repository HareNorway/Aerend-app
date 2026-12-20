import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/kasse/kasse_copy.dart';
import 'package:aerend_customer/screens/bergen/meg/kvitteringer_screen.dart';

import '../a3/a3_fakes.dart';

/// Payments plan Step 5: Meg → «Kvitteringer» lists the numbered kvitteringer
/// and kreditnotaer and opens the stored PDF; an empty list says so.
class _Kunde extends OpsCustomerApi {
  _Kunde(this.docs, {this.pdf});

  final List<Map<String, dynamic>> docs;
  final List<int>? pdf;
  final hentet = <int>[];

  @override
  Future<List<Map<String, dynamic>>?> documentsSvar() async => docs;

  @override
  Future<List<int>?> documentPdf(int documentId) async {
    hentet.add(documentId);
    return pdf;
  }
}

Widget _app(_Kunde api, {Future<void> Function(List<int>, String)? share}) => MaterialApp(home: KvitteringerScreen(api: api, share: share));

void main() {
  setUpAll(() async {
    await a3Bootstrap();
    OpsCustomerApi.networkEnabled = false;
  });

  testWidgets('lists both kinds newest first and opens the stored PDF', (tester) async {
    final api = _Kunde([
      {'id': 9, 'type': 'kreditnota', 'number': 'KN-2026-000001', 'issued_at': '2026-11-13T10:00:00+01:00', 'store_name': 'Torgboden AS', 'total_ore': -3800, 'refers_to': 'KV-2026-000004'},
      {'id': 4, 'type': 'kvittering', 'number': 'KV-2026-000004', 'issued_at': '2026-11-12T18:30:00+01:00', 'store_name': 'Torgboden AS', 'total_ore': 30800},
      {'id': 3, 'type': 'ordrebekreftelse', 'number': 'OB-77', 'issued_at': '2026-11-12T17:00:00+01:00', 'store_name': 'Torgboden AS', 'total_ore': 30800},
      {'type': 'kvittering'},
    ], pdf: const [37, 80, 68, 70]);
    final delt = <String>[];
    await tester.pumpWidget(_app(api, share: (pdf, nr) async => delt.add('$nr:${pdf.length}')));
    await tester.pump();

    expect(find.byKey(const Key('ops-kv-9')), findsOneWidget);
    expect(find.byKey(const Key('ops-kv-4')), findsOneWidget);
    expect(find.textContaining('KN-2026-000001'), findsOneWidget);
    expect(find.textContaining('KV-2026-000004'), findsNWidgets(2), reason: 'its own row and the credit note that refers to it');
    expect(find.textContaining('308'), findsNWidgets(2));
    expect(find.textContaining('OB-77'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget);

    await tester.tap(find.byKey(const Key('ops-kv-4')));
    await tester.pump();
    expect(api.hentet, [4]);
    expect(delt, ['KV-2026-000004:4']);
  });

  testWidgets('no documents yet says so', (tester) async {
    await tester.pumpWidget(_app(_Kunde(const [])));
    await tester.pump();
    expect(find.byKey(const Key('ops-kv-ingen')), findsOneWidget);
  });

  // V2-KON-04: the page was the old cream screen in the fjord-dark app, and a
  // credit note read «- 120 kr» (the sign counted as a digit in KasseCopy.tall).
  testWidgets('dark: fjord page, white heading; credit note reads -120 kr', (tester) async {
    await tester.pumpWidget(_app(_Kunde([
      {'id': 9, 'type': 'kreditnota', 'number': 'KN-1', 'issued_at': '2026-11-13T10:00:00+01:00', 'total_ore': -12000},
    ])));
    await tester.pump();
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, const Color(0xFF173E48));
    expect(tester.widget<AppBar>(find.byType(AppBar)).iconTheme?.color, Colors.white);
    expect(find.text('-120 kr'), findsOneWidget);
  });

  test('KasseCopy.kr: the minus sign is not a digit', () {
    expect(KasseCopy.kr(-120), '-120 kr');
    expect(KasseCopy.kr(-120000), '-120 000 kr');
    expect(KasseCopy.kr(-1299.5), '-1 299,50 kr');
    expect(KasseCopy.kr(-0.5), '-0,50 kr');
    expect(KasseCopy.kr(1299), '1 299 kr');
  });
}
