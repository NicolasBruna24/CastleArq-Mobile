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
  Workstation(this.endpoint, Uint8List caDer, {this.version = 1})
    : caDer = Uint8List.fromList(caDer).asUnmodifiableView() {
    if ((version != 1 && version != 2) ||
        caDer.isEmpty ||
        caDer.length > 4096) {
      throw _configuration;
    }
  }

  final int version;
  final LanEndpoint endpoint;
  final Uint8List caDer;
  String get serverId => endpoint.serverId;
}

/// Decodifica el sobre LAN v1 o v2. La verificación criptográfica del DER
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
        !const {1, 2}.contains(data['version']) ||
        data['port'] is! int ||
        data['port'] != confirmed.port ||
        data['ip'] != confirmed.ip ||
        data['server_id'] != confirmed.serverId) {
      throw _configuration;
    }
    return LanInvitation._(
      Workstation(
        confirmed,
        _der(data['ca_der']),
        version: data['version'] as int,
      ),
      _token(data['invitation']),
      _expiry(data),
    );
  }

  final Workstation workstation;
  final String _secret;
  final DateTime expiresAt;
}

String _encodeDer(Uint8List value) =>
    base64Url.encode(value).replaceAll('=', '');

Uint8List _der(Object? encoded) {
  if (encoded is! String || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(encoded)) {
    throw _protocol;
  }
  try {
    final bytes = base64Url.decode(base64Url.normalize(encoded));
    if (bytes.length > 4096 || _encodeDer(bytes) != encoded) throw _protocol;
    return bytes.asUnmodifiableView();
  } on FormatException {
    throw _protocol;
  }
}

String _alias(Object? value) {
  if (value is! String ||
      !RegExp(
        r'^castlearq\.lan\.client\.v2\.[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ).hasMatch(value)) {
    throw _protocol;
  }
  return value;
}

/// Solo datos públicos de la solicitud. La referencia privada queda en Android.
final class Enrollment {
  Enrollment(String alias, Uint8List csr, this.spki)
    : alias = _alias(alias),
      _csr = _encodeDer(csr) {
    if (csr.isEmpty ||
        csr.length > 2048 ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(spki)) {
      throw _configuration;
    }
  }
  final String alias;
  final String _csr;
  final String spki;
}

final class ClientCertificate {
  const ClientCertificate._(
    this.alias,
    this.der,
    this.deviceId,
    this.expiresAt,
  );
  final String alias;
  final Uint8List der;
  final String deviceId;
  final DateTime expiresAt;

  Map<String, Object> get arguments => {
    'alias': alias,
    'leaf': der,
    'deviceId': deviceId,
    'deviceExpiry': expiresAt.millisecondsSinceEpoch,
  };
}

sealed class _Credential {
  const _Credential(
    this._station,
    this.deviceId,
    this._secret,
    this.expiresAt,
    this.certificate,
  );
  final Workstation _station;
  String get serverId => _station.serverId;
  final String deviceId;
  final String _secret;
  final DateTime expiresAt;
  final ClientCertificate? certificate;

  bool _matches(Workstation station) =>
      station.version == _station.version &&
      (station.version == 2) == (certificate != null) &&
      station.serverId == serverId &&
      station.endpoint.origin == _station.endpoint.origin;
}

final class DeviceCredential extends _Credential {
  DeviceCredential._(
    Workstation station,
    _Json data,
    String? alias,
    DateTime expiry,
  ) : super(
        station,
        _device(data),
        _token(data['device_token']),
        expiry,
        alias == null
            ? null
            : ClientCertificate._(
                alias,
                _der(data['client_cert_der']),
                _device(data),
                expiry,
              ),
      );
  String get deviceToken => _secret;
}

final class LanAccess extends _Credential {
  // La respuesta de capacidades debe repetir la fecha original, incluso
  // si el límite local de 900 s se alcanza antes por desfase de relojes.
  final DateTime _serverExpiry;
  LanAccess._(
    DeviceCredential device,
    String token,
    DateTime expiry,
    this._serverExpiry,
  ) : super(
        device._station,
        device.deviceId,
        token,
        expiry,
        device.certificate,
      );
  String get accessToken => _secret;
}

final class LanStatus {
  const LanStatus._(this.serverId, this.apiVersion);
  final String serverId;
  final int apiVersion;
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
  return _uuid(data['device_id']);
}

String _uuid(Object? id) {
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

DateTime _expiry(_Json data, {bool check = true}) {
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
  if (check) _checkExpiry(date);
  return date;
}

/// Solo reconoce concesiones. Ningún permiso añade rutas al transporte.
List<String> _permissions(Object? values, int version) {
  const reads = {'capabilities.read', 'status.read'};
  const all = {
    ...reads,
    'models.read',
    'sessions.close',
    'sessions.create',
    'sessions.read',
    'turns.cancel',
    'turns.generate',
    'turns.stream',
  };
  final allowed = version == 1 ? reads : all;
  if (values is! List || !values.contains('capabilities.read')) throw _protocol;
  final grants = <String>[];
  for (final value in values) {
    if (value is! String ||
        !allowed.contains(value) ||
        (grants.isNotEmpty && grants.last.compareTo(value) >= 0)) {
      throw _protocol;
    }
    grants.add(value);
  }
  if (grants.any((v) => !reads.contains(v)) &&
      (!grants.contains('status.read') || !grants.contains('models.read'))) {
    throw _protocol;
  }
  if (grants.contains('sessions.create') &&
      (!grants.contains('sessions.read') ||
          !grants.contains('sessions.close'))) {
    throw _protocol;
  }
  if (grants.any((v) => v.startsWith('turns.')) &&
      grants.length != all.length) {
    throw _protocol;
  }
  return List.unmodifiable(grants);
}
