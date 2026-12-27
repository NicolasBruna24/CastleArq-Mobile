part of 'lan_client.dart';

/// Candidato sin autorización para enviar. El llamador debe cotejar los tres
/// datos con la consola independiente antes de confirmar.
final class PairingCandidate {
  PairingCandidate._(this._invitation);
  final LanInvitation _invitation;
  Workstation get workstation => _invitation.workstation;
  DateTime get expiresAt => _invitation.expiresAt;

  factory PairingCandidate.scan(String text) {
    if (text.length > 8192 ||
        !text.startsWith('{') ||
        !text.endsWith('}') ||
        text.indexOf('{', 1) != -1 ||
        text.contains('[') ||
        text.contains('\\')) {
      throw _configuration;
    }
    final data = _jsonObject(text);
    if (data case {'ip': String ip, 'port': int port, 'server_id': String id}) {
      // Core emite ASCII compacto sin escapes, envoltorio ni salto final.
      if (jsonEncode(data) != text) throw _configuration;
      final candidate = LanInvitation.parse(text, LanEndpoint(ip, port, id));
      if (candidate.expiresAt.isAfter(
        DateTime.now().toUtc().add(const Duration(seconds: 120)),
      )) {
        throw _configuration;
      }
      return PairingCandidate._(candidate);
    }
    throw _configuration;
  }

  LanInvitation confirm(LanEndpoint checked) {
    final proposed = workstation.endpoint;
    if (checked.ip != proposed.ip ||
        checked.port != proposed.port ||
        checked.serverId != proposed.serverId) {
      throw const LanException(LanFailure.identity);
    }
    _checkExpiry(expiresAt);
    return _invitation;
  }
}

enum Registration { provisional, activated, review }

/// Un único registro autenticado. El tipo impide serializar un acceso temporal.
final class PairingRecord {
  PairingRecord(this.station, this.device, this.registration) {
    if (!device._matches(station)) {
      throw const LanException(LanFailure.identity);
    }
  }

  final Workstation station;
  final DeviceCredential device;
  final Registration registration;

  Uint8List encode() => utf8.encode(
    jsonEncode({
      'version': station.version,
      if (device.certificate case final cert?) ...{
        'alias': cert.alias,
        'client_cert_der': _encodeDer(cert.der),
      },
      'ip': station.endpoint.ip,
      'port': station.endpoint.port,
      'ca_der': base64Url.encode(station.caDer),
      'server_id': station.serverId,
      'device_id': device.deviceId,
      'device_token': device.deviceToken,
      'expires_at': device.expiresAt.toIso8601String().replaceFirst(
        '.000Z',
        'Z',
      ),
      'registration': registration.name,
    }),
  );

  factory PairingRecord.decode(Uint8List bytes) {
    if (bytes.length > 8192) throw _configuration;
    try {
      final data = _jsonObject(utf8.decode(bytes));
      _fields(data, {
        'version',
        'ip',
        'port',
        'ca_der',
        'server_id',
        'device_id',
        'device_token',
        'expires_at',
        'registration',
        if (data['version'] == 2) ...{'alias', 'client_cert_der'},
      });
      if (data
          case {
            'version': int version,
            'ip': String ip,
            'port': int port,
            'ca_der': String der,
            'server_id': String pin,
            'registration': String state,
          }
          when version == 1 || version == 2) {
        final station = Workstation(
          LanEndpoint(ip, port, pin),
          base64Url.decode(der),
          version: version,
        );
        final registration = Registration.values
            .where((v) => v.name == state)
            .firstOrNull;
        if (registration == null) throw _configuration;
        return PairingRecord(
          station,
          DeviceCredential._(
            station,
            data,
            version == 2 ? _alias(data['alias']) : null,
            _expiry(data, check: version == 1),
          ),
          registration,
        );
      }
      throw _configuration;
    } on FormatException {
      throw _configuration;
    }
  }
}
