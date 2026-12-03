/// Insights v1.0 — the app side of the tracking plan (spec §3.2–§3.5, §4).
///
/// ```dart
/// await Insights.start(InsightsConfig(...), transport: myTransport, store: myStore);
/// Insights.i.screen('home');
/// Insights.i.track('search.submitted', {'text': q, 'results': n});
/// ```
///
/// It never wakes the phone, never starts a background task and never asks for a position. Behaviour events are not
/// queued at all without consent. Server facts (orders, payments, dispatch) are never sent from here (spec rule 1).
library;

export 'src/config.dart';
export 'src/event.dart';
export 'src/ids.dart';
export 'src/impressions.dart';
export 'src/insights.dart';
export 'src/queue.dart';
export 'src/tap.dart';
export 'src/transport.dart';
