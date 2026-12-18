import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aerend_customer/l10n/app_localizations.dart';
import 'package:aerend_customer/main.dart' as app;
import 'package:aerend_customer/screens/bergen/kit/bergen_kit.dart';
import 'package:aerend_customer/screens/common/auth/launch/launch_onboarding.dart';
import 'package:aerend_customer/utils/guest_auth_helper.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';

/// V1-KAS-17 (KA-32): a guest who slides to pay in Kassen gets the Bergen Ark
/// (design `kArk`), not the old Material sheet; the bool contract is kept.
Future<void> _boot({bool guest = true}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    prefIsGuestMode: guest,
    if (!guest) ...{prefUserId: 7, prefAccessToken: 'tok', prefUserVerified: 1},
  });
  await initSharedPreferences();
  app.languages = await AppLocalizations.delegate.load(const Locale('no'));
}

/// A button that opens the sheet and keeps what it returned.
Widget _app(void Function(bool) done, {List<NavigatorObserver> observers = const []}) => MaterialApp(
  navigatorObservers: observers,
  home: Scaffold(
    body: Builder(
      builder: (c) => Center(
        child: TextButton(
          onPressed: () async => done(await showGuestLoginSheet(c, prompt: GuestLoginPrompt.checkout)),
          child: const Text('Betal'),
        ),
      ),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('V1-KAS-17: a guest at checkout gets the Bergen Ark with the checkout texts', (tester) async {
    await _boot();
    await tester.pumpWidget(_app((_) {}));
    await tester.tap(find.text('Betal'));
    await tester.pumpAndSettle();

    expect(find.byType(BergenArk), findsOneWidget);
    expect(find.byType(BergenSheet), findsOneWidget);
    expect(find.text(app.languages.signInToCompleteOrder), findsOneWidget);
    expect(find.text(app.languages.signInToCompleteOrderMessage), findsOneWidget);
    // «Logg inn» is the orange 3D CTA, «Opprett konto» the white `kArkSek` pill beside it.
    expect(find.descendant(of: find.byType(BergenCta3d), matching: find.text(app.languages.signIn)), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('bergen_ark_sek')), matching: find.text(app.languages.createAccount)), findsOneWidget);
    // Nothing of the old Material sheet is left.
    expect(find.byType(ElevatedButton), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
    expect(find.text(app.languages.cancel), findsNothing);
  });

  testWidgets('V1-KAS-17: the Ark close (✕) returns false', (tester) async {
    await _boot();
    bool? result;
    await tester.pumpWidget(_app((r) => result = r));
    await tester.tap(find.text('Betal'));
    await tester.pumpAndSettle();

    await tester.tap(find.descendant(of: find.byType(BergenArk), matching: find.byTooltip('Lukk')));
    await tester.pumpAndSettle();
    expect(find.byType(BergenArk), findsNothing);
    expect(result, isFalse);
  });

  testWidgets('V1-KAS-17: «Logg inn» opens the launch flow; its pop(true) closes the Ark with true', (tester) async {
    await _boot();
    bool? result;
    final seen = _Seen();
    await tester.pumpWidget(_app((r) => result = r, observers: [seen]));
    await tester.tap(find.text('Betal'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(app.languages.signIn));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final login = seen.pushed.last;
    expect(login.settings.name, endsWith('login'));
    expect(find.byType(LaunchOnboarding), findsOneWidget);
    // The launch flow's `returnOnSuccess` success: it pops `true` to its caller.
    login.navigator!.pop(true);
    await tester.pumpAndSettle();
    expect(find.byType(BergenArk), findsNothing);
    expect(result, isTrue);
  });

  testWidgets('V1-KAS-17: a signed-in user gets true and no sheet', (tester) async {
    await _boot(guest: false);
    bool? result;
    await tester.pumpWidget(_app((r) => result = r));
    await tester.tap(find.text('Betal'));
    await tester.pumpAndSettle();
    expect(find.byType(BergenArk), findsNothing);
    expect(result, isTrue);
  });
}

class _Seen extends NavigatorObserver {
  final pushed = <Route<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => pushed.add(route);
}
