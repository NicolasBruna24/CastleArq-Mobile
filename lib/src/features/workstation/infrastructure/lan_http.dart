part of 'lan_client.dart';

enum _Route {
  pairings('POST', 201),
  connections('POST', 201),
  status('GET', 200),
  capabilities('GET', 200),
  models('GET', 200),
  open('POST', 201),
  session('GET', 200),
  turn('POST', 200),
  cancel('POST', 202),
  close('DELETE', 204);

  const _Route(this.method, this.success);
  final String method;
  final int success;
}

final class LanRequest {
  LanRequest._(
    this.workstation,
    this._route,
    this.expiresAt, {
    this.certificate,
    String? bearer,
    Map<String, Object>? body,
    String? sid,
  }) {
    final payload = body == null ? '' : jsonEncode(body);
    if ((workstation.version == 2 && !awaitsApproval) !=
            (certificate != null) ||
        (bearer == null) != awaitsApproval ||
        (body != null) !=
            const {
              _Route.pairings,
              _Route.open,
              _Route.turn,
              _Route.cancel,
            }.contains(_route) ||
        (_route.index >= _Route.models.index && workstation.version != 2)) {
      throw _configuration;
    }
    final endpoint = workstation.endpoint;
    final path = switch (_route) {
      _Route.open => 'sessions',
      _Route.session || _Route.close => 'sessions/${_uuid(sid)}',
      _Route.turn => 'sessions/${_uuid(sid)}/turns/stream',
      _Route.cancel => 'sessions/${_uuid(sid)}/cancel',
      _ => _route.name,
    };
    final head = StringBuffer()
      ..write(
        '${_route.method} /lan/v${workstation.version}/$path HTTP/1.1\r\n',
      )
      ..write('Host: ${endpoint.ip}:${endpoint.port}\r\n')
      ..write('Connection: close\r\n');
    if (workstation.version == 2) {
      final accept = _route == _Route.turn
          ? 'text/event-stream'
          : 'application/json';
      head.write('Accept: $accept\r\nAccept-Encoding: identity\r\n');
    }
    if (bearer != null) head.write('Authorization: Bearer $bearer\r\n');
    if (body != null) {
      final size = utf8.encode(payload).length;
      if (size > (_route == _Route.turn ? 16384 : 4096)) {
        throw _route == _Route.turn
            ? _configuration
            : const LanException(LanFailure.tooLarge);
      }
      head.write(
        'Content-Type: application/json\r\n'
        'Content-Length: $size\r\n',
      );
    }
    bytes = utf8.encode('$head\r\n$payload').asUnmodifiableView();
  }

  final Workstation workstation;
  final ClientCertificate? certificate;
  final _Route _route;
  final DateTime expiresAt;
  late final Uint8List bytes;
  bool get awaitsApproval => _route == _Route.pairings;

  bool get opensSession => _route == _Route.open;
  bool get generates => _route == _Route.turn;
  bool get control =>
      const {_Route.session, _Route.cancel, _Route.close}.contains(_route);

  // Plazo absoluto, incluida la espera del canal, TCP y TLS.
  Duration get timeout => Duration(
    seconds: switch (_route) {
      _Route.pairings => 85,
      _Route.open => 90 + 25,
      _Route.turn => 240 + 25,
      _Route.close => 12 + 25,
      _ => 25,
    },
  );
}

const _errors = {
  400: 'REQUEST_INVALID',
  401: 'UNAUTHORIZED',
  403: 'FORBIDDEN',
  404: 'NOT_FOUND',
  413: 'BODY_TOO_LARGE',
  415: 'UNSUPPORTED_MEDIA_TYPE',
  429: 'RATE_LIMITED',
  431: 'HEADERS_TOO_LARGE',
};

_Json _response(_Route route, Uint8List bytes, int version) {
  const tooLarge = LanException(LanFailure.tooLarge);
  const disconnected = LanException(LanFailure.disconnected);
  if (bytes.length > 8192 + 4096) throw tooLarge;
  // Latin-1 conserva los índices de bytes. El JSON se decodifica como UTF-8.
  final boundary = latin1.decode(bytes).indexOf('\r\n\r\n');
  if (boundary < 0) throw bytes.length >= 8192 ? tooLarge : disconnected;
  final offset = boundary + 4;
  if (offset > 8192 || bytes.length - offset > 4096) throw tooLarge;
  try {
    final (status, headers) = _head(bytes, boundary);
    if (status == 204) {
      if (route != _Route.close ||
          offset != bytes.length ||
          headers.containsKey('content-type') ||
          headers.containsKey('content-length') ||
          headers.containsKey('transfer-encoding')) {
        throw _protocol;
      }
      return {};
    }
    final length = headers['content-length'] ?? '';
    if (headers['content-type'] != 'application/json' ||
        headers.containsKey('transfer-encoding') ||
        !RegExp(r'^[1-9][0-9]*$').hasMatch(length)) {
      throw _protocol;
    }
    if (length.length > 4 || int.parse(length) > 4096) throw tooLarge;
    final end = offset + int.parse(length);
    if (bytes.length < end) throw disconnected;
    if (bytes.length != end) throw _protocol;
    final data = _jsonObject(utf8.decoder.convert(bytes, offset));
    if (route != _Route.turn && status == route.success) {
      if (route == _Route.cancel && data['status'] != 'pending') {
        throw _protocol;
      }
      return data;
    }
    if (route == _Route.cancel && status == 200) {
      if (data['status'] != 'cancelled') throw _protocol;
      return data;
    }
    final code = data['error_code'];
    final extra = const {
      403: {'ADMISSION_DENIED'},
      406: {'NOT_ACCEPTABLE'},
      409: {'BUSY', 'OFFER_STALE', 'OPERATION_CONFLICT', 'CANCELLED'},
      422: {'BUDGET_EXCEEDED'},
      503: {'UNAVAILABLE', 'CLEANUP_UNCONFIRMED'},
      504: {'TIMEOUT'},
    };
    if (code is! String ||
        (code != _errors[status] &&
            !(version == 2 && (extra[status]?.contains(code) ?? false)))) {
      throw _protocol;
    }
    if (code == 'ADMISSION_DENIED' && route != _Route.open) throw _protocol;
    Duration? retry;
    if (status == 429) {
      final raw = headers['retry-after'] ?? '';
      if (!RegExp(r'^[1-9][0-9]*$').hasMatch(raw) ||
          raw.length > 12 ||
          (version == 1 && raw != '60')) {
        throw _protocol;
      }
      retry = Duration(seconds: int.parse(raw));
    }
    final id = data['request_id'];
    _fields(data, {'error_code', 'request_id'});
    if (id is! String ||
        !RegExp(r'^[0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15}$').hasMatch(id)) {
      throw _protocol;
    }
    throw LanHttpException._(status, code, id, retry);
  } on FormatException {
    throw _protocol;
  }
}

(int, Map<String, String>) _head(Uint8List bytes, int boundary) {
  const tooLarge = LanException(LanFailure.tooLarge);
  final lines = ascii.decoder.convert(bytes, 0, boundary).split('\r\n');
  if (lines.length > 33 || lines.first.length > 1024) throw tooLarge;
  final statusLine = RegExp(r'^HTTP/1\.1 ([0-9]{3})(?: [ -~]*)?$')
      .firstMatch(lines.first);
  if (statusLine == null) throw _protocol;
  final status = int.parse(statusLine[1]!);
  final headers = <String, String>{};
  for (final line in lines.skip(1)) {
    final field = RegExp(r'^([A-Za-z-]+): ([ -~]+)$').firstMatch(line);
    if (field == null) throw _protocol;
    final name = field[1]!.toLowerCase();
    if (headers.containsKey(name)) throw _protocol;
    headers[name] = field[2]!;
  }
  if (headers['cache-control'] != 'no-store' ||
      headers['connection']?.toLowerCase() != 'close' ||
      headers.containsKey('content-encoding') ||
      headers.containsKey('trailer')) {
    throw _protocol;
  }
  return (status, headers);
}
