part of 'lan_client.dart';

typedef LanSession = ({String id, ModelLimits limits, DateTime expires});
typedef LastOperation = ({String id, String status});
typedef SessionSnapshot = ({
  String status,
  int turns,
  DateTime expires,
  LastOperation? last,
});

ModelLimits _limits(Object? data) {
  if (data is! _Json) throw _protocol;
  _fields(data, {
    'context_tokens',
    'max_message_bytes',
    'max_tokens',
    'max_turns',
    'operation_timeout_seconds',
  });
  int read(String field, int ceiling) {
    final n = data[field];
    if (n is! int || n < 1 || n > ceiling) throw _protocol;
    return n;
  }

  final limits = (
    contextTokens: read('context_tokens', 16384),
    maxMessageBytes: read('max_message_bytes', 4096),
    maxTokens: read('max_tokens', 512),
    maxTurns: read('max_turns', 32),
    operationSeconds: read('operation_timeout_seconds', 240),
  );
  if (limits.operationSeconds != 240 ||
      limits.maxTokens >= limits.contextTokens) {
    throw _protocol;
  }
  return limits;
}

/// Las ofertas opacas viven exclusivamente en el acceso que las recibió.
final class LanInference {
  LanInference(this._client, this.access) {
    if (_client.workstation.version != 2 ||
        !access._matches(_client.workstation) ||
        access.certificate == null) {
      throw _configuration;
    }
  }
  final LanClient _client;
  final LanAccess access;
  final _offers = <PublishedModel, String>{};

  LanRequest _request(_Route route, {String? sid, Map<String, Object>? body}) {
    _checkExpiry(access.expiresAt);
    return LanRequest._(
      _client.workstation,
      route,
      access.expiresAt,
      bearer: access._secret,
      certificate: access.certificate,
      sid: sid,
      body: body,
    );
  }

  Future<List<PublishedModel>> discover() async {
    _offers.clear();
    final data = await _client._send(_request(_Route.models));
    _fields(data, {'models'});
    final items = data['models'];
    if (items is! List || items.length > 1) throw _protocol;
    for (final item in items) {
      if (item is! _Json) throw _protocol;
      _fields(item, {'display_name', 'model_ref', 'limits'});
      final name = item['display_name'];
      if (name is! String || name.trim().isEmpty || !_validText(name, 4096)) {
        throw _protocol;
      }
      _offers[PublishedModel(name, _limits(item['limits']))] = _token(
        item['model_ref'],
      );
    }
    return List.unmodifiable(_offers.keys);
  }

  Future<LanSession> open(PublishedModel model) async {
    final ref = _offers[model];
    if (ref == null) throw _configuration;
    final data = await _client._send(
      _request(_Route.open, body: {'model_ref': ref}),
    );
    _fields(data, {
      'session_id',
      'status',
      'turn_count',
      'expires_at',
      'limits',
    });
    final expires = _expiry(data);
    if (data['status'] != 'ready' ||
        data['turn_count'] is! int ||
        data['turn_count'] != 0 ||
        expires.isAfter(access._serverExpiry)) {
      throw _protocol;
    }
    return (
      id: _uuid(data['session_id']),
      limits: _limits(data['limits']),
      expires: expires,
    );
  }

  Future<SessionSnapshot> snapshot(String sid) async {
    final data = await _client._send(_request(_Route.session, sid: sid));
    _fields(data, {
      'session_id',
      'status',
      'turn_count',
      'expires_at',
      'last_operation',
    });
    final status = data['status'],
        turns = data['turn_count'],
        op = data['last_operation'];
    if (data['session_id'] != sid ||
        turns is! int ||
        turns < 0 ||
        turns > 32 ||
        status is! String ||
        !const {
          'ready',
          'generating',
          'cancelling',
          'closed',
          'failed',
        }.contains(status)) {
      throw _protocol;
    }
    LastOperation? last;
    if (op != null) {
      if (op is! _Json) throw _protocol;
      _fields(op, {'operation_id', 'status'});
      final result = op['status'];
      if (result is! String ||
          !const {
            'running',
            'pending',
            'committed',
            'failed',
            'cancelled',
          }.contains(result)) {
        throw _protocol;
      }
      last = (id: _uuid(op['operation_id']), status: result);
    }
    return (status: status, turns: turns, expires: _expiry(data), last: last);
  }

  Future<void> close(String sid) async {
    await _client._send(_request(_Route.close, sid: sid));
  }

  Future<bool> cancel(String sid, String operation) async {
    final data = await _client._send(
      _request(
        _Route.cancel,
        sid: sid,
        body: {'operation_id': _uuid(operation)},
      ),
    );
    _fields(data, {'operation_id', 'status', 'session_status'});
    final confirmed = data['status'] == 'cancelled';
    if (data['session_status'] != (confirmed ? 'closed' : 'cancelling') ||
        data['operation_id'] != operation) {
      throw _protocol;
    }
    return confirmed;
  }

  static String newOperation() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    return [
      for (var i = 0; i < 16; i++) ...[
        if (const {4, 6, 8, 10}.contains(i)) '-',
        bytes[i].toRadixString(16).padLeft(2, '0'),
      ],
    ].join();
  }

  Future<void> abort() async {
    final transport = _client._transport;
    try {
      if (transport is StreamingLanTransport) await transport.abortStream();
    } on Exception {
      // El cierre local no determina el resultado remoto.
    }
  }

  Future<TurnConfirmed> turn(
    LanSession session,
    int before,
    String operation,
    String prompt,
    int tokens,
    void Function(RemoteEvent) emit,
  ) async {
    final limits = session.limits;
    if (!_validText(prompt, limits.maxMessageBytes) ||
        prompt.trim().isEmpty ||
        tokens < 1 ||
        tokens > limits.maxTokens ||
        tokens + 1 >= limits.contextTokens ||
        before >= limits.maxTurns) {
      throw _configuration;
    }
    final request = _request(
      _Route.turn,
      sid: session.id,
      body: {
        'operation_id': _uuid(operation),
        'prompt': prompt,
        'max_tokens': tokens,
      },
    );
    final transport = _client._transport;
    if (transport is! StreamingLanTransport) {
      throw const LanException(LanFailure.unsupported);
    }
    final decoder = _TurnDecoder(operation, before, tokens, emit);
    try {
      await transport.stream(request, decoder.add).timeout(request.timeout);
    } on TimeoutException {
      unawaited(abort());
      throw const LanException(LanFailure.timeout);
    } on LanException {
      rethrow;
    } on Exception {
      throw const LanException(LanFailure.disconnected);
    }
    return decoder.finish();
  }
}
