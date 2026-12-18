import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:aerend_customer/screens/bergen/kit/bergen_ark.dart';
import 'package:aerend_customer/screens/common/login/login.dart';
import 'package:aerend_customer/screens/common/homeMainV1/home_main_v1.dart';
import 'package:aerend_customer/screens/common/signUp/sign_up.dart';
import 'package:aerend_customer/utils/route_names.dart';
import 'package:aerend_customer/utils/utils.dart';

enum GuestLoginPrompt {
  checkout,
  favorites,
  orders,
  address,
  promo,
  generic,
}

String _titleFor(GuestLoginPrompt prompt) {
  switch (prompt) {
    case GuestLoginPrompt.checkout:
      return languages.signInToCompleteOrder;
    case GuestLoginPrompt.favorites:
      return languages.signInToSaveFavorites;
    case GuestLoginPrompt.orders:
      return languages.signInToViewOrders;
    case GuestLoginPrompt.address:
      return languages.signInToSaveAddress;
    case GuestLoginPrompt.promo:
    case GuestLoginPrompt.generic:
      return languages.signIn;
  }
}

String _messageFor(GuestLoginPrompt prompt) {
  switch (prompt) {
    case GuestLoginPrompt.checkout:
      return languages.signInToCompleteOrderMessage;
    case GuestLoginPrompt.favorites:
      return languages.signInToSaveFavorites;
    case GuestLoginPrompt.orders:
      return languages.signInToViewOrders;
    case GuestLoginPrompt.address:
      return languages.signInToSaveAddress;
    case GuestLoginPrompt.promo:
    case GuestLoginPrompt.generic:
      return languages.guestAccountPromptMessage;
  }
}

bool isGuestUser() {
  return prefGetBool(prefIsGuestMode) && !isLoggedIn();
}

void enterGuestMode() {
  ensureLocalePrefsDefaults();
  prefSetBool(prefIsGuestMode, true);
}

void clearGuestMode() {
  prefSetBool(prefIsGuestMode, false);
}

void continueAsGuest(BuildContext context) {
  enterGuestMode();
  openScreenWithClearPrevious(context, const HomeMainV1(isShowDialog: false));
}

/// Returns `true` if the user signed in successfully.
///
/// V1-KAS-17: the Bergen Ark (`showBergenArk`, design `kArk`) — title and
/// line from [_titleFor] / [_messageFor], «Opprett konto» left of the orange
/// «Logg inn», and the Ark's own ✕. Both CTAs open the launch flow
/// ([Login] / [SignUp] forward to `LaunchOnboarding`) with
/// `returnOnSuccess`, which pops `true` back here after a login or a
/// confirmed sign-up; the sheet then closes with that result. ✕, the handle,
/// the scrim or backing out of the launch flow = `false`.
///
/// [force] (debug harness `gjestArk` only): show it for a signed-in user too.
Future<bool> showGuestLoginSheet(
  BuildContext context, {
  GuestLoginPrompt prompt = GuestLoginPrompt.generic,
  bool force = false,
}) async {
  if (!isGuestUser() && !(force && !kReleaseMode)) return true;

  final nav = Navigator.of(context);
  var open = true;
  var busy = false;
  Future<void> launch(Widget screen) async {
    if (busy) return;
    busy = true;
    final ok = await nav.push<bool>(
      MaterialPageRoute(
        settings: RouteSettings(name: routeNameFor(screen)),
        builder: (_) => screen,
      ),
    );
    busy = false;
    // The Ark is the top route again once the launch flow has popped.
    if (open && nav.mounted) nav.pop(ok == true);
  }

  final result = await showBergenArk<bool>(
    context,
    title: _titleFor(prompt),
    subtitle: _messageFor(prompt),
    primary: BergenArkAction(
      label: languages.signIn,
      onTap: () => launch(const Login(returnOnSuccess: true)),
    ),
    secondary: BergenArkAction(
      label: languages.createAccount,
      onTap: () => launch(const SignUp(returnOnSuccess: true)),
    ),
  );
  open = false;

  return result == true;
}

/// Persists store-checkout state so payment can resume after login.
void saveGuestStoreCheckoutResume({
  required int paymentType,
  required int takenType,
  required bool spendCredit,
}) {
  prefSetBool(prefGuestCheckoutResume, true);
  prefSetInt(prefGuestCheckoutPaymentType, paymentType);
  prefSetInt(prefGuestCheckoutTakenType, takenType);
  prefSetBool(prefGuestCheckoutSpendCredit, spendCredit);
}

void clearGuestStoreCheckoutResume() {
  prefSetBool(prefGuestCheckoutResume, false);
  prefSetInt(prefGuestCheckoutPaymentType, 0);
  prefSetInt(prefGuestCheckoutTakenType, 0);
  prefSetBool(prefGuestCheckoutSpendCredit, false);
}

bool consumeGuestStoreCheckoutResume() {
  final resume = prefGetBool(prefGuestCheckoutResume);
  if (!resume) return false;
  clearGuestStoreCheckoutResume();
  return true;
}

int guestCheckoutResumePaymentType() =>
    prefGetInt(prefGuestCheckoutPaymentType);

int guestCheckoutResumeTakenType() => prefGetInt(prefGuestCheckoutTakenType);

bool guestCheckoutResumeSpendCredit() =>
    prefGetBool(prefGuestCheckoutSpendCredit);


