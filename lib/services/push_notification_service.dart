import '../screens/bergen/lopet/lopet_data.dart';
import 'dart:async';
import '../screens/bergen/ai/ai_push_hook.dart';
import 'dart:convert';
import 'dart:io';

import 'package:app_badge_plus/app_badge_plus.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:googleapis_auth/auth_io.dart';
import 'package:showcaseview/showcaseview.dart';

import '../networking/ops/ops_customer_api.dart';
import '../screens/bergen/hjem/hjem_varsler.dart' show VarslerCopy;
import 'ntf/ntf_hooks.dart';
import 'ntf/ntf_live_card.dart';
import 'ntf/ntf_push.dart';
import '../screens/common/chatting/chatting.dart';
import '../screens/common/homeMainV1/home_main_v1.dart';
import '../screens/common/splash/splash.dart';
import '../screens/common/swipeAerend/swipe_aerend.dart';
import '../screens/feed/postDetail/post_detail.dart';
import '../screens/feed/storeProfile/store_profile.dart';
import '../screens/common/wallet/walletTransaction/wallet_transaction.dart';
import '../screens/bergen/kit/bergen_routes.dart';
import '../screens/bergen/kit/bergen_toast.dart';
import '../screens/deliveryService/trackOrder/track_order.dart';
import '../screens/rideService/rideDetail/ride_detail.dart';
import '../utils/utils.dart';
import 'push_deep_link.dart';
import 'insights/kunde_insights.dart';

class PushNotificationService {
  String tag = "Notification>>>";
  bool _fcmForegroundListenersAttached = false;

  /// Create a [AndroidNotificationChannel] for heads up notifications
  AndroidNotificationChannel channel = const AndroidNotificationChannel(
    'high_importance_channel', // id
    'High Importance Notifications', // title
    description:
        'This channel is used for important notifications.', // description
    importance: Importance.max,
  );

  /// Initialize the [FlutterLocalNotificationsPlugin] package.
  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  Future<void>? _klar;

  /// Perf plan Step 7 (C8): the push set-up — the topic, the channels, the local-notification plugin, the token and
  /// the permission prompt — no longer holds the first frame back. It runs once, right after the first frame, in
  /// its old order ([initialise], then the foreground presentation options); a second call awaits the same run,
  /// and an error is caught. A push that arrives while it is still running waits for it ([handleNotification]).
  Future<void> klargjor() => _klar ??= () async {
    try {
      await initialise();
    } catch (e) {
      debugPrint("$tag initialise failed: $e");
    }
    try {
      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(alert: true, badge: true, sound: true);
    } catch (e) {
      debugPrint("$tag presentation options failed: $e");
    }
  }();

  @pragma('vm:entry-point')
  Future initialise() async {
    try {
      await FirebaseMessaging.instance.subscribeToTopic(firebaseTopicName);
      // A test install from before Ærend had its own app id may still hold Reen Dugnad's topic.
      await FirebaseMessaging.instance.unsubscribeFromTopic(legacyFirebaseTopicName);
    } catch (e) {
      debugPrint("FCM subscribeToTopic failed (likely iOS Simulator): $e");
    }

    /// Create an Android Notification Channel.
    ///
    /// We use this channel in the `AndroidManifest.xml` file to override the
    /// default FCM channel to enable heads up notifications.
    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(channel);
    // Notifications plan Step 7: one channel per class (the manifest default is `ntf_operational`).
    for (final c in NtfChannels.all) {
      await flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(c);
    }
    // Notifications plan Step 10: the order's live card — on Android the «Ærend Kunde Bergen» lock-screen card
    // (aerend_live_card), updated by silent pushes (the iOS Live Activity is the Mac step; nothing is shown for it here).
    if (Platform.isAndroid) {
      final android = flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(NtfLiveCard.channel);
      // The first card's channel was low importance, which Android hides on the lock screen.
      await android?.deleteNotificationChannel(NtfLiveCard.oldChannelId);
      NtfLiveCard.installAndroid();
    }
    NtfHooks.onLiveCard = NtfLiveCard.fromPush;

    /// Update the iOS foreground notification presentation options to allow
    /// heads up notifications.
    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );
    await initLocalNotification();
    autoRefreshCredentialsInitialize();
  }

  Future<void> bumpChatAppBadge() async {
    try {
      final int n = prefGetInt(prefChatAppBadgeCount) + 1;
      await prefSetInt(prefChatAppBadgeCount, n);
      if (await AppBadgePlus.isSupported()) {
        await AppBadgePlus.updateBadge(n);
      }
    } catch (e) {
      logd(tag, "bumpChatAppBadge: $e");
    }
  }

  Future<void> clearChatAppBadge() async {
    try {
      await prefSetInt(prefChatAppBadgeCount, 0);
      if (await AppBadgePlus.isSupported()) {
        await AppBadgePlus.updateBadge(0);
      }
    } catch (e) {
      logd(tag, "clearChatAppBadge: $e");
    }
  }

  showNotification(RemoteMessage remote) async {
    final Map<String, dynamic> notificationData = Map<String, dynamic>.from(
      remote.data,
    );
    logd(tag, notificationData.toString());

    // The lock-screen card: delivered / cancelled end it, another stage push refreshes it.
    unawaited(NtfLiveCard.fromOrderPush(notificationData));
    // Notifications plan Step 7: the Varselsentral's data pushes — the bell, a live card, an in-app toast.
    if (await NtfHooks.handleData(notificationData)) return;

    // Customer Step 14: «{AI} vil bestille» while the app is open → the in-app banner, not a system notification.
    if ('${notificationData['kind'] ?? ''}' == 'ai_request') {
      if (await AiPushHook.vis(notificationData)) return;
    }

    // v3 T1 IOS-07: on iOS a push with an alert is already shown by the system (foreground presentation alert: true,
    // main.dart) — the local copy below was a second banner for the same push.
    final bool systemShows = Platform.isIOS && remote.notification != null;

    final String? feedPayloadType =
        notificationData[NotificationConstant.feedType]?.toString();
    if (feedPayloadType == NotificationConstant.feedNewPost ||
        feedPayloadType == NotificationConstant.feedNewStory) {
      if (systemShows) return;
      final String title =
          notificationData[NotificationConstant.title]?.toString() ?? "";
      final String message =
          notificationData[NotificationConstant.message]?.toString() ?? "";
      await flutterLocalNotificationsPlugin.show(
        notificationData.hashCode,
        title.isNotEmpty ? title : "Feed",
        message.isNotEmpty
            ? message
            : feedPayloadType == NotificationConstant.feedNewStory
            ? "New story"
            : "New post",
        NotificationDetails(
          android: AndroidNotificationDetails(
            channel.id,
            channel.name,
            channelDescription: channel.description,
            icon: 'ic_notification',
            color: colorPrimary,
            importance: Importance.max,
            priority: Priority.max,
            playSound: true,
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
        payload: jsonEncode(notificationData),
      );
      return;
    }

    final dynamic rawType =
        notificationData[NotificationConstant.notificationType];
    final int notificationType = rawType == null
        ? 0
        : int.tryParse(rawType.toString()) ?? 0;

    // A campaign or an ops push (`aerend://` link) is never a chat message,
    // even when it carries a `user_id` (Step 13).
    final bool isChatPayload =
        notificationType == 0 &&
        notificationData[NotificationConstant.userId] != null &&
        !PushDeepLink.handles(notificationData);

    String title =
        notificationData[NotificationConstant.title]?.toString() ?? "";
    String message =
        notificationData[NotificationConstant.message]?.toString() ?? "";

    if (isChatPayload) {
      message =
          notificationData[NotificationConstant.desc]?.toString() ?? message;
    }

    if (isChatPayload && !isChatOpen) {
      await bumpChatAppBadge();
    }
    final int badgeForTray = prefGetInt(prefChatAppBadgeCount);

    // Notifications plan Step 7: a Varselsentral push lands on its class's channel and only a CRITICAL push may
    // take the screen; an older push without a class keeps today's heads-up channel.
    final String? cls = NtfPayload.cls(notificationData);
    final AndroidNotificationChannel ch = cls == null ? channel : NtfChannels.forClass(cls);
    final NotificationDetails details = NotificationDetails(
      android: AndroidNotificationDetails(
        ch.id,
        ch.name,
        channelDescription: ch.description,
        icon: 'ic_notification',
        color: colorPrimary,
        importance: cls == null ? Importance.max : NtfChannels.importance(cls),
        priority: cls == null ? Priority.max : NtfChannels.priority(cls),
        playSound: cls != 'insight',
        fullScreenIntent: NtfChannels.fullScreen(cls),
        number: badgeForTray > 0 ? badgeForTray : null,
        // Step 13: «Færre slike» on an INSIGHT push (Android; iOS needs a registered category — Mac work).
        actions: NtfPayload.offersLess(notificationData)
            ? const [AndroidNotificationAction(NtfPayload.lessAction, VarslerCopy.faerreSlike, showsUserInterface: true, cancelNotification: true)]
            : null,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        badgeNumber: badgeForTray > 0 ? badgeForTray : null,
      ),
    );

    final bool showTray = !systemShows && (notificationType != 0 || !isChatOpen || isChatPayload);

    if (showTray) {
      await flutterLocalNotificationsPlugin.show(
        notificationData.hashCode,
        title,
        message,
        details,
        payload: jsonEncode(notificationData),
      );
    }
  }

  handleNotification() async {
    if (_fcmForegroundListenersAttached) {
      debugPrint("$tag handleNotification: listeners already attached, skip");
      return;
    }
    _fcmForegroundListenersAttached = true;

    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      logd(tag, "onMessage foreground: $message");
      // Points plan Step 7 (game spec §7): the courier at the door ends a Fjordløpet run; a call, a message or a
      // CRITICAL notification pauses it. The notification itself is shown as always — the game never hides it.
      LopetSignaler.fraPush(message.data);
      // Perf plan Step 7 (C8): the channels and the local-notification plugin are set up after the first frame;
      // a push in that first moment is shown once they are there (before, the app was not yet on screen then).
      await klargjor();
      await showNotification(message);
    });

    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      logd(tag, "onMessageOpenedApp: $message");
      handleNotificationClick(message.data, false);
    });

    FirebaseMessaging.instance.onTokenRefresh.listen((String newToken) async {
      debugPrint("$tag FCM onTokenRefresh");
      await prefSetString(prefDeviceToken, newToken);
      if (prefGetInt(prefUserId) > 0) {
        setFCMToken();
        NtfHooks.reportToken(newToken);
      }
    });

    // The tap that launched the app. Perf plan Step 7 (C8): `main()` waits for this answer (it is one quick call)
    // so the tap is always handled before the app's first frame, as it was when `main()` still had seconds of other
    // work after this line: the route is held ([openPushRoute]) and the shell opens it once Splash is done. Handled
    // later, with Splash on screen, the route would be pushed under Splash and thrown away.
    await handleInitialMessage(FirebaseMessaging.instance.getInitialMessage());
  }

  /// How long `main()` waits for the launching tap's answer before it goes on without it.
  static const Duration initialMessageWait = Duration(milliseconds: 1500);

  /// Handles the launching tap from [first]; completes when it is handled, or after [initialMessageWait] (the
  /// answer is then handled whenever it arrives, as before). Never throws.
  @visibleForTesting
  Future<void> handleInitialMessage(Future<RemoteMessage?> first) async {
    void handle(RemoteMessage? message) {
      logd(tag, "getInitialMessage: $message");
      if (message == null) return;
      try {
        handleNotificationClick(message.data, true);
      } catch (e) {
        debugPrint("$tag initial message: $e");
      }
    }

    var late = false;
    RemoteMessage? message;
    try {
      message = await first.timeout(initialMessageWait, onTimeout: () {
        late = true;
        return null;
      });
    } catch (e) {
      debugPrint("$tag getInitialMessage failed: $e");
      return;
    }
    if (late) {
      unawaited(first.then(handle).catchError((Object e) => debugPrint("$tag getInitialMessage failed: $e")));
    } else {
      handle(message);
    }
  }

  Future initLocalNotification() async {
    if (Platform.isIOS) {
      // set iOS Local notification.
      var initializationSettingsAndroid = const AndroidInitializationSettings(
        'ic_notification',
      );
      // V1-L-01 (App Store §7.4): no prompt at launch — [askWhenNeeded] asks
      // when the customer has a reason (an order placed, Ægil's invitation).
      var initializationSettingsIOS = const DarwinInitializationSettings(
        requestSoundPermission: false,
        requestBadgePermission: false,
        requestAlertPermission: false,
      );
      var initializationSettings = InitializationSettings(
        android: initializationSettingsAndroid,
        iOS: initializationSettingsIOS,
      );
      await flutterLocalNotificationsPlugin.initialize(
        initializationSettings,
        onDidReceiveNotificationResponse: (details) {
          if (details.actionId == NtfPayload.lessAction) {
            _less(details.payload);
            return;
          }
          _selectNotification(details.payload);
        },
      );
    } else {
      var initializationSettingsAndroid = const AndroidInitializationSettings(
        'ic_notification',
      );
      var initializationSettingsIOS = const DarwinInitializationSettings(
        requestSoundPermission: false,
        requestBadgePermission: false,
        requestAlertPermission: false,
      );
      var initializationSettings = InitializationSettings(
        android: initializationSettingsAndroid,
        iOS: initializationSettingsIOS,
      );
      await flutterLocalNotificationsPlugin.initialize(
        initializationSettings,
        onDidReceiveNotificationResponse: (details) {
          if (details.actionId == NtfPayload.lessAction) {
            _less(details.payload);
            return;
          }
          _selectNotification(details.payload);
        },
      );
    }
    FirebaseMessaging.instance
        .getToken()
        .then((token) async {
          // Debug builds only: the device token does not belong in a release log (perf review C10).
          if (kDebugMode) debugPrint("$tag FCM getToken: ${token ?? 'null'}");
          if (token != null) {
            await prefSetString(prefDeviceToken, token);
            if (prefGetInt(prefUserId) > 0) {
              setFCMToken();
              NtfHooks.reportToken(token);
            }
          }
        })
        .catchError((e) {
          debugPrint("FCM token unavailable (likely iOS Simulator): $e");
        });
    live = this;
  }

  /// The service once [initLocalNotification] ran (null in tests).
  static PushNotificationService? live;

  /// V1-L-01 (App Store §7.4): the system's notification prompt comes when the
  /// customer has a reason — right after an order is placed, or «Ja» to Ægil's
  /// push invitation — never at launch. iOS shows it once; later calls are
  /// silent, and Android asks only while notifications are off.
  /// [askWhenNeeded] after [after] (the order's Sporing settles in first);
  /// nothing is scheduled without a live service (tests leave no timer).
  static void askSoon(Duration after) {
    if (live == null) return;
    Future.delayed(after, askWhenNeeded);
  }

  static Future<void> askWhenNeeded() async {
    try {
      await live?._requestPermissions();
    } catch (e) {
      debugPrint("Notification>>> askWhenNeeded failed: $e");
    }
  }

  /// Step 13: «Færre slike» from the push's action — the outcome, not a navigation.
  void _less(String? payload) {
    try {
      final dynamic decoded = jsonDecode(payload ?? "{}");
      if (decoded is Map) NtfHooks.reportLess(Map<String, dynamic>.from(decoded));
    } catch (_) {}
  }

  Future _selectNotification(String? payload) async {
    try {
      final dynamic decoded = jsonDecode(payload ?? "{}");
      if (decoded is! Map) return;
      await handleNotificationClick(Map<String, dynamic>.from(decoded), false);
    } catch (e) {
      debugPrint("$tag _selectNotification decode error: $e");
    }
  }

  /// The ops API the campaign open ping goes through; a fake in tests.
  @visibleForTesting
  static OpsCustomerApi Function() opsApi = OpsCustomerApi.new;

  /// Counts an admin campaign push as opened (backend plan Step 13).
  /// Fire-and-forget: never awaited, never throws. True when a ping was sent
  /// off, i.e. [nd] is a campaign with an id.
  static bool pingCampaignOpened(Map<String, dynamic> nd) {
    final id = PushDeepLink.campaignId(nd);
    if (id == null) return false;
    try {
      unawaited(opsApi().pushOpened(id).catchError((_) => false));
    } catch (_) {}
    return true;
  }

  handleNotificationClick(dynamic notificationData, bool isReplace) {
    final Map<String, dynamic> nd;
    if (notificationData is Map<String, dynamic>) {
      nd = notificationData;
    } else if (notificationData is Map) {
      nd = Map<String, dynamic>.from(notificationData);
    } else {
      debugPrint("$tag handleNotificationClick: invalid payload type");
      return;
    }
    // Before the login gate: the campaign's open count does not depend on
    // where the tap leads.
    pingCampaignOpened(nd);
    // Insights v1.0 Step 7: `push.opened {campaign, kind}` (nothing else of the payload).
    KundeInsights.pushOpened(nd);

    if (!isLoggedIn()) {
      return;
    }

    if (scContext != null) {
      ShowCaseWidget.of(scContext!).dismiss();
    }
    Widget screen = const Splash();
    bool isChatScreen = false;

    // Admin campaigns and the ops pushes (`aerend://` links) route by their
    // own target — before the chat branch, which would read an ops push with
    // a `user_id` and no `notification_type` as a chat message.
    // Customer Step 14: a `/bergen/…` deep link (the assistant's request).
    if (AiPushHook.apne(nd)) return;
    // Notifications plan Step 7: «opened» for the Varselsentral's row, then its own route before the fallbacks.
    NtfHooks.reportOpened(nd);
    if (NtfRouting.route(nd) case final r?) {
      if (openPushRoute(PushRoute.bergen(r), isReplace: isReplace)) return;
      if (navigatorKey.currentState == null || isReplace) return;
    }
    if (PushDeepLink.handles(nd)) {
      final route = PushDeepLink.resolve(nd);
      if (route != null) {
        openPushRoute(route, isReplace: isReplace);
        return;
      }
      // Not understood: Varsler (V2-PUSH-01; it pushed Splash, which restarted the app), never the chat.
      openPushRoute(PushDeepLink.varsler, isReplace: isReplace);
      return;
    }

    final String? feedPayloadType = nd[NotificationConstant.feedType]
        ?.toString();
    if (feedPayloadType == NotificationConstant.feedNewPost) {
      final String? postId = nd[NotificationConstant.postId]?.toString();
      if (postId != null && postId.isNotEmpty) {
        screen = PostDetailScreen(postId: postId);
        if (isReplace) {
          openScreenWithClearPrevious(navigatorKey.currentContext!, screen);
        } else {
          openScreen(navigatorKey.currentContext!, screen);
        }
        return;
      }
    }
    if (feedPayloadType == NotificationConstant.feedNewStory) {
      final String? storeId = nd[NotificationConstant.storeId]?.toString();
      if (storeId != null && storeId.isNotEmpty) {
        // V1-U-03: the Bergen store profile, not the old feed one.
        final bergen = BergenRoutes.generate(RouteSettings(name: '/bergen/butikkprofil/$storeId'));
        if (bergen != null) {
          navigatorKey.currentState?.push(bergen);
          return;
        }
        screen = StoreProfileScreen(storeId: storeId);
        if (isReplace) {
          openScreenWithClearPrevious(navigatorKey.currentContext!, screen);
        } else {
          openScreen(navigatorKey.currentContext!, screen);
        }
        return;
      }
    }

    if (nd[NotificationConstant.notificationType] == null) {
      if (nd[NotificationConstant.userId] != null) {
        if (chatState != null && chatState!.mounted) isChatScreen = true;
        clearChatAppBadge();
        screen = Chatting(
          chatWithId: nd[NotificationConstant.userId].toString(),
          chatWithName: nd[NotificationConstant.title].toString(),
          chatWithImage: nd[NotificationConstant.userImg].toString(),
          chatWithServicesName: (nd[NotificationConstant.userServiceName] ?? "")
              .toString(),
          chatWithUserType:
              int.tryParse(
                (nd[NotificationConstant.userType] ?? "-1").toString(),
              ) ??
              -1,
        );
      }
    } else {
      int notificationType = int.parse(
        (nd[NotificationConstant.notificationType] ?? 0).toString(),
      );
      int orderId = int.parse(
        (nd[NotificationConstant.orderId] ?? 0).toString(),
      );
      int serviceCategoryId = int.parse(
        (nd[NotificationConstant.serviceCategoryId] ?? 0).toString(),
      );

      if (notificationType == 6) {
        screen = const WalletTransaction(fromNotification: true);
      } else if (notificationType != 0) {
        //TRANSPORT
        if (serviceCategoryId == 1 ||
            serviceCategoryId == 2 ||
            serviceCategoryId == 4) {
          screen = openRideDetailScreen(orderId, serviceCategoryId);
        } else if (serviceCategoryId >= 5 && serviceCategoryId <= 10) {
          //food delivery — AGIL-1 v2 Phase 6: the Bergen Sporing screen.
          final bergen = BergenRoutes.generate(
            RouteSettings(name: '/bergen/sporing/$orderId'),
          );
          if (bergen != null) {
            navigatorKey.currentState?.push(bergen);
            return;
          }
          screen = TrackOrder(
            orderId: orderId,
            isFromPlacedOrder: false,
            isFromNotification: true,
          );
        }
      }
    }
    // V2-PUSH-01: nothing matched (an admin «Push-meldinger» topic push, `notification_type` 0; a Varselsentral
    // broadcast or digest without a route): Varsler, where the same message is a card. It pushed Splash, which
    // ran the app's start again (seen on the sim); a launching tap holds the route for the shell.
    if (screen is Splash) {
      openPushRoute(PushDeepLink.varsler, isReplace: isReplace);
      return;
    }
    if (isReplace) {
      openScreenWithClearPrevious(navigatorKey.currentContext!, screen);
    } else if (isChatScreen) {
      openScreenWithReplacePrevious(navigatorKey.currentContext!, screen);
    } else {
      openScreen(navigatorKey.currentContext!, screen);
    }
  }

  /// Opens [route] over the Bergen shell. Before the shell is up (a tap that
  /// launched the app — Splash still runs and would replace anything pushed
  /// under it — or no navigator yet), the route is held and the shell opens
  /// it when it builds ([HomeMainV1State] takes it). True when opened now.
  static bool openPushRoute(PushRoute route, {bool isReplace = false}) {
    if (route.kind == PushRouteKind.ignore) return false;
    final nav = navigatorKey.currentState;
    final shell = HomeMainV1State.current;
    final shellUp = shell != null && shell.mounted;
    if (nav == null || (!shellUp && isReplace)) {
      PushDeepLink.hold(route);
      return false;
    }
    final ctx = nav.context;
    switch (route.kind) {
      case PushRouteKind.shell:
        if (shellUp) {
          nav.popUntil((r) => r.isFirst);
          shell.switchToTab(route.tab);
        } else {
          openScreenWithClearPrevious(ctx, HomeMainV1(homeIndex: route.tab));
        }
      case PushRouteKind.swipe:
        openScreen(ctx, const SwipeReen());
      case PushRouteKind.bergen:
        // Insights v1.0 Step 7: a store opened from a push is `from: link` (store.opened / product.opened).
        final page = BergenRoutes.generate(
          RouteSettings(name: route.name, arguments: <String, String>{'from': 'link', ...route.arguments}),
        );
        if (page != null) {
          nav.push(page);
        } else {
          if (shellUp) shell.switchToTab(0);
          // V2-DL-01: say the page was not found instead of landing on Hjem without a word.
          showBergenToast(nav.context, BergenRoutes.lenkeUkjent, overlay0: nav.overlay);
        }
      case PushRouteKind.post:
        openScreen(ctx, PostDetailScreen(postId: route.postId!));
      case PushRouteKind.ignore:
        return false;
    }
    return true;
  }

  /// The shell is up: open what a launching tap left waiting, if anything.
  static void openPendingPushRoute() {
    final route = PushDeepLink.takePending();
    if (route != null) openPushRoute(route);
  }

  openRideDetailScreen(int orderId, int serviceCategoryId) {
    return RideDetail(
      rideId: orderId,
      rideType: languages.courierDelivery,
      isFromNotification: true,
    );
  }

  _requestPermissions() async {
    if (Platform.isIOS || Platform.isMacOS) {
      await flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
      await flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
            MacOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } else if (Platform.isAndroid) {
      final AndroidFlutterLocalNotificationsPlugin? androidImplementation =
          flutterLocalNotificationsPlugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();
      final bool isGranted =
          await androidImplementation?.areNotificationsEnabled() ?? false;
      if (!isGranted) {
        final bool? granted = await androidImplementation
            ?.requestNotificationsPermission();
        debugPrint("Notification Permission: $granted");
      }
    }
  }

  Future<String> autoRefreshCredentialsInitialize() async {
    try {
      AccessCredentials? pushAccessTokenCred;
      String prefAccountAccessToken = prefGetString(
        prefServiceAccountAccessToken,
      ).trim();
      if (prefAccountAccessToken.isNotEmpty) {
        pushAccessTokenCred = AccessCredentials.fromJson(
          jsonDecode(prefAccountAccessToken),
        );
      }

      if (firebaseProjectId.trim().isEmpty) {
        String source = await rootBundle.loadString(
          'assets/json/service_account.json',
        );
        final serviceAccount = jsonDecode(source);
        if (serviceAccount['project_id'] != null) {
          firebaseProjectId = serviceAccount['project_id'];
        }
      }

      if (pushAccessTokenCred != null &&
          !pushAccessTokenCred.accessToken.hasExpired) {
        return pushAccessTokenCred.accessToken.data;
      }

      String source = await rootBundle.loadString(
        'assets/json/service_account.json',
      );
      final serviceAccount = jsonDecode(source);
      var accountCredentials = ServiceAccountCredentials.fromJson(
        serviceAccount,
      );

      AutoRefreshingAuthClient autoRefreshingAuthClient =
          await clientViaServiceAccount(accountCredentials, [
            'https://www.googleapis.com/auth/firebase.messaging',
          ]);

      /// initialization
      pushAccessTokenCred = autoRefreshingAuthClient.credentials;
      // when new credentials are available, pushAccessTokenCred will be updated
      // (it checks if the current credentials is expired)
      autoRefreshingAuthClient.credentialUpdates.listen((cred) {
        pushAccessTokenCred = cred;
      });
      prefSetString(
        prefServiceAccountAccessToken,
        jsonEncode(pushAccessTokenCred),
      );
      return pushAccessTokenCred!.accessToken.data;
    } catch (e) {
      // Invalid/missing service-account JWT must not crash app startup.
      logd(tag, "autoRefreshCredentialsInitialize failed: $e");
      return '';
    }
  }
}

class NotificationConstant {
  static const feedType = 'type';
  static const feedNewPost = 'feed_new_post';
  static const feedNewStory = 'feed_new_story';
  static const postId = 'post_id';
  static const storyId = 'story_id';
  static const storeId = 'store_id';
  static const title = 'title';
  static const titleCode = 'title_code';
  static const message = 'message';
  static const messageCode = 'message_code';
  static const desc = 'desc';
  static const notificationType = 'notification_type';
  static const userId = 'user_id';
  static const userImg = 'user_img';
  static const userServiceName = 'user_service_name';
  static const orderId = 'order_id';
  static const orderStatus = 'order_status';
  static const serviceCategoryId = 'service_category_id';
  static const bookingType = 'booking_type';
  static const userType = 'user_type';
}
