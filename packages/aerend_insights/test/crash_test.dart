import 'package:aerend_insights/aerend_insights.dart';
import 'package:aerend_insights/crash.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Insights v1.0 Step 7 (spec T16; plan Step 7 «Sentry»): what a crash report may carry.
void main() {
  test('the options: errors and a little tracing; replay, logs, metrics, screenshots, prints and taps off', () {
    final SentryFlutterOptions o = SentryFlutterOptions();
    AerendCrash.configure(o, app: 'kunde', dsn: 'https://k@o1.ingest.de.sentry.io/1', channel: 'store');
    expect(o.environment, 'store');
    expect(o.tracesSampleRate, 0.1);
    expect(o.sendDefaultPii, isFalse);
    expect(o.attachScreenshot, isFalse);
    expect(o.enableLogs, isFalse);
    expect(o.enableMetrics, isFalse);
    expect(o.enablePrintBreadcrumbs, isFalse);
    expect(o.enableUserInteractionBreadcrumbs, isFalse);
    expect(o.replay.sessionSampleRate, 0);
    expect(o.replay.onErrorSampleRate, 0);

    final SentryFlutterOptions dev = SentryFlutterOptions();
    AerendCrash.configure(dev, app: 'bud', dsn: 'https://k@o1.ingest.de.sentry.io/2', channel: 'whatever');
    expect(dev.environment, 'dev');
    expect(dev.tracesSampleRate, 1.0);
  });

  test('a debug or test build without the define sends nothing', () {
    expect(AerendCrash.dsn('https://k@o1.ingest.de.sentry.io/1'), isEmpty);
  });

  test('scrub: no request, no user but the install id, no e-mail or phone in the message, the app and screen tags', () async {
    await Insights.start(const InsightsConfig(source: 'kunde', appVersion: '1.0.0', platform: 'android', deviceId: 'd'),
        transport: _NoTransport(), store: InsightsMemoryStore(), timer: false);
    Insights.i.screen('kurv');
    final SentryEvent e = SentryEvent(
      exceptions: <SentryException>[SentryException(type: 'StateError', value: 'no user ola.nordmann@example.no on +47 912 34 567 (order 81234567)')],
      message: SentryMessage('ring 91234567'),
      user: SentryUser(id: 'install-1', email: 'ola@example.no', ipAddress: '10.0.0.1', username: 'ola'),
      request: SentryRequest(url: 'https://x/api?email=a@b.no', data: <String, String>{'address': 'Strandgaten 1'}),
      breadcrumbs: <Breadcrumb>[
        Breadcrumb(category: 'http', type: 'http', data: <String, dynamic>{'url': 'https://x/api/v1/orders?phone=91234567', 'method': 'GET', 'status_code': 200}),
        Breadcrumb(category: 'navigation', type: 'navigation', data: <String, dynamic>{'from': '/kurv', 'to': '/betal', 'to_arguments': <String, String>{'name': 'Ola'}}),
        Breadcrumb(category: 'ui.click', data: <String, dynamic>{'label': 'Ola Nordmann'}, message: 'mail me at a@b.no'),
      ],
    );
    final SentryEvent s = AerendCrash.scrub(e, app: 'kunde');
    expect(s.request, isNull);
    expect(s.user!.id, 'install-1');
    expect(s.user!.email, isNull);
    expect(s.user!.ipAddress, isNull);
    expect(s.user!.username, isNull);
    expect(s.exceptions!.single.value, 'no user [e-post] on [telefon] (order [telefon])');
    expect(s.message!.formatted, 'ring [telefon]');
    expect(s.breadcrumbs![0].data, <String, dynamic>{'method': 'GET', 'status_code': 200, 'url': 'https://x/api/v1/orders'});
    expect(s.breadcrumbs![1].data, <String, dynamic>{'from': '/kurv', 'to': '/betal'});
    expect(s.breadcrumbs![2].data, isNull);
    expect(s.breadcrumbs![2].message, 'mail me at [e-post]');
    expect(s.tags, <String, String>{'app': 'kunde', 'screen': 'kurv'});
  });

  test('ids inside paths and words are left alone', () {
    expect(AerendCrash.mask('GET /api/v1/orders/12345678/lines'), 'GET /api/v1/orders/12345678/lines');
    expect(AerendCrash.mask('build 2024120312'), 'build 2024120312');
  });
}

class _NoTransport implements InsightsTransport {
  @override
  Future<bool> consent(bool yes, Map<String, Object?> header) async => true;

  @override
  Future<InsightsReply?> send(Map<String, Object?> batch) async => null;
}
