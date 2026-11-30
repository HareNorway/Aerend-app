import 'dart:async';
import 'dart:convert';

import 'package:dart_pusher_channels/dart_pusher_channels.dart';
import 'package:flutter/foundation.dart';

import '../../data/ops/tracking_snapshot.dart';
import '../../networking/ops/ops_customer_api.dart';

/// The socket's error callback (the package's own typedef is not exported): retry with `refresh`.
typedef AeSocketErrorHandler = void Function(dynamic exception, StackTrace trace, void Function() refresh);

/// Live Tracking step plan P4 (v1.1 §4.2 path 1): the order's channel `private-order.{id}` on the server's Soketi
/// (Pusher protocol, `dart_pusher_channels` 1.3.1 — the same client as Ærend Bud).
///
/// * Connected only while the tracking screen is visible ([connect] / [disconnect], driven by TrackingSync).
/// * Auth through `POST ops/customer/realtime/auth` with the house credentials — never the default guard.
/// * A dropped socket reconnects after 1 s, 2 s, 4 s … at most 60 s; every (re)connect is reported, so the screen
///   refetches the snapshot (path 3).
///
/// Host, port, TLS and key come from the snapshot's `realtime` block; nothing is built in.
class AeRealtime {
  AeRealtime({OpsCustomerApi? api, @visibleForTesting this.clientFactory}) : _api = api ?? OpsCustomerApi();

  final OpsCustomerApi _api;

  /// Tests replace the socket.
  final PusherChannelsClient Function(PusherChannelsOptions options, AeSocketErrorHandler onError)? clientFactory;

  /// `tracking.snapshot`, `tracking.tick`, `tracking.position` (and anything else on the channel), with their data.
  void Function(String event, Map<String, dynamic> data)? onEvent;

  /// The socket is (re)connected and subscribed.
  void Function()? onConnected;

  /// The socket failed (it retries by itself).
  void Function()? onError;

  PusherChannelsClient? _client;
  StreamSubscription<void>? _connected;
  StreamSubscription<ChannelReadEvent>? _events;
  String? _key;
  int _fails = 0;
  Timer? _retry;

  bool get active => _client != null;

  void connect(TrackingRealtimeConfig config) {
    final String key = '${config.key}|${config.host}|${config.port}|${config.tls}|${config.channel}';
    if (key == _key && _client != null) return;
    disconnect();
    if (config.key.isEmpty || config.host.isEmpty || config.channel.isEmpty) return;
    _key = key;
    final PusherChannelsOptions options = PusherChannelsOptions.fromHost(
      scheme: config.tls ? 'wss' : 'ws',
      host: config.host,
      port: config.port,
      key: config.key,
      shouldSupplyMetadataQueries: true,
      metadata: PusherChannelsOptionsMetadata.byDefault(),
    );
    final PusherChannelsClient client = (clientFactory ?? _websocket)(options, _onError);
    _client = client;
    final PrivateChannel channel = client.privateChannel(config.channel, authorizationDelegate: _AeAuth(_api));
    _events = channel.bindToAll().listen((ChannelReadEvent e) {
      if (e.name.startsWith('pusher:') || e.name.startsWith('pusher_internal:')) return;
      onEvent?.call(e.name, decode(e.data));
    });
    _connected = client.onConnectionEstablished.listen((_) {
      _fails = 0;
      channel.subscribeIfNotUnsubscribed();
      onConnected?.call();
    });
    unawaited(client.connect());
  }

  static PusherChannelsClient _websocket(PusherChannelsOptions options, AeSocketErrorHandler onError) =>
      PusherChannelsClient.websocket(options: options, connectionErrorHandler: onError);

  void _onError(dynamic e, StackTrace st, void Function() refresh) {
    _fails++;
    onError?.call();
    _retry?.cancel();
    _retry = Timer(retryDelay(_fails), () {
      if (_client != null) refresh();
    });
  }

  @visibleForTesting
  static Duration retryDelay(int fails) => Duration(seconds: (1 << (fails - 1).clamp(0, 6)).clamp(1, 60));

  void disconnect() {
    _retry?.cancel();
    _retry = null;
    unawaited(_events?.cancel());
    unawaited(_connected?.cancel());
    _events = null;
    _connected = null;
    final PusherChannelsClient? c = _client;
    _client = null;
    _key = null;
    _fails = 0;
    c?.dispose();
  }

  static Map<String, dynamic> decode(Object? raw) {
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.isNotEmpty) {
      try {
        final Object? v = jsonDecode(raw);
        return v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};
      } on Object {
        return const <String, dynamic>{};
      }
    }
    return const <String, dynamic>{};
  }
}

/// `POST ops/customer/realtime/auth` → the Pusher signature for the order's private channel.
class _AeAuth implements EndpointAuthorizableChannelAuthorizationDelegate<PrivateChannelAuthorizationData> {
  _AeAuth(this.api);

  final OpsCustomerApi api;

  @override
  EndpointAuthFailedCallback? get onAuthFailed => null;

  @override
  Future<PrivateChannelAuthorizationData> authorizationData(String socketId, String channelName) async {
    final String? auth = await api.realtimeAuth(socketId, channelName);
    if (auth == null) throw StateError('tracking realtime auth refused');
    return PrivateChannelAuthorizationData(authKey: auth);
  }
}
