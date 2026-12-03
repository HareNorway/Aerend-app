import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'config.dart';
import 'insights.dart';

/// Insights v1.0 Step 7 (spec T16; plan Step 7 «Sentry»): crash reports for the three apps, one Sentry project each
/// (EU region). Errors, crashes and release health; a little tracing; nothing else.
///
/// - **Key (DSN):** `--dart-define=SENTRY_DSN=…` wins (an empty value switches Sentry off). Without the define a
///   release build uses the app's own project key, so a store build never goes out without crash reports; debug and
///   profile builds send nothing (plan D25). The DSN is a public client key, not a secret.
/// - **Off:** session replay (spec T15 puts replay on PostHog, behind `insights.replay`), logs, metrics, screenshots,
///   the view hierarchy, print and tap breadcrumbs, `sendDefaultPii`. Sentry's own install id is the only user field
///   kept: it counts devices, never a person.
/// - **[scrub]** drops request bodies, query strings, route arguments and free text in breadcrumbs, and masks e-mail
///   addresses and phone numbers in error messages.
/// - **Tags:** `app` and `screen` (the tracking plan's screen key, read from [Insights.currentScreen]).
/// - **Consent:** a crash report is not behaviour data (spec §4 lists views, impressions, searches, taps and time),
///   so it is sent without the Insights yes, like the server facts.
abstract final class AerendCrash {
  static bool _on = false;

  /// True once Sentry was started with a key.
  static bool get on => _on;

  /// The key this build uses: the define, else [builtIn] in a release build, else none.
  static String dsn(String builtIn) {
    if (const bool.hasEnvironment('SENTRY_DSN')) return const String.fromEnvironment('SENTRY_DSN');
    return kReleaseMode ? builtIn : '';
  }

  /// Traces: 10 % in store builds, all in the others (`slow_screen`; plan Step 7).
  static double tracesFor(String channel) => channel == 'store' ? 0.1 : 1.0;

  /// Starts Sentry around [appRunner] when there is a key; otherwise just runs the app.
  ///
  /// [app] is `kunde` · `bud` · `partner`; [channel] the build channel ([InsightsConfig.channel]). The release name is
  /// Sentry's default, `{bundle id}@{version}+{build}`.
  static Future<void> start({
    required String app,
    required String dsn,
    required String channel,
    required FutureOr<void> Function() appRunner,
  }) async {
    if (dsn.isEmpty) {
      await appRunner();
      return;
    }
    _on = true;
    await SentryFlutter.init((SentryFlutterOptions o) => configure(o, app: app, dsn: dsn, channel: channel), appRunner: appRunner);
    // A debug check that the key works (plan Step 7 «Proving it works»): `--dart-define=SENTRY_TEST=true`.
    if (const bool.fromEnvironment('SENTRY_TEST')) {
      unawaited(Sentry.captureException(StateError('Sentry test error ${DateTime.now().toUtc().toIso8601String()}')));
    }
  }

  /// The options, apart so a test can read them.
  @visibleForTesting
  static void configure(SentryFlutterOptions o, {required String app, required String dsn, required String channel}) {
    o
      ..dsn = dsn
      ..environment = InsightsConfig.channel(channel)
      ..tracesSampleRate = tracesFor(InsightsConfig.channel(channel))
      ..sendDefaultPii = false
      ..attachScreenshot = false // the view hierarchy is off by default (an experimental option; not touched)
      ..enableLogs = false
      ..enableMetrics = false
      ..enablePrintBreadcrumbs = false
      ..enableUserInteractionBreadcrumbs = false
      ..enableUserInteractionTracing = false
      ..beforeSend = ((SentryEvent e, Hint h) => scrub(e, app: app))
      ..beforeBreadcrumb = ((Breadcrumb? b, Hint h) => scrubBreadcrumb(b));
    o.replay
      ..sessionSampleRate = 0
      ..onErrorSampleRate = 0;
  }

  static final RegExp _email = RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}');
  // A Norwegian or international phone number: +47 and 8 digits, or 8 digits in groups (not ids inside words).
  static final RegExp _phone = RegExp(r'(?<![\w/])(?:\+|00)?(?:47[\s-]?)?(?:\d[\s-]?){7}\d(?![\w/])');

  /// Masks e-mail addresses and phone numbers in free text.
  static String mask(String s) => s.replaceAll(_email, '[e-post]').replaceAll(_phone, '[telefon]');

  /// The `beforeSend` hook.
  static SentryEvent scrub(SentryEvent e, {required String app}) {
    e.request = null;
    e.serverName = null;
    final SentryUser? u = e.user;
    e.user = u?.id == null ? null : SentryUser(id: u!.id);
    for (final SentryException x in e.exceptions ?? const <SentryException>[]) {
      if (x.value != null) x.value = mask(x.value!);
    }
    final SentryMessage? m = e.message;
    if (m != null) e.message = SentryMessage(mask(m.formatted), template: m.template == null ? null : mask(m.template!));
    e.breadcrumbs = e.breadcrumbs?.map(scrubBreadcrumb).whereType<Breadcrumb>().toList();
    e.tags = <String, String>{...?e.tags, 'app': app, if (Insights.i.currentScreen != null) 'screen': Insights.i.currentScreen!};
    return e;
  }

  /// Keeps what a breadcrumb is (category, type, level, time) and only the data that cannot hold a person: an HTTP
  /// call's method, status and path; a route change's route names.
  static Breadcrumb? scrubBreadcrumb(Breadcrumb? b) {
    if (b == null) return null;
    final Map<String, dynamic> d = b.data ?? const <String, dynamic>{};
    final Map<String, dynamic> kept = <String, dynamic>{};
    if (b.category == 'http' || b.type == 'http') {
      for (final String k in <String>['method', 'status_code', 'reason']) {
        if (d[k] != null) kept[k] = d[k];
      }
      final Object? url = d['url'];
      if (url is String) kept['url'] = url.split('?').first.split('#').first;
    } else if (b.category == 'navigation' || b.type == 'navigation') {
      for (final String k in <String>['state', 'from', 'to']) {
        if (d[k] is String) kept[k] = d[k];
      }
    } else if (b.category == 'app.lifecycle' || b.category == 'device.orientation' || b.category == 'device.connectivity') {
      kept.addAll(d);
    }
    b.data = kept.isEmpty ? null : kept;
    if (b.message != null) b.message = mask(b.message!);
    return b;
  }
}
