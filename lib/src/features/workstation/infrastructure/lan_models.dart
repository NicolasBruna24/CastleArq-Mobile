part of 'lan_client.dart';

typedef _Json = Map<String, dynamic>;
const _protocol = LanException(LanFailure.protocol);
const _configuration = LanException(LanFailure.configuration);

/// Destino y huella completa cotejados por un canal independiente.
final class LanEndpoint {
  LanEndpoint(this.ip, this.port, this.serverId) {
    final parts = ip.split('.');
    if (port < 1024 ||
        port > 65535 ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(serverId) ||
        parts.length != 4 ||
        parts.any(
          (s) =>
              !RegExp(r'^(0|[1-9][0-9]{0,2})$').hasMatch(s) ||
              int.parse(s) > 255,
        )) {
      throw _configuration;
    }
    final second = int.parse(parts[1]);
    if (!(parts[0] == '10' ||
        (parts[0] == '172' && second >= 16 && second <= 31) ||
        (parts[0] == '192' && second == 168))) {
      throw _configuration;
    }
  }

  final String ip;
  final int port;
  final String serverId;
  Uri get origin => Uri(scheme: 'https', host: ip, port: port);
}

final class Workstation {
  Workstation(this.endpoint, Uint8List caDer)
    : caDer = Uint8List.fromList(caDer).asUnmodifiableView() {
    if (caDer.isEmpty || caDer.length > 4096) throw _configuration;
  }

  final LanEndpoint endpoint;
  final Uint8List caDer;
  String get serverId => endpoint.serverId;
}

/// Solo decodifica el sobre LAN v1. La verificación criptográfica del DER
/// frente a la huella confirmada ocurre en cada intercambio, antes del HTTP.
final class LanInvitation {
  LanInvitation._(this.workstation, this._secret, this.expiresAt);

  factory LanInvitation.parse(String envelope, LanEndpoint confirmed) {
    if (envelope.length > 8192 || envelope.codeUnits.any((c) => c > 127)) {
      throw _configuration;
    }
    final data = _jsonObject(envelope);
    _fields(data, {
      'version',
      'ip',
      'port',
      'server_id',
      'ca_der',
      'invitation',
      'expires_at',
    });
    if (data['version'] is! int ||
        data['version'] != 1 ||
        data['port'] is! int ||
        data['port'] != confirmed.port ||
        data['ip'] != confirmed.ip ||
        data['server_id'] != confirmed.serverId) {
      throw _configuration;
    }
    final encoded = data['ca_der'];
    if (encoded is! String || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(encoded)) {
      throw _configuration;
    }
    try {
      final der = base64Url.decode(base64Url.normalize(encoded));
      if (base64Url.encode(der).replaceAll('=', '') != encoded) {
        throw _configuration;
      }
      return LanInvitation._(
        Workstation(confirmed, der),
        _token(data['invitation']),
        _expiry(data),
      );
    } on FormatException {
      throw _configuration;
    }
  }

  final Workstation workstation;
  final String _secret;
  final DateTime expiresAt;
}

sealed class _Credential {
  const _Credential(this.serverId, this.deviceId, this._secret, this.expiresAt);
  final String serverId;
  final String deviceId;
  final String _secret;
  final DateTime expiresAt;
}

final class DeviceCredential extends _Credential {
  const DeviceCredential._(
    super.serverId,
    super.deviceId,
    super.secret,
    super.expiresAt,
  );
  String get deviceToken => _secret;
}

final class LanAccess extends _Credential {
  const LanAccess._(
    super.serverId,
    super.deviceId,
    super.secret,
    super.expiresAt,
  );
  String get accessToken => _secret;
}

final class LanStatus {
  const LanStatus._(this.serverId);
  final String serverId;
  int get apiVersion => 1;
  String get status => 'ready';
}

final class LanCapabilities {
  const LanCapabilities._(
    this.capabilities,
    this.requestsPerMinute,
    this.inFlight,
    this.expiresAt,
  );
  final List<String> capabilities;
  final int requestsPerMinute;
  final int inFlight;
  final DateTime expiresAt;
}

void _fields(_Json data, Set<String> expected) {
  if (data.length != expected.length || !expected.every(data.containsKey)) {
    throw _protocol;
  }
}

_Json _jsonObject(String source) {
  // El reviver visita cada par antes de que el mapa descarte duplicados.
  var pairs = 0;
  var retained = 0;
  try {
    final result = jsonDecode(
      source,
      reviver: (key, value) {
        if (key is String) pairs++;
        if (value is Map) retained += value.length;
        return value;
      },
    );
    if (result is! _Json || pairs != retained) throw _protocol;
    return result;
  } on FormatException {
    throw _protocol;
  }
}

String _device(_Json data) {
  final id = data['device_id'];
  if (id is! String ||
      !RegExp(
        r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
      ).hasMatch(id)) {
    throw _protocol;
  }
  return id;
}

String _token(Object? value) {
  if (value is! String || !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(value)) {
    throw _protocol;
  }
  return value;
}

void _checkExpiry(DateTime expires) {
  if (!DateTime.now().isBefore(expires)) {
    throw const LanException(LanFailure.expired);
  }
}

DateTime _expiry(_Json data) {
  final text = data['expires_at'];
  if (text is! String ||
      !RegExp(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$').hasMatch(text)) {
    throw _protocol;
  }
  final date = DateTime.tryParse(text);
  if (date == null ||
      date.toIso8601String() != text.replaceFirst('Z', '.000Z')) {
    throw _protocol;
  }
  _checkExpiry(date);
  return date;
}
