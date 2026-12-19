import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:aerend_insights/aerend_insights.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../networking/api_constant.dart';
import '../../networking/api_http.dart';
import '../../networking/ops/ops_customer_api.dart';
import '../../utils/shared_pref_utill.dart';
import '../customer/beacons.dart';
import '../push_deep_link.dart';
import '../../screens/bergen/kit/fane_bytte.dart';

/// The aerend-kunde Sentry project's public client key (EU); used only by release builds without `--dart-define=SENTRY_DSN`.
const String kKundeSentryDsn = 'https://22922d6b86d50071bf29d059f3bcdc31@o4512536246616064.ingest.de.sentry.io/4512536273092688';

/// Insights v1.0 Step 5 (spec §3.2, §4): Ærend Kunde's side of the package. The batch goes to `POST /api/v1/events`
/// gzipped, signed with the customer's `user_id` + `access_token` when logged in (the server takes the person from the
/// login, never from the body). One timer: the health beacons flush on the package's tick (plan D5).
abstract final class KundeInsights {
  /// `--dart-define=BUILD_CHANNEL=store|testflight|internal|dev` (plan Q4). A release build without it is a store build,
  /// so real data is never marked as test; TestFlight and internal builds pass their channel.
  static String get buildChannel {
    const String raw = String.fromEnvironment('BUILD_CHANNEL');
    if (raw.isNotEmpty) return InsightsConfig.channel(raw);
    return kReleaseMode ? 'store' : 'dev';
  }

  /// V1-NET-05: this run read the consent settings (`GET v1/consent`). Without them the app cannot know whether the
  /// customer answered on an earlier install or whether collecting is off, so it does not ask this run.
  static bool innstillingerLest = false;

  static Future<void> start({required String appVersion}) async {
    try {
      final InsightsStore store = PrefsInsightsStore();
      final KundeInsightsTransport transport = KundeInsightsTransport();
      final String device = await _installId();
      final Map<String, Object?>? server = await transport.settings(device);
      innstillingerLest = server != null;
      final Map<String, Object?> p = (server?['policies'] as Map?)?.cast<String, Object?>() ?? const <String, Object?>{};
      int pol(String k, int d) => (p[k] as num?)?.toInt() ?? d;
      final Insights c = await Insights.start(
        InsightsConfig(
          source: 'kunde',
          appVersion: appVersion,
          platform: Platform.isAndroid ? 'android' : (Platform.isIOS ? 'ios' : 'web'),
          osVersion: _os(),
          deviceId: device,
          buildChannel: buildChannel,
          batchMax: pol('batch_max', 50),
          flushSeconds: pol('flush_seconds', 30),
          queueMax: pol('queue_max', 500),
          impressionMs: pol('impression_ms', 1000),
        ),
        transport: transport,
        store: store,
      );
      // A device that answered before (a reinstall keeps nothing on the phone, the server keeps the answer).
      if (c.consent == null && server?['consent'] is bool) {
        c.consent = server!['consent']! as bool;
        await store.write('aerend_insights.consent', c.consent! ? '1' : '0');
        await store.write('aerend_insights.consent_sent', c.consent! ? '1' : '0');
      }
      if (server?['collect'] == false) await c.disable();
      c.onTick.add(() => CusBeacons.current?.flush() ?? Future<void>.value());
      CusBeacons.current?.stop();
      // The four tabs are screens of their own (they are not routes).
      BergenFaneBytte.aktiv.addListener(() => Insights.i.screen(tabScreen));
      route(CusSkjermObserver.naa);
    } catch (e) {
      debugPrint('Insights start: $e');
    }
  }

  /// The four tabs of the shell (BergenTab order).
  static const List<String> tabs = <String>['home', 'explore', 'cart', 'me'];

  static String get tabScreen => tabs[BergenFaneBytte.aktiv.value.clamp(0, tabs.length - 1)];

  /// The plan's screen key for a route name (CusSkjermObserver's, ids already removed): `/bergen/sporing/hjelp` →
  /// `sporing.hjelp`; another named route keeps its name; the shell (`/`, unnamed) is the current tab.
  static String? screenKey(String? name) {
    if (name == null || name.isEmpty || !name.startsWith('/')) return null;
    String k = name.startsWith('/bergen/') ? name.substring(8) : name.substring(1);
    k = k.replaceAll(RegExp(r'\{[^}]*\}'), '').replaceAll(RegExp(r'/+$'), '').replaceAll(RegExp(r'/+'), '.');
    return k.isEmpty ? null : (k.length > 64 ? k.substring(0, 64) : k);
  }

  static void route(String? name) => Insights.i.screen(screenKey(name) ?? tabScreen);

  // ------------------------------------------------------------------ Step 7 events (spec §3.4 Kunde)

  /// `push.opened` props from a tapped push's data: the campaign id when it is an admin campaign, and the push's kind
  /// (`type` · `kind` · `notification_type`, at most 48 characters). Nothing else of the payload; null fields left out.
  static Map<String, Object?> pushProps(Map<String, dynamic> nd) {
    final String? campaign = PushDeepLink.campaignId(nd);
    final String kind = '${nd['type'] ?? nd['kind'] ?? nd['notification_type'] ?? ''}'.trim();
    return <String, Object?>{
      if (campaign != null) 'campaign': campaign.length > 48 ? campaign.substring(0, 48) : campaign,
      if (kind.isNotEmpty) 'kind': kind.length > 48 ? kind.substring(0, 48) : kind,
    };
  }

  /// `push.opened` for a tapped push ([pushProps]).
  static void pushOpened(Map<String, dynamic> nd) => Insights.i.track('push.opened', pushProps(nd));

  /// `onboarding.step {step, key, skipped}`: the step shown (or the one the customer skipped from).
  static Map<String, Object?> onboardingProps(int step, String? key, {bool skipped = false}) =>
      <String, Object?>{'step': step, if (key != null && key.isNotEmpty) 'key': key, 'skipped': skipped};

  static void onboardingStep(int step, String? key, {bool skipped = false}) =>
      Insights.i.track('onboarding.step', onboardingProps(step, key, skipped: skipped));

  /// `assistant.used {kind, acted}`: how Ægil was used (`chat` · `chip` · `intent`) or what the customer did with its
  /// suggestion (`add_item` · `add_basket` · `tool` · `save_door` · `open_store` · `open_app` · `tracking`). Never the text.
  static void assistantUsed(String kind, {bool acted = false}) =>
      Insights.i.track('assistant.used', <String, Object?>{'kind': kind, 'acted': acted});

  /// Where a store or product was opened from: the route argument `from`, else `other`.
  static String from(Object? raw, [String fallback = 'other']) {
    final String f = raw is String ? raw.trim() : '';
    return f.isEmpty ? fallback : (f.length > 32 ? f.substring(0, 32) : f);
  }

  static String? _os() {
    try {
      final String v = Platform.operatingSystemVersion;
      return v.length > 32 ? v.substring(0, 32) : v;
    } catch (_) {
      return null;
    }
  }

  /// The install id the notifications already use (`ntf_install_id`): never a person.
  static Future<String> _installId() async {
    String id = prefGetString('ntf_install_id');
    if (id.isEmpty) {
      final Random r = Random.secure();
      id = List<String>.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      await prefSetString('ntf_install_id', id);
    }
    return id;
  }
}

/// SharedPreferences behind the package's few values.
class PrefsInsightsStore implements InsightsStore {
  @override
  String? read(String key) {
    final String v = prefGetString(key);
    return v.isEmpty ? null : v;
  }

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      await prefRemove(key);
    } else {
      await prefSetString(key, value);
    }
  }
}

/// The batch over the app's pooled Dio, gzipped. Never throws.
class KundeInsightsTransport implements InsightsTransport {
  String get _base => '${BaseUrl.domain}${BaseUrl.endPointBaseUrlApi}v1/';

  Map<String, Object?> _signed(Map<String, Object?> body) => <String, Object?>{...body, ...?OpsCustomerApi.authParams()};

  @override
  Future<InsightsReply?> send(Map<String, Object?> batch) async {
    try {
      final List<int> gz = gzip.encode(utf8.encode(jsonEncode(_signed(batch))));
      final Response<Object?> r = await ApiHttp.plain.post<Object?>('${_base}events',
          data: Stream<List<int>>.value(gz),
          options: Options(headers: <String, Object>{
            'Content-Type': 'application/json',
            'Content-Encoding': 'gzip',
            Headers.contentLengthHeader: gz.length,
            'X-App': 'customer',
          }, sendTimeout: const Duration(seconds: 20), receiveTimeout: const Duration(seconds: 20)));
      final Object? body = r.data;
      if (body is Map && body['collect'] == false) unawaited(Insights.i.disable());
      return InsightsReply.fromJson(body);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> consent(bool yes, Map<String, Object?> header) async {
    try {
      final Response<Object?> r = await ApiHttp.plain.put<Object?>('${_base}consent', data: _signed(<String, Object?>{...header, 'consent': yes}));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// `GET /api/v1/consent`: the device's earlier answer, `collect` and the policies. Null when offline.
  Future<Map<String, Object?>?> settings(String device) async {
    try {
      final Response<Object?> r = await ApiHttp.plain.get<Object?>('${_base}consent', queryParameters: <String, Object>{'device_id': device, 'source': 'kunde'},
          options: Options(receiveTimeout: const Duration(seconds: 8)));
      return (r.data as Map?)?.cast<String, Object?>();
    } catch (_) {
      return null;
    }
  }
}
