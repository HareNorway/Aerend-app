import 'dart:async';

import 'services/ntf/ntf_live_card.dart';
import 'dart:io' show Platform;
import 'dart:ui' show PlatformDispatcher;

import 'package:app_links/app_links.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'services/customer/client_flags.dart';
import 'package:flutter/services.dart';
import 'l10n/app_localizations.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:google_maps_flutter_android/google_maps_flutter_android.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:aerend_customer/utils/route_names.dart';
import 'package:aerend_customer/theme/sc_saas_theme.dart';
import 'package:aerend_customer/blocs/bloc.dart';
import 'package:aerend_customer/screens/bergen/kit/bergen_videre.dart';
import 'package:redux/redux.dart';
import 'package:translator/translator.dart';
import 'package:flutter_stripe/flutter_stripe.dart';

import 'firebase_options.dart';
import 'redux/store.dart';
import 'screens/common/auth/launch/launch_onboarding.dart' show lfSetInviterName;
import 'screens/bergen/onboarding/onb_lag.dart';
import 'screens/bergen/onboarding/onb_tips_lag.dart';
import 'screens/common/login/login.dart';
import 'screens/common/splash/splash.dart';
import 'screens/common/vipps/vipps_login_link_handler.dart';
import 'screens/common/vipps/vipps_return_screens.dart';
import 'services/push_deep_link.dart';
import 'services/push_notification_service.dart';
import 'services/oppstart.dart';
import 'theme/bundled_fonts.dart';
import 'networking/feed/feed_api_constant.dart';
import 'utils/utils.dart';
import 'screens/bergen/kit/bergen_routes.dart';
import 'screens/bergen/meg/a3_services.dart';
import 'theme/lys/bergen_modus.dart';
import 'theme/lys/modus_scope.dart';
import 'theme/lys/modus_avduk.dart';
import 'screens/bergen/kit/bergen_toast.dart';
import 'screens/bergen/kit/bergen_perf.dart';
import 'services/customer/beacons.dart';
import 'services/insights/kunde_insights.dart';
import 'package:aerend_insights/aerend_insights.dart' show Insights;
import 'package:aerend_insights/crash.dart';

//Created at 20/05/2021 11:30 AM

PushNotificationService pushNotificationService = PushNotificationService();
GetLocationUtils getLocationUtils = GetLocationUtils();
final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();
final navigatorKey = GlobalKey<NavigatorState>();
Locale selectedLocale = const Locale(defaultLanguage, '');
late String localTimeZone;
final translator = GoogleTranslator();
late AppLocalizations languages;

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(
  RemoteMessage notification,
) async {
  await initSharedPreferences();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (_) {}
  Map<String, dynamic> notificationData = notification.data;
  debugPrint("handleBackNotification message==> $notificationData");
  // The order's lock-screen card keeps up while the app is closed: card updates, delivered, cancelled.
  try {
    NtfLiveCard.installAndroid();
    await NtfLiveCard.onPush(Map<String, dynamic>.from(notificationData));
  } catch (_) {}
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Perf plan Step 7 (C6): the text fonts are bundled; nothing is fetched at run time.
  BundledFonts.install();
  // Parity plan §3: the motion tier (device class, low power, heat).
  unawaited(BergenPerf.start());

  // Perf plan Step 7 (C8): only what the first frame needs is waited for here. Stripe's settings, the push
  // set-up, the time zone table and the Maps renderer run after the first frame or at their first use
  // (`services/oppstart.dart`); the small platform reads below run side by side instead of one after another.

  // Stripe: the keys are set in memory now; the settings go to the native SDK at the first payment.
  Stripe.publishableKey = stripePublishableKey;
  Stripe.merchantIdentifier = 'merchant.com.reen.customer';
  Stripe.urlScheme = 'flutterstripe';

  // Maps: a plain switch (no platform call); the renderer is asked for before the first map (`Oppstart.kart`).
  try {
    final GoogleMapsFlutterPlatform mapsImplementation =
        GoogleMapsFlutterPlatform.instance;
    if (mapsImplementation is GoogleMapsFlutterAndroid) {
      mapsImplementation.useAndroidViewSurface = false;
    }
  } catch (e) {
    debugPrint('Google Maps initialization error: $e');
  }

  // Side by side with the preferences: the device's time zone name, the network state, the app version and the
  // portrait lock.
  final Future<String> timeZone = _localTimeZone();
  final Future<List<ConnectivityResult>> connectivity = _connectivity();
  final Future<void> version = _readAppVersion();
  final Future<void> orientation = _lockPortrait();

  // Initialize shared preferences
  await initSharedPreferences();
  await BaseUrl.restoreOverride();
  await FeedBaseUrl.restoreOverride();
  print('Shared preferences initialized');

  localTimeZone = await timeZone;

  // Check connectivity and initialize Firebase
  final List<ConnectivityResult> connectivityResult = await connectivity;
  final bool online = !connectivityResult.contains(ConnectivityResult.none);
  // V1-NET-01: Firebase is set up offline too (it reads the bundled options,
  // no network). It used to be skipped when the phone started offline, and the
  // splash's first `FirebaseMessaging.instance` then threw: stuck on the splash.
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (_) {}
  if (online) {
    try {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      // Register once at startup (not from Widget.didChangeDependencies — that
      // would attach duplicate onMessage listeners every rebuild). Waits for the tap that launched the app, so a
      // cold start from a notification still routes as before; the rest of the push set-up follows the first frame.
      await pushNotificationService.handleNotification();
    } catch (e) {
      debugPrint('Push listeners: $e');
    }
  }

  // Initialize the Redux store
  await initStore();

  await orientation;
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarBrightness: Brightness.dark,
    ),
  );

  // Customer Step 11: the `cus.*` flags the app renders on (silent, the last answer stays offline).
  unawaited(ClientFlags.refresh());

  // Customer Step 16: the client beacons (technical events, no PII, signed
  // after login) and the per-version flags / banner / min_version.
  await version;
  _startBeacons();
  // Insights v1.0 Step 5: the tracking client (consent first; behaviour events only after a yes).
  unawaited(KundeInsights.start(appVersion: cusAppVersion));
  // Lys plan (L10): the saved light/dark mode before the first frame, so there is no flash.
  await BergenModus.i.last();

  // After the first frame: the push set-up (topic, channels, token, permission prompt) in its old order, and a
  // few seconds later Stripe and Maps are warmed. As before, push is only set up when the app started online.
  Oppstart.etterForsteBilde(push: () async {
    if (online) await pushNotificationService.klargjor();
  });

  // Insights v1.0 Step 7 (spec T16): crash reports through Sentry (EU) around the app; without a key it just runs.
  await AerendCrash.start(
      app: 'kunde', dsn: AerendCrash.dsn(kKundeSentryDsn), channel: KundeInsights.buildChannel, appRunner: () => runApp(MyApp(store)));
}

Future<String> _localTimeZone() async {
  try {
    return (await FlutterTimezone.getLocalTimezone()).toString();
  } catch (e) {
    return 'UTC'; // Fallback timezone
  }
}

Future<List<ConnectivityResult>> _connectivity() async {
  try {
    return await Connectivity().checkConnectivity();
  } catch (_) {
    // The check itself failed (it used to stop the start): go on as online, Firebase's own start is guarded.
    return const [];
  }
}

Future<void> _lockPortrait() async {
  try {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
  } catch (_) {}
}

/// The app version the beacons and `agents/flags` carry.
String cusAppVersion = '0.0.0';

Future<void> _readAppVersion() async {
  try {
    final info = await PackageInfo.fromPlatform();
    cusAppVersion = '${info.version}+${info.buildNumber}';
  } catch (_) {
    // The plugin is missing in a test host: the version stays 0.0.0.
  }
}

void _startBeacons() {
  final device = prefGetString(prefDeviceToken);
  final b = CusBeacons(
    transport: DioCusBeaconTransport(),
    version: cusAppVersion,
    platform: Platform.isAndroid ? 'android' : 'ios',
    locale: prefGetStringWithDefaultValue(prefSelectedLanguageCode, 'no'),
    device: device.isEmpty ? '' : CusBeacon.hash(device),
  );
  CusBeacons.current = b;
  b.start();
  unawaited(b.loadFlags());
  final prev = FlutterError.onError;
  FlutterError.onError = (details) {
    CusBeacons.uncaught(details.exception, details.stack);
    if (prev != null) {
      prev(details);
    } else {
      FlutterError.presentError(details);
    }
  };
  // Chains the handler set before, so nothing that installs a handler is lost.
  final prevP = PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError = (error, stack) {
    CusBeacons.uncaught(error, stack);
    return prevP?.call(error, stack) ?? false;
  };
}

class MyApp extends StatefulWidget {
  final Store<AppState> store;

  const MyApp(this.store, {super.key});

  static void setLocale(BuildContext context, Locale newLocale) {
    var state = context.findAncestorStateOfType<MyAppState>();
    state?.setLocale(newLocale);
  }

  static void setThemeMode(BuildContext context, ThemeMode themeMode) {
    MyAppState.setThemeMode(context, themeMode);
  }

  @override
  MyAppState createState() => MyAppState();
}

class MyAppState extends State<MyApp> with WidgetsBindingObserver {
  bool _resumedFromBackground = false;

  // Dark mode disabled until `ScSaasTheme.dark()` is finished — keep app light-only.
  // ThemeMode _themeMode = ThemeMode.system;

  //For Multi Language
  void setLocale(Locale locale) {
    setState(() {
      selectedLocale = locale;
    });
  }

  static void setThemeMode(BuildContext context, ThemeMode _) {
    // Dark/system appearance disabled for now.
    // var state = context.findAncestorStateOfType<MyAppState>();
    // state?._setThemeMode(themeMode);
  }

  // void _setThemeMode(ThemeMode themeMode) {
  //   setState(() {
  //     _themeMode = themeMode;
  //   });
  //   saveThemeMode(themeMode);
  // }

  @override
  void initState() {
    // Lys plan: the toast after a light/dark switch («Lys modus · Skydans» / «Mørk modus · Fjord»).
    BergenModus.i.visToast = (lys) {
      // From above the Navigator: hand the toast the navigator's overlay itself.
      final o = navigatorKey.currentState?.overlay;
      if (o != null && o.mounted) showBergenToast(o.context, lys ? 'Lys modus · Skydans' : 'Mørk modus · Fjord', overlay0: o);
    };
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      VippsLoginLinkHandler.bootstrap();
      unawaited(_BergenLenker.start());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(VippsLoginLinkHandler.dispose());
    super.dispose();
  }

  // Customer Step 16: the `min_version` prompt is the shell's (HomeMainV1State): shown from here, during the
  // splash, the splash's pushAndRemoveUntil took the sheet away and «once per run» kept it from coming back.

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _resumedFromBackground = true;
      // Customer Step 16: the beacons go out before the app sleeps.
      if (state == AppLifecycleState.paused) unawaited(CusBeacons.current?.flush() ?? Future.value());
      // Insights v1.0: the screen time pauses, the queue is sent once and kept on the phone; no timer in the background.
      if (state == AppLifecycleState.paused) unawaited(Insights.i.onBackground());
    }
    if (state == AppLifecycleState.resumed && _resumedFromBackground) {
      _resumedFromBackground = false;
      // Customer Step 16: the flags, banner and min_version again on resume.
      unawaited(ClientFlags.refresh());
      Insights.i.onForeground();
      unawaited(CusBeacons.current?.loadFlags() ?? Future.value());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        resumePendingVippsLoginIfNeeded();
      });
    }
  }

  @override
  void didChangeDependencies() async {
    selectedLocale = getLocale();

    // Initialize languages
    if (AppLocalizations.of(context) != null) {
      languages = AppLocalizations.of(context)!;
    }

    super.didChangeDependencies();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        FocusManager.instance.primaryFocus?.unfocus();
      },
      child: StoreProvider<AppState>(
        store: widget.store,
        child: MaterialApp(
          navigatorKey: navigatorKey,
          // 03 test pass (CUS-B15): the error beacons name the screen they came from; agil-1-perf: the route timer.
          navigatorObservers: [CusSkjermObserver(), BergenPerf.ruter],
          scaffoldMessengerKey: rootScaffoldMessengerKey,
          theme: ScSaasTheme.light(),
          // darkTheme: ScSaasTheme.dark(),
          themeMode: ThemeMode.light,
          builder: (context, child) {
            deviceWidth = MediaQuery.of(context).size.width;
            deviceHeight = MediaQuery.of(context).size.height;
            deviceAverageSize = (deviceWidth + deviceHeight) / 2;
            textScaleFactorOf = MediaQuery.textScaleFactorOf(context);
            if (AppLocalizations.of(context) != null) {
              languages = AppLocalizations.of(context)!;
            }

            // Pixel parity with the 375×812 design frame needs the OS text
            // setting bounded — but not disabled outright, which used to be
            // the case here (`TextScaler.linear(1.0)`). Clamping keeps
            // large-text users functional without letting the layout blow
            // apart; `context.dp()` handles the device-width scaling.
            final appChild = MediaQuery.withClampedTextScaling(
              minScaleFactor: 1.0,
              maxScaleFactor: 1.15,
              child: ScrollConfiguration(behavior: MyBehavior(), child: child!),
            );

            // agil-1 Phase 8 (an ask of agil-3): Konto's "Roligere bevegelse"
            // becomes MediaQuery.disableAnimations for the whole app, so the
            // Bergen kit's motion helpers honour it everywhere.
            final calmChild = ValueListenableBuilder<bool>(
              valueListenable: A3Services.reducedMotion,
              builder: (context, calm, child) => calm
                  ? MediaQuery(
                      data: MediaQuery.of(
                        context,
                      ).copyWith(disableAnimations: true),
                      child: child!,
                    )
                  : child!,
              // Onboarding Step 1: Ægil-runden's layer over the whole app
              // (tabs and pushed screens alike), the prototype's `data-rt-lag`.
              child: BergenPerfScope(
                // Scroll perf (owner 2026-12-22): decorative loops hold while any screen scrolls.
                child: BergenRullVakt(child: Directionality(
                  textDirection: TextDirection.ltr,
                  // Idle slow-down (approved 2026-11-10): any touch, also on
                  // Ægil's layers, ends it at once. Translucent: it only
                  // listens, hit testing is unchanged.
                  child: Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: (_) => BergenPerf.beroering(),
                    onPointerMove: (_) => BergenPerf.beroering(),
                    onPointerSignal: (_) => BergenPerf.beroering(),
                    onPointerPanZoomStart: (_) => BergenPerf.beroering(),
                    // Lys plan: the light/dark mode for every route, sheet and layer.
                    child: BergenModusRot(
                      // Lys plan Step 2: the circle reveal plays every switch away from Hjem.
                      child: ModusAvduk(child: Stack(children: [appChild, const BergenModusScope.fjord(child: OnbLag()), const BergenModusScope.fjord(child: OnbTipsLag())])),
                    ),
                  ),
                )),
              ),
            );

            return calmChild;
          },
          debugShowCheckedModeBanner: false,
          locale: selectedLocale,
          initialRoute: routeNameFor(const Splash()),
          routes: {
            routeNameFor(const Splash()): (_) => const Splash(),
            // Sync C (AGIL-CONTRACT §2.2): each branch owns one route map — read by BergenRoutes.generate
            // in onGenerateRoute below, not here. V2-MOD-01: listed here, a `pushNamed('/bergen/liga')`
            // (Meg) built the bare screen and skipped generate's wrappers: the fjord scope with its light
            // status icons (dark clock on the dark sky in Lys), the Menisk transition, the `aerend/` name.
          },
          onGenerateRoute: (settings) {
            final name = settings.name ?? '';
            final uri = Uri.tryParse(
              name.contains('://') ? name : 'aerend://local$name',
            );

            // `aerendapp://payment/vipps?orderId=N`: the full link on a cold
            // start, or `/vipps?orderId=N` when the running app receives it
            // (Flutter keeps only path + query of a pushed deep link).
            // Customer v2 Step 3 (D2-5, D2-6): back from Vipps for an assistant's request
            // (`…/payment/vipps?aiRequest=<id>`), or its https link (`/app/foresporsel/<id>`) —
            // both open the request, which asks for the payment's answer.
            final aiRequestId = uri?.queryParameters['aiRequest'] ??
                (uri != null && uri.path.startsWith('/app/foresporsel/')
                    ? uri.path.substring('/app/foresporsel/'.length)
                    : null);
            if (aiRequestId != null && aiRequestId.isNotEmpty) {
              final r = BergenRoutes.generate(
                RouteSettings(name: '/bergen/ai/foresporsel/$aiRequestId'),
              );
              if (r != null) return r;
            }

            final isVippsPayment =
                name.contains('payment/vipps') ||
                (uri?.host == 'payment' &&
                    (uri?.path.contains('vipps') ?? false)) ||
                (uri?.host == 'local' && uri?.path == '/vipps');
            if (isVippsPayment) {
              final orderId =
                  int.tryParse(uri?.queryParameters['orderId'] ?? '') ??
                  prefGetInt('vipps_pending_order_id');
              if (orderId > 0) {
                return MaterialPageRoute(
                  settings: const RouteSettings(
                    name: '${appRoutePrefix}vipps-retur',
                  ),
                  builder: (context) =>
                      VippsPaymentReturnScreen(orderId: orderId),
                );
              }
            }

            final isVippsLoginHttpsCallback =
                uri?.path.contains('/vipps/login/callback') == true;
            final isVippsLogin =
                isVippsLoginHttpsCallback ||
                name.contains('vipps-login') ||
                uri?.host == 'vipps-login' ||
                ((uri?.scheme == appUrlScheme || uri?.scheme == 'aerend') &&
                    (uri?.host == 'vipps-login' ||
                        uri?.path.contains('vipps-login') == true));
            if (isVippsLogin) {
              final code = uri?.queryParameters['code'] ?? '';
              final state = uri?.queryParameters['state'] ?? '';
              if (code.isNotEmpty && state.isNotEmpty) {
                return MaterialPageRoute(
                  builder: (context) =>
                      VippsLoginReturnScreen(code: code, state: state),
                );
              }
            }

            // Legacy: `/invite?code=…` arrives from old hare.io invite links. No screen creates
            // them any more; kept on purpose so an old link still lands somewhere sensible.
            if (settings.name?.startsWith('/invite') ?? false) {
              final uri = Uri.parse(settings.name!);
              final code = uri.queryParameters['code'];
              if (!isLoggedIn() && code != null && code.trim().isNotEmpty) {
                // Logged out: keep the code for `register` and show the
                // "Du er vervet" card on the onboarding landing.
                prefSetString(prefPendingReferCode, code.trim().toUpperCase());
                prefSetBool(prefPendingReferFromLink, true);
                lfSetInviterName(uri.queryParameters['from'] ?? '');
                return MaterialPageRoute(builder: (context) => const Login());
              }
              // V2-LEG-01: logged in, Meg (Gullbilletten) with a line — not the legacy RedeemCode.
              return MaterialPageRoute(builder: (context) => const BergenVidere(BergenVidere.innloggetVerv));
            }

            // Customer Step 14: `aerendapp://bergen/ai/foresporsel/<id>` (the
            // hand-off link) on a cold start — the host is the first segment.
            if ((uri?.scheme == appUrlScheme || uri?.scheme == 'aerend') && uri?.host == 'bergen') {
              // Customer Step 15: the query stays (`/hurtig?mod=forrige`, the shortcuts).
              // Insights v1.0 Step 7: `from: link` (store.opened / product.opened); the caller's arguments win.
              final r = BergenRoutes.generate(RouteSettings(name: '/bergen${uri!.path}${uri.hasQuery ? '?${uri.query}' : ''}', arguments: settings.arguments ?? const {'from': 'link'}));
              if (r != null) return r;
            }

            // agil-1 Phase 2 (AGIL-CONTRACT §3.4): `/bergen/...` names with a
            // query or a trailing id resolve to the branch route maps.
            final bergenRoute = BergenRoutes.generate(settings);
            if (bergenRoute != null) return bergenRoute;

            return null;
          },
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
        ),
      ),
    );
  }
}

class MyBehavior extends ScrollBehavior {
  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

/// 03 test pass (CUS-A38 a): `aerendapp://bergen/...` (the shortcuts, the assistant hand-off) while the app is already
/// running; a warm one used to be ignored, so a shortcut tapped with the app in the background did nothing.
/// V2-AI-04: the cold-start link too. It never reaches `onGenerateRoute` (app_links takes the URL; the stream only
/// repeats it, and that repeat is skipped), and Splash clears the stack when it leaves anyway, so it was lost:
/// an assistant's request opened from a closed app landed on Hjem. It is held for the shell, like a launching push.
abstract final class _BergenLenker {
  static StreamSubscription<Uri>? _sub;

  static Future<void> start() async {
    if (_sub != null) return;
    final links = AppLinks();
    Uri? forste;
    try {
      forste = await links.getInitialLink();
    } catch (_) {}
    if (forste != null) {
      if (PushDeepLink.fromAppLink(forste) case final r?) PushNotificationService.openPushRoute(r, isReplace: true);
    }
    final t0 = DateTime.now();
    _sub = links.uriLinkStream.listen((uri) {
      final rute = PushDeepLink.fromAppLink(uri);
      if (rute == null) return;
      if (forste != null && uri == forste && DateTime.now().difference(t0) < const Duration(seconds: 5)) return;
      final r = BergenRoutes.generate(RouteSettings(name: rute.name, arguments: const {'from': 'link'}));
      final nav = navigatorKey.currentState;
      if (r != null) {
        nav?.push(r);
      } else if (nav != null && nav.mounted) {
        // V2-DL-01: a link to a page this version does not know said nothing at all.
        showBergenToast(nav.context, BergenRoutes.lenkeUkjent, overlay0: nav.overlay);
      }
    }, onError: (_) {});
  }
}
