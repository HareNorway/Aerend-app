/// Insights v1.0 Step 7 (spec T16): crash reports through Sentry (EU), set up the same way in the three apps.
///
/// ```dart
/// await AerendCrash.start(app: 'kunde', dsn: AerendCrash.dsn(kSentryDsn), channel: channel, appRunner: () => runApp(...));
/// ```
library;

export 'src/crash.dart';
