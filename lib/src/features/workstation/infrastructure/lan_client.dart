import 'dart:async';
import 'dart:math';
import 'dart:convert';
import 'dart:typed_data';

import '../../chat/domain/remote_inference.dart';

part 'lan_models.dart';
part 'lan_inference.dart';
part 'lan_sse.dart';
part 'lan_http.dart';
part 'pairing_record.dart';

/// Un intercambio TLS por llamada. El transporte posee y libera el socket.
abstract interface class LanTransport {
  Future<Uint8List> exchange(LanRequest request);
}

abstract interface class CancellableLanTransport implements LanTransport {
  Future<void> cancel();
}

abstract interface class StreamingLanTransport
    implements CancellableLanTransport {
  Future<void> stream(LanRequest request, void Function(Uint8List) receive);
  Future<void> abortStream();
}

enum LanFailure {
  configuration,
  storage,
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
  const LanHttpException._(
    this.status,
    this.errorCode,
    this.requestId,
    this.retryAfter,
  );

  final int status;
  final String errorCode;
  final String requestId;
  final Duration? retryAfter;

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
    String comparisonCode, {
    Enrollment? enrollment,
  }) async {
    if ((workstation.version == 2) != (enrollment != null)) {
      throw _configuration;
    }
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
          if (enrollment != null) 'csr_der': enrollment._csr,
        },
      ),
    );
    _fields(data, {
      'server_id',
      'device_id',
      'device_token',
      'expires_at',
      if (enrollment != null) 'client_cert_der',
    });
    _identity(data);
    return DeviceCredential._(
      workstation,
      data,
      enrollment?.alias,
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
      _identity(data);
      final expiry = _expiry(data);
      var localExpiry = expiry;
      if (workstation.version == 2) {
        final limit = DateTime.now().add(const Duration(seconds: 900));
        if (expiry.isAfter(device.expiresAt) ||
            expiry.isAfter(limit.add(const Duration(seconds: 5)))) {
          throw _protocol;
        }
        if (expiry.isAfter(limit)) localExpiry = limit;
      }
      return LanAccess._(
        device,
        _token(data['access_token']),
        localExpiry,
        expiry,
      );
    } finally {
      _connecting = false;
    }
  }

  Future<LanStatus> status(LanAccess access) async {
    final data = await _authenticated(_Route.status, access);
    _fields(data, {'server_id', 'api_version', 'status'});
    if (data['api_version'] is! int ||
        data['api_version'] != workstation.version ||
        data['status'] != 'ready') {
      throw _protocol;
    }
    return LanStatus._(_identity(data), workstation.version);
  }

  Future<LanCapabilities> capabilities(LanAccess access) async {
    final data = await _authenticated(_Route.capabilities, access);
    _fields(data, {'capabilities', 'limits', 'expires_at'});
    final grants = _permissions(data['capabilities'], workstation.version);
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
        (workstation.version == 2 && (quota != 30 || parallel != 2)) ||
        expires != access._serverExpiry) {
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
    if (!credential._matches(workstation)) {
      throw const LanException(LanFailure.identity);
    }
    return _send(
      LanRequest._(
        workstation,
        route,
        credential.expiresAt,
        bearer: credential._secret,
        certificate: credential.certificate,
      ),
    );
  }

  Future<_Json> _send(LanRequest request) async {
    _checkExpiry(request.expiresAt);
    try {
      final bytes = await _transport.exchange(request).timeout(request.timeout);
      return _response(request._route, bytes, workstation.version);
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
