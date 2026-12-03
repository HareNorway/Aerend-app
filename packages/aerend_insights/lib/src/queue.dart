import 'dart:convert';

import 'event.dart';

/// Where the package keeps its few values on the phone (the app passes its SharedPreferences): the queue, the
/// consent and the last session. Synchronous reads, asynchronous writes, as SharedPreferences.
abstract class InsightsStore {
  String? read(String key);
  Future<void> write(String key, String? value);
}

/// An in-memory store (tests, and an app that has no preferences yet).
class InsightsMemoryStore implements InsightsStore {
  final Map<String, String> values = <String, String>{};

  @override
  String? read(String key) => values[key];

  @override
  Future<void> write(String key, String? value) async => value == null ? values.remove(key) : values[key] = value;
}

/// The queue on the phone (spec §3.2): at most [max] events, the oldest dropped first; kept in the store so an app
/// killed while offline sends its events later, once (TI8). Pure logic: no timer, no I/O but the store.
class InsightsQueue {
  InsightsQueue({required this.max, required this.store});

  static const String key = 'aerend_insights.queue.v1';

  final int max;
  final InsightsStore store;
  final List<InsightsEvent> _events = <InsightsEvent>[];

  /// Events dropped because the queue was full, since start (sent as a field of the next batch for the data alarms).
  int dropped = 0;

  /// Consecutive failed sends; the pause before the next try grows with it.
  int failures = 0;
  DateTime? _nextTry;

  int get length => _events.length;
  List<InsightsEvent> get events => List<InsightsEvent>.unmodifiable(_events);

  void load() {
    final String? raw = store.read(key);
    if (raw == null || raw.isEmpty) return;
    try {
      final List<Object?> list = jsonDecode(raw) as List<Object?>;
      for (final Object? j in list) {
        if (j is Map) _events.add(InsightsEvent.fromJson(j.cast<String, Object?>()));
      }
      _trim();
    } catch (_) {
      // A corrupt copy is dropped, never a reason to stop the app.
    }
  }

  Future<void> save() => store.write(key, _events.isEmpty ? null : jsonEncode(_events.map((InsightsEvent e) => e.toJson()).toList()));

  void add(InsightsEvent e) {
    _events.add(e);
    _trim();
  }

  void _trim() {
    while (_events.length > max) {
      _events.removeAt(0);
      dropped++;
    }
  }

  /// Removes every behaviour event (the user said no: nothing collected before the no is sent after it).
  void dropBehaviour() => _events.removeWhere((InsightsEvent e) => e.isBehaviour);

  /// The next batch, oldest first.
  List<InsightsEvent> batch(int size) => _events.take(size).toList();

  /// The server answered: every event it named leaves the queue (stored, duplicate or rejected for good).
  void answered(Iterable<String> eventIds) {
    final Set<String> ids = eventIds.toSet();
    _events.removeWhere((InsightsEvent e) => ids.contains(e.eventId));
    failures = 0;
    _nextTry = null;
  }

  /// The batch did not arrive: try again after 5 s, 10 s, 20 s … at most 5 min.
  void failed(DateTime now) {
    failures++;
    final int seconds = (5 * (1 << (failures - 1).clamp(0, 6))).clamp(5, 300);
    _nextTry = now.add(Duration(seconds: seconds));
  }

  bool mayTry(DateTime now) => _nextTry == null || !now.isBefore(_nextTry!);
}
