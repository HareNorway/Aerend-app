/// What the app tells the package once, at start (spec §3.1 fields the package adds by itself).
class InsightsConfig {
  const InsightsConfig({
    required this.source,
    required this.appVersion,
    required this.platform,
    required this.deviceId,
    this.buildChannel = 'dev',
    this.osVersion,
    this.planVersion = 1,
    this.batchMax = 50,
    this.flushAt = 20,
    this.flushSeconds = 30,
    this.queueMax = 500,
    this.impressionMs = 1000,
    this.sessionGapMinutes = 30,
  });

  /// `kunde` · `bud` · `partner`.
  final String source;
  final String appVersion;

  /// `store` · `testflight` · `internal` · `dev` (`--dart-define=BUILD_CHANNEL`). Anything but `store` is test traffic
  /// on the server (spec T21).
  final String buildChannel;

  /// `ios` · `android` · `web`.
  final String platform;
  final String? osVersion;

  /// The install's id (the app's existing install id). Never a person.
  final String deviceId;

  /// The tracking plan's version this build was made against.
  final int planVersion;

  /// Policies (spec §9): `insights.batch_max`, the flush trigger, `insights.flush_seconds`, `insights.queue_max`,
  /// `insights.impression_ms`. The app may pass the server's values; these are the spec's defaults.
  final int batchMax;
  final int flushAt;
  final int flushSeconds;
  final int queueMax;
  final int impressionMs;

  /// A session ends after this long in the background; the next foreground starts a new one.
  final int sessionGapMinutes;

  /// The build channel from `--dart-define=BUILD_CHANNEL` (spec T21, plan Q4). Unknown values are `dev`.
  static String channel(String raw) => const <String>{'store', 'testflight', 'internal', 'dev'}.contains(raw) ? raw : 'dev';
}
