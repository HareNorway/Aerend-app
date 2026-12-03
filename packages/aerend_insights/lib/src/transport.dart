/// How a batch reaches `POST /api/v1/events`. Each app passes its own HTTP client (Kunde: Dio, Bud: BudApi, Partner:
/// PartnerHttp), so the package adds no network dependency. The batch is the body; the app adds its auth and may gzip.
abstract class InsightsTransport {
  /// Sends `{"sent_at": …, "device_id": …, "source": …, "app_version": …, "build_channel": …, "platform": …,
  /// "os_version": …, "plan_version": …, "events": [...]}` and returns the server's answer per event, or null when the
  /// batch did not arrive (offline, timeout, 5xx). Never throws.
  Future<InsightsReply?> send(Map<String, Object?> batch);

  /// `PUT /api/v1/consent` with `{"consent": yes, …header}`. True when the server stored it. Never throws.
  Future<bool> consent(bool yes, Map<String, Object?> header);
}

/// The server's answer: per event `stored` · `duplicate` · `rejected` (with a reason). Stored and duplicate events
/// leave the queue; a rejected event leaves it too (it will never be accepted); events without an answer stay.
class InsightsReply {
  const InsightsReply(this.status);

  /// event_id → `stored` | `duplicate` | `rejected`.
  final Map<String, String> status;

  static InsightsReply? fromJson(Object? body) {
    if (body is! Map) return null;
    final Object? results = body['results'];
    if (results is! List) return null;
    final Map<String, String> s = <String, String>{};
    for (final Object? r in results) {
      if (r is Map && r['event_id'] != null) s['${r['event_id']}'] = '${r['status'] ?? ''}';
    }
    return InsightsReply(s);
  }
}
