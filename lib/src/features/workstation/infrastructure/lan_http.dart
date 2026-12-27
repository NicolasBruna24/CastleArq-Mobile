part of 'lan_client.dart';

enum _Route {
  pairings('POST', 201),
  connections('POST', 201),
  status('GET', 200),
  capabilities('GET', 200);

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
    Map<String, String>? body,
  }) {
    final payload = body == null ? '' : jsonEncode(body);
    if ((workstation.version == 2 && !awaitsApproval) !=
            (certificate != null) ||
        (bearer == null) != awaitsApproval ||
        (body != null) != awaitsApproval) {
      throw _configuration;
    }
    final endpoint = workstation.endpoint;
    final head = StringBuffer()
      ..write(
        '${_route.method} /lan/v${workstation.version}/${_route.name} HTTP/1.1\r\n',
      )
      ..write('Host: ${endpoint.ip}:${endpoint.port}\r\n')
      ..write('Connection: close\r\n');
    if (workstation.version == 2) {
      head.write('Accept: application/json\r\nAccept-Encoding: identity\r\n');
    }
    if (bearer != null) head.write('Authorization: Bearer $bearer\r\n');
    if (body != null) {
      if (utf8.encode(payload).length > 4096) {
        throw const LanException(LanFailure.tooLarge);
      }
      head.write(
        'Content-Type: application/json\r\n'
        'Content-Length: ${utf8.encode(payload).length}\r\n',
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

  // Incluye la espera del canal, TCP, TLS y margen para la aprobación local.
  Duration get timeout => Duration(seconds: awaitsApproval ? 85 : 25);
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
    final lines = ascii.decoder.convert(bytes, 0, boundary).split('\r\n');
    if (lines.length > 33 || lines.first.length > 1024) throw tooLarge;
    final statusLine = RegExp(r'^HTTP/1\.1 ([0-9]{3}) [ -~]*$')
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
    final length = headers['content-length'] ?? '';
    if (headers['content-type'] != 'application/json' ||
        headers['cache-control'] != 'no-store' ||
        headers['connection']?.toLowerCase() != 'close' ||
        headers.containsKey('transfer-encoding') ||
        headers.containsKey('content-encoding') ||
        !RegExp(r'^[1-9][0-9]*$').hasMatch(length)) {
      throw _protocol;
    }
    if (length.length > 4 || int.parse(length) > 4096) throw tooLarge;
    final end = offset + int.parse(length);
    if (bytes.length < end) throw disconnected;
    if (bytes.length != end) throw _protocol;
    final data = _jsonObject(utf8.decoder.convert(bytes, offset));
    if (status == route.success) return data;
    final code =
        _errors[status] ??
        (version == 2
            ? const {409: 'BUSY', 503: 'UNAVAILABLE', 504: 'TIMEOUT'}[status]
            : null);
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
    if (code == null ||
        data['error_code'] != code ||
        id is! String ||
        !RegExp(r'^[0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15}$').hasMatch(id)) {
      throw _protocol;
    }
    throw LanHttpException._(status, code, id, retry);
  } on FormatException {
    throw _protocol;
  }
}
