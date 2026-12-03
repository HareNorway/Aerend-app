/// One event of the tracking plan as the app sends it (spec §3.1). The server adds `received_at`, corrects the clock,
/// and sets `analytics_id`, `zone_id`, `cell_id` and `is_test` itself — the app never sends a person, a place or a
/// position.
class InsightsEvent {
  InsightsEvent({
    required this.eventId,
    required this.name,
    required this.occurredAt,
    required this.sessionId,
    required this.seq,
    required this.consent,
    this.screen,
    this.props = const <String, Object?>{},
    this.orderId,
    this.storeId,
    this.productId,
  });

  final String eventId;
  final String name;
  final DateTime occurredAt;
  final String sessionId;
  final int seq;
  final bool consent;
  final String? screen;
  final Map<String, Object?> props;
  final int? orderId;
  final int? storeId;
  final int? productId;

  Map<String, Object?> toJson() => <String, Object?>{
        'event_id': eventId,
        'name': name,
        'occurred_at': occurredAt.toUtc().toIso8601String(),
        'session_id': sessionId,
        'seq': seq,
        'consent': consent,
        if (screen != null) 'screen': screen,
        if (orderId != null) 'order_id': orderId,
        if (storeId != null) 'store_id': storeId,
        if (productId != null) 'product_id': productId,
        if (props.isNotEmpty) 'props': props,
      };

  static InsightsEvent fromJson(Map<String, Object?> j) => InsightsEvent(
        eventId: '${j['event_id']}',
        name: '${j['name']}',
        occurredAt: DateTime.parse('${j['occurred_at']}'),
        sessionId: '${j['session_id']}',
        seq: (j['seq'] as num?)?.toInt() ?? 0,
        consent: j['consent'] == true,
        screen: j['screen'] as String?,
        orderId: (j['order_id'] as num?)?.toInt(),
        storeId: (j['store_id'] as num?)?.toInt(),
        productId: (j['product_id'] as num?)?.toInt(),
        props: (j['props'] as Map?)?.cast<String, Object?>() ?? const <String, Object?>{},
      );

  /// Events that are sent whatever the consent says: the consent change itself and crashes (plan §2 / Step 7: not
  /// behaviour data). Everything else from an app is behaviour (spec T6) and needs the yes.
  static const Set<String> notBehaviour = <String>{'consent.changed', 'app.crashed'};

  bool get isBehaviour => !notBehaviour.contains(name);
}
