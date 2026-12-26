import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

part 'lan_models.dart';
part 'lan_http.dart';
part 'pairing_record.dart';

/// Un intercambio TLS por llamada. El transporte posee y libera el socket.
abstract interface class LanTransport {
  Future<Uint8List> exchange(LanRequest request);
}

abstract interface class CancellableLanTransport implements LanTransport {
  Future<void> cancel();
}

enum LanFailure {
  configuration,
  identity,
  expired,
  unsupported,
  disconnected,
  timeout,
  protocol,
  tooLarge,
  busy,
  rateLimited,
}

final class LanException implements Exception {
  const LanException(this.failure);
  final LanFailure failure;

  @override
  String toString() => 'LanException(${failure.name})';
}

final class LanHttpException implements Exception {
  const LanHttpException._(this.status, this.errorCode, this.requestId);

  final int status;
  final String errorCode;
  final String requestId;
  Duration? get retryAfter =>
      status == 429 ? const Duration(seconds: 60) : null;

  @override
  String toString() => 'LanHttpException($status, $errorCode)';
}

/// No conserva credenciales, reintenta ni decide cuándo activar un alta.
final class LanClient {
  LanClient(this.workstation, this._transport);

  final Workstation workstation;
  final LanTransport _transport;
  bool _connecting = false;

  Future<DeviceCredential> pair(
    LanInvitation invitation,
    String comparisonCode,
  ) async {
    if (invitation.workstation != workstation ||
        !RegExp(r'^[0-9]{8}$').hasMatch(comparisonCode)) {
      throw const LanException(LanFailure.configuration);
    }
    final data = await _send(
      LanRequest._(
        workstation,
        _Route.pairings,
        invitation.expiresAt,
        body: {
          'invitation': invitation._secret,
          'comparison_code': comparisonCode,
        },
      ),
    );
    _fields(data, {'server_id', 'device_id', 'device_token', 'expires_at'});
    return DeviceCredential._(
      _identity(data),
      _device(data),
      _token(data['device_token']),
      _expiry(data),
    );
  }

  Future<LanAccess> connect(DeviceCredential device) async {
    if (_connecting) throw const LanException(LanFailure.busy);
    _connecting = true;
    try {
      final data = await _authenticated(_Route.connections, device);
      _fields(data, {'server_id', 'device_id', 'access_token', 'expires_at'});
      if (_device(data) != device.deviceId) {
        throw const LanException(LanFailure.identity);
      }
      return LanAccess._(
        _identity(data),
        device.deviceId,
        _token(data['access_token']),
        _expiry(data),
      );
    } finally {
      _connecting = false;
    }
  }

  Future<LanStatus> status(LanAccess access) async {
    final data = await _authenticated(_Route.status, access);
    _fields(data, {'server_id', 'api_version', 'status'});
    if (data['api_version'] is! int ||
        data['api_version'] != 1 ||
        data['status'] != 'ready') {
      throw _protocol;
    }
    return LanStatus._(_identity(data));
  }

  Future<LanCapabilities> capabilities(LanAccess access) async {
    final data = await _authenticated(_Route.capabilities, access);
    _fields(data, {'capabilities', 'limits', 'expires_at'});
    final grants = switch (data['capabilities']) {
      ['capabilities.read'] => const ['capabilities.read'],
      ['capabilities.read', 'status.read'] => const [
        'capabilities.read',
        'status.read',
      ],
      _ => throw _protocol,
    };
    final limits = data['limits'];
    if (limits is! _Json) throw _protocol;
    _fields(limits, {'requests_per_minute', 'in_flight'});
    final quota = limits['requests_per_minute'];
    final parallel = limits['in_flight'];
    final expires = _expiry(data);
    if (quota is! int ||
        quota <= 0 ||
        parallel is! int ||
        parallel <= 0 ||
        expires != access.expiresAt) {
      throw _protocol;
    }
    return LanCapabilities._(grants, quota, parallel, expires);
  }

  String _identity(_Json data) {
    if (data['server_id'] != workstation.serverId) {
      throw const LanException(LanFailure.identity);
    }
    return workstation.serverId;
  }

  Future<_Json> _authenticated(_Route route, _Credential credential) {
    if (credential.serverId != workstation.serverId) {
      throw const LanException(LanFailure.identity);
    }
    return _send(
      LanRequest._(
        workstation,
        route,
        credential.expiresAt,
        bearer: credential._secret,
      ),
    );
  }

  Future<_Json> _send(LanRequest request) async {
    _checkExpiry(request.expiresAt);
    try {
      final bytes = await _transport.exchange(request).timeout(request.timeout);
      return _response(request._route, bytes);
    } on LanException {
      rethrow;
    } on LanHttpException {
      rethrow;
    } on TimeoutException {
      throw const LanException(LanFailure.timeout);
    } on Exception {
      // Nunca propagar mensajes del canal, cuerpo, cabeceras ni tokens.
      throw const LanException(LanFailure.disconnected);
    }
  }
}
