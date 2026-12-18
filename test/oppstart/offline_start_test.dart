import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// V1-NET-01: a phone that starts offline still gets past the splash.
/// (Firebase cannot run in a widget test, so this reads the start-up order.)
void main() {
  test('V1-NET-01 Firebase is set up before, not inside, the «online» branch', () {
    final src = File('lib/main.dart').readAsStringSync();
    final init = src.indexOf('await Firebase.initializeApp(', src.indexOf('Future<void> main()'));
    final online = src.indexOf('if (online) {', src.indexOf('Future<void> main()'));

    expect(init, greaterThan(0));
    expect(online, greaterThan(0));
    expect(init, lessThan(online));
  });

  test('V1-NET-01 the splash push token cannot stop the first screen', () {
    final src = File('lib/screens/common/splash/splash_bloc.dart').readAsStringSync();
    final start = src.indexOf('Future<void> splashAction() async {');
    final kropp = src.substring(start, src.indexOf('if (isLoggedIn())', start));

    expect(kropp.indexOf('try {'), lessThan(kropp.indexOf('FirebaseMessaging.instance')));
    expect(kropp.contains('onError:'), isTrue);
  });
}
