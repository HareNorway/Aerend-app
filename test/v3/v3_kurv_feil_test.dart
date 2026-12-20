import 'dart:convert';
import 'dart:typed_data';

import 'package:aerend_customer/networking/api_base_helper.dart';
import 'package:aerend_customer/screens/bergen/butikk/butikk_copy.dart';
import 'package:aerend_customer/screens/bergen/kit/bergen_cart.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../a3/a3_fakes.dart';

class _Feil500 implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (requestStream != null) await requestStream.drain<void>();
    return ResponseBody.fromString(jsonEncode(const {'message': 'Server Error'}), 500, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late HttpClientAdapter ekte;
  setUp(() async {
    await a3Bootstrap(prefs: const {'UserId': 815, 'AccessToken': 'tok', 'userVerified': 1});
    ekte = ApiHttp.api.httpClientAdapter;
    ApiHttp.api.httpClientAdapter = _Feil500();
  });
  tearDown(() => ApiHttp.api.httpClientAdapter = ekte);

  testWidgets('V3-P9-01: a failed add says so in words, not the API helper text', (t) async {
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    }))));
    late bool ok;
    await t.runAsync(() async => ok = await BergenCart.add(ctx, storeId: 7, productId: 70, haptic: false));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(ok, isFalse);
    expect(find.text(ButikkCopy.a1_butikk_kurv_feil), findsOneWidget);
    expect(find.textContaining('statuskode'), findsNothing);
    expect(find.textContaining('Exception'), findsNothing);
    await t.pump(const Duration(seconds: 5));
  });
}
