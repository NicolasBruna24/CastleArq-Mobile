import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../infrastructure/lan_client.dart';
import '../infrastructure/pairing_platform.dart';

enum PairingStage {
  loading,
  unsupported,
  idle,
  scanning,
  confirm,
  approval,
  saving,
  activating,
  provisional,
  linked,
  review,
  locked,
}

/// Un vínculo local. Nunca conecta durante el arranque ni reenvía invitaciones.
final class PairingController extends ChangeNotifier {
  PairingController(this._platform, this._transport);

  final PairingPlatform _platform;
  final CancellableLanTransport _transport;
  PairingStage _stage = PairingStage.loading;
  PairingStage get stage => _stage;
  String? _message;
  String? get message => _message;
  PairingCandidate? _candidate;
  String? _code;
  String? get comparisonCode => _code;
  Workstation? _station;
  LanEndpoint? get endpoint => (_candidate?.workstation ?? _station)?.endpoint;
  String? _deviceId;
  String? get deviceId => _deviceId;
  LanAccess? _access;
  bool get hasAccess => _access?.expiresAt.isAfter(DateTime.now()) ?? false;
  Timer? _invitationTimer, _credentialTimer, _accessTimer, _rateTimer;
  bool get limited => _rateTimer?.isActive ?? false;
  int _epoch = 0;
  bool _disposed = false;
  bool _current(int id) => !_disposed && id == _epoch;
  PairingStage _saved = PairingStage.idle;
  bool get linked => _saved == PairingStage.linked;
  bool get canCancel => const {
    PairingStage.scanning,
    PairingStage.confirm,
    PairingStage.approval,
    PairingStage.activating,
  }.contains(_stage);

  void _show(PairingStage next, [String? message]) {
    if (_disposed) return;
    _stage = next;
    _message = message;
    notifyListeners();
  }

  void _clearInvitation() {
    _candidate = null;
    _code = null;
    _invitationTimer?.cancel();
  }

  void _dropAccess() {
    _accessTimer?.cancel();
    _access = null;
  }

  void _forgetMemory() {
    _clearInvitation();
    _dropAccess();
    _credentialTimer?.cancel();
    _station = null;
    _deviceId = null;
    _saved = PairingStage.idle;
  }

  void _lock() {
    _forgetMemory();
    _show(
      PairingStage.locked,
      'No se pudo verificar el almacenamiento seguro. Desbloquea el teléfono y vuelve a intentarlo.',
    );
  }

  void _remember(PairingRecord record) {
    _station = record.station;
    _deviceId = record.device.deviceId;
    _saved = switch (record.registration) {
      Registration.provisional => PairingStage.provisional,
      Registration.activated => PairingStage.linked,
      Registration.review => PairingStage.review,
    };
    _credentialTimer?.cancel();
    _credentialTimer = Timer(
      record.device.expiresAt.difference(DateTime.now()),
      _expire,
    );
  }

  Future<void> restore() async {
    if (_disposed ||
        !{PairingStage.loading, PairingStage.locked}.contains(stage)) {
      return;
    }
    final id = ++_epoch;
    _show(PairingStage.loading);
    try {
      final record = await _platform.read();
      if (!_current(id)) return;
      if (record != null) _remember(record);
      _show(_saved);
    } catch (e) {
      if (!_current(id)) return;
      if (e == PairingFailure.unsupported) {
        _show(
          PairingStage.unsupported,
          'El emparejamiento requiere Android 10 o posterior.',
        );
      } else if (e is LanException && e.failure == LanFailure.expired) {
        await _expire();
      } else {
        _lock();
      }
    }
  }

  Future<void> scan() async {
    if (_disposed || stage != PairingStage.idle || limited) return;
    final id = ++_epoch;
    _show(PairingStage.scanning);
    try {
      final text = await _platform.scan();
      if (!_current(id)) return;
      if (text == null) return _show(PairingStage.idle);
      final candidate = PairingCandidate.scan(text);
      await _platform.verifyRoot(candidate.workstation);
      if (!_current(id)) return;
      _candidate = candidate;
      _invitationTimer = Timer(
        candidate.expiresAt.difference(DateTime.now()),
        () {
          if (_stage == PairingStage.confirm) {
            _clearInvitation();
            _show(PairingStage.idle, 'Invitación vencida. Solicita otro QR.');
          }
        },
      );
      _show(PairingStage.confirm);
    } catch (e) {
      if (!_current(id)) return;
      _clearInvitation();
      _show(PairingStage.idle, switch (e) {
        PairingFailure.denied =>
          'Permiso de cámara denegado. Puedes habilitarlo en Ajustes.',
        PairingFailure.camera => 'No se pudo abrir la cámara trasera.',
        LanException(failure: LanFailure.expired) =>
          'Invitación vencida. Solicita otro QR.',
        LanException(failure: LanFailure.identity) =>
          'La CA o su huella no son válidas.',
        _ => 'El QR no es una invitación válida de CastleArq Core.',
      });
    }
  }

  Future<void> confirm(LanEndpoint checked) async {
    if (_disposed || stage != PairingStage.confirm) return;
    final id = ++_epoch;
    final candidate = _candidate!;
    _invitationTimer?.cancel();
    try {
      final invitation = candidate.confirm(checked);
      _code = Random.secure().nextInt(100000000).toString().padLeft(8, '0');
      _show(PairingStage.approval);
      final device = await LanClient(
        invitation.workstation,
        _transport,
      ).pair(invitation, _code!);
      if (!_current(id)) return;
      _clearInvitation();
      final record = PairingRecord(
        invitation.workstation,
        device,
        Registration.provisional,
      );
      _show(PairingStage.saving);
      // Persistir antes de activar: una respuesta perdida puede ocultar un alta efectiva.
      await _platform.save(record);
      if (!_current(id)) return;
      _remember(record);
      await _activate(record, id);
    } catch (e) {
      if (!_current(id)) return;
      _clearInvitation();
      if (_stage == PairingStage.saving) return _lock();
      _networkFailure(
        e,
        invitationExpired: !candidate.expiresAt.isAfter(DateTime.now()),
      );
    }
  }

  Future<void> reconnect() async {
    if (_disposed ||
        limited ||
        !{PairingStage.provisional, PairingStage.linked}.contains(stage)) {
      return;
    }
    final id = ++_epoch;
    _dropAccess();
    _show(PairingStage.loading);
    try {
      final record = await _platform.read();
      if (!_current(id)) return;
      if (record == null ||
          record.device.deviceId != _deviceId ||
          record.station.serverId != _station?.serverId ||
          record.registration == Registration.review) {
        return _lock();
      }
      await _activate(record, id);
    } catch (e) {
      if (!_current(id)) return;
      if (e is LanException && e.failure == LanFailure.expired) {
        return _expire();
      }
      _lock();
    }
  }

  Future<void> _activate(PairingRecord record, int id) async {
    _show(PairingStage.activating);
    try {
      final access = await LanClient(
        record.station,
        _transport,
      ).connect(record.device);
      if (!_current(id)) return;
      if (record.registration != Registration.activated) {
        await _update(record, Registration.activated, id);
        if (!_current(id) || _stage == PairingStage.locked) return;
      }
      _access = access;
      _accessTimer = Timer(access.expiresAt.difference(DateTime.now()), () {
        _dropAccess();
        if (!_disposed) notifyListeners();
      });
      _show(PairingStage.linked);
    } catch (e) {
      if (!_current(id)) return;
      if (e is LanHttpException && e.status == 401) {
        await _update(record, Registration.review, id);
        if (_current(id) && stage != PairingStage.locked) _show(_saved);
      } else if (!record.device.expiresAt.isAfter(DateTime.now())) {
        await _expire();
      } else {
        _networkFailure(e);
      }
    }
  }

  Future<void> _update(PairingRecord record, Registration state, int id) async {
    _show(PairingStage.saving);
    final next = PairingRecord(record.station, record.device, state);
    try {
      await _platform.save(next);
      if (_current(id)) _remember(next);
    } catch (_) {
      if (_current(id)) _lock();
    }
  }

  void _networkFailure(Object e, {bool invitationExpired = false}) {
    if (e is LanHttpException && e.retryAfter != null) {
      _rateTimer = Timer(e.retryAfter!, () {
        if (!_disposed) _show(stage);
      });
    }
    final message = switch (e) {
      LanHttpException(status: 401) =>
        'Invitación rechazada o inválida. Solicita otro QR.',
      LanHttpException(status: 404) =>
        'Invitación no disponible o ya utilizada. Solicita otro QR.',
      LanHttpException(status: 429) =>
        'Demasiados intentos. Espera 60 segundos.',
      LanException(failure: LanFailure.identity) =>
        'No coincide la identidad de la workstation. Operación detenida.',
      LanException(failure: LanFailure.expired) when _station == null =>
        'Invitación vencida. Solicita otro QR.',
      _ when invitationExpired => 'Invitación vencida. Solicita otro QR.',
      _ when _station == null =>
        'No se confirmó el alta. Revisa la red y solicita otra invitación.',
      _ => 'No se confirmó la conexión. Se conserva la credencial. Revisa la red antes de reintentar.',
    };
    _show(_saved, message);
  }

  Future<void> _abort() async {
    try {
      await _transport.cancel();
    } catch (_) {
      // El resultado ya está invalidado y el socket tiene un plazo absoluto.
    }
  }

  void cancel() {
    if (!canCancel || _disposed) return;
    ++_epoch;
    _clearInvitation();
    unawaited(_abort());
    _show(_saved, 'Operación cancelada.');
  }

  Future<void> _expire() async {
    if (_disposed) return;
    unawaited(_abort());
    await _erase('Credencial vencida. Solicita una nueva invitación.');
  }

  /// La baja se confirma en la consola del propietario. Un 401 no la acredita.
  Future<void> unlink() async {
    if (_disposed ||
        !{
          PairingStage.review,
          PairingStage.locked,
          PairingStage.provisional,
          PairingStage.linked,
        }.contains(stage)) {
      return;
    }
    await _erase('Credencial eliminada de este teléfono.');
  }

  Future<void> _erase(String message) async {
    final id = ++_epoch;
    _forgetMemory();
    _show(PairingStage.saving);
    try {
      await _platform.delete();
      if (_current(id)) _show(PairingStage.idle, message);
    } catch (_) {
      if (_current(id)) _lock();
    }
  }

  void leave() {
    cancel();
    unawaited(_platform.leave().catchError((Object _) {}));
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_abort());
    _forgetMemory();
    _rateTimer?.cancel();
    super.dispose();
  }
}
