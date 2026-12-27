import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../chat/application/remote_inference_provider.dart';
import '../../chat/domain/remote_inference.dart';
import '../infrastructure/lan_client.dart';
import '../infrastructure/pairing_platform.dart';
import 'availability.dart';

enum PairingStage {
  loading,
  unsupported,
  idle,
  scanning,
  confirm,
  generating,
  approval,
  saving,
  activating,
  connecting,
  connected,
  restricted,
  throttled,
  unavailable,
  identityError,
  unlinking,
  provisional,
  linked,
  review,
  locked,
  expired,
}

/// Un solo flujo de vinculación y conexión. La etapa y las lecturas se
/// publican juntas. Una credencial guardada nunca acredita disponibilidad.
final class PairingController extends ChangeNotifier {
  PairingController(this._platform, CancellableLanTransport transport)
    : _budget = LanBudget(transport);

  final PairingPlatform _platform;
  final LanBudget _budget;
  late final remote = RemoteInferenceProvider(
    onRateLimit: _budget.pause,
    canStart: () => _foreground && _verified && hasAccess,
    onInvalidAccess: (reason) {
      if (_disposed) return;
      ++_epoch;
      _accessTimer?.cancel();
      _access = null;
      if (reason == RemoteProblem.identity) {
        _networkFailure(const LanException(LanFailure.identity));
      } else {
        _show(_saved, 'Acceso no válido. Vuelve a comprobar el vínculo.');
      }
    },
  );
  Future<void>? _backgroundCleanup;

  /// Acción deliberada. Un acceso nuevo invalida incluso una sesión en reposo.
  Future<void> replaceAccess() async {
    if (!canReconnect || remote.busy) return;
    _dropAccess();
    await reconnect();
  }

  Availability? _availability;
  Availability? get availability => _availability;
  bool _foreground = true;
  bool _renewed = false;
  Timer? _recovery;
  bool get canReconnect =>
      _foreground &&
      !limited &&
      _deviceId != null &&
      {
        if (_station?.version == 2) PairingStage.review,
        PairingStage.linked,
        PairingStage.provisional,
        PairingStage.connected,
        PairingStage.restricted,
        PairingStage.unavailable,
        PairingStage.identityError,
      }.contains(stage);
  bool get canUnlink =>
      stage == PairingStage.locked ||
      (_deviceId != null &&
          !canCancel &&
          !{
            PairingStage.loading,
            PairingStage.saving,
            PairingStage.unlinking,
          }.contains(stage));
  bool get _verified =>
      stage == PairingStage.connected || stage == PairingStage.restricted;

  PairingStage _stage = PairingStage.loading;
  PairingStage get stage => _stage;
  String? _message;
  String? get message => _message;
  PairingCandidate? _candidate;
  int? get version => (_candidate?.workstation ?? _station)?.version;
  String? _spki;
  String? get spki => _spki;
  String? _alias;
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
    PairingStage.generating,
    PairingStage.approval,
    PairingStage.activating,
    PairingStage.connecting,
  }.contains(_stage);

  void _show(PairingStage next, [String? message]) {
    if (_disposed) return;
    _stage = next;
    if (!_verified) _availability = null;
    _message = message;
    notifyListeners();
  }

  void _clearInvitation() {
    _candidate = null;
    _code = null;
    _spki = null;
    _invitationTimer?.cancel();
  }

  void _dropAccess([RemoteProblem reason = RemoteProblem.accessReplaced]) {
    remote.invalidate(reason);
    _accessTimer?.cancel();
    _access = null;
  }

  void _forgetMemory() {
    _clearInvitation();
    _dropAccess();
    _credentialTimer?.cancel();
    _recovery?.cancel();
    _availability = null;
    _budget.limit = 30;
    _station = null;
    _deviceId = null;
    _alias = null;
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
    _alias = record.device.certificate?.alias;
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

  Future<void> start() => restore(connect: true);

  Future<void> restore({bool connect = false}) async {
    if (_disposed ||
        (stage == PairingStage.loading && _epoch != 0) ||
        !{PairingStage.loading, PairingStage.locked}.contains(stage)) {
      return;
    }
    final id = ++_epoch;
    _show(PairingStage.loading);
    try {
      final record = await _platform.read();
      if (!_current(id)) return;
      if (record != null) {
        _remember(record);
        if (!record.device.expiresAt.isAfter(DateTime.now())) {
          return await _expire();
        }
        if (record.device.certificate != null) {
          await _platform.verifyClient(record);
          if (!_current(id)) return;
        }
        if (connect && _foreground && linked && !limited) {
          await _connect(record, id);
          return;
        }
      }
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
      } else if (e is LanException && e.failure == LanFailure.identity) {
        _networkFailure(e);
      } else {
        _lock();
      }
    }
  }

  Future<void> scan() async {
    if (_disposed ||
        !_foreground ||
        limited ||
        _station != null ||
        !{PairingStage.idle, PairingStage.identityError}.contains(stage)) {
      return;
    }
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
      final identity = e is LanException && e.failure == LanFailure.identity;
      _show(
        identity ? PairingStage.identityError : PairingStage.idle,
        switch (e) {
          PairingFailure.denied =>
            'Permiso de cámara denegado. Puedes habilitarlo en Ajustes.',
          PairingFailure.camera => 'No se pudo abrir la cámara trasera.',
          LanException(failure: LanFailure.expired) =>
            'Invitación vencida. Solicita otro QR.',
          LanException(failure: LanFailure.identity) =>
            'La CA o su huella no son válidas.',
          _ => 'El QR no es una invitación válida de CastleArq Core.',
        },
      );
    }
  }

  Future<void> confirm(LanEndpoint checked) async {
    if (_disposed || !_foreground || stage != PairingStage.confirm) return;
    final id = ++_epoch;
    final candidate = _candidate!;
    _invitationTimer?.cancel();
    Enrollment? enrollment;
    var saved = false;
    try {
      final invitation = candidate.confirm(checked);
      if (invitation.workstation.version == 2) {
        _show(PairingStage.generating);
        enrollment = await _platform.generate();
        if (!_current(id)) return;
        _spki = enrollment.spki;
      }
      _code = Random.secure().nextInt(100000000).toString().padLeft(8, '0');
      _show(PairingStage.approval);
      final device = await LanClient(
        invitation.workstation,
        _budget,
      ).pair(invitation, _code!, enrollment: enrollment);
      if (!_current(id)) return;
      final record = PairingRecord(
        invitation.workstation,
        device,
        Registration.provisional,
      );
      if (device.certificate != null) {
        final issued = device.expiresAt.subtract(const Duration(days: 30));
        final delay = issued.difference(DateTime.now());
        // Desfase pequeño observado en 04. Nunca aceptar una hoja antes de su inicio.
        if (delay > Duration.zero && delay <= const Duration(seconds: 5)) {
          await Future<void>.delayed(delay);
          if (!_current(id)) return;
        }
        await _platform.verifyClient(record);
        if (!_current(id)) return;
        if (!DateTime.now().isBefore(issued.add(const Duration(seconds: 60)))) {
          throw const LanException(LanFailure.timeout);
        }
      }
      _clearInvitation();
      _show(PairingStage.saving);
      // Persistir antes de activar: una respuesta perdida puede ocultar un alta efectiva.
      await _platform.save(record);
      saved = true;
      if (!_current(id)) return;
      _remember(record);
      if (!_foreground) return _show(_saved);
      _renewed = false;
      await _connect(record, id);
    } catch (e) {
      if (!_current(id)) return;
      _clearInvitation();
      if (_stage == PairingStage.saving || e == PairingFailure.storage) {
        return _lock();
      }
      _networkFailure(
        e,
        invitationExpired: !candidate.expiresAt.isAfter(DateTime.now()),
      );
    } finally {
      if (!saved && enrollment != null) {
        try {
          await _platform.discard(enrollment.alias);
        } catch (_) {
          // El siguiente arranque sin registro también recoge claves huérfanas.
          if (_current(id)) _lock();
        }
      }
    }
  }

  Future<void> reconnect() => _revalidate(renewal: false);

  Future<void> _revalidate({required bool renewal}) async {
    if (_disposed || !canReconnect || remote.busy) return;
    _recovery?.cancel();
    if (!renewal) _renewed = false;
    final id = ++_epoch;
    _show(PairingStage.connecting);
    try {
      final record = await _platform.read();
      if (!_current(id)) return;
      if (record == null ||
          record.device.deviceId != _deviceId ||
          record.station.serverId != _station?.serverId ||
          record.station.endpoint.ip != _station?.endpoint.ip ||
          record.station.endpoint.port != _station?.endpoint.port ||
          record.station.version != _station?.version ||
          record.device.certificate?.alias != _alias ||
          (record.registration == Registration.review &&
              record.station.version != 2)) {
        return _lock();
      }
      if (!record.device.expiresAt.isAfter(DateTime.now())) {
        return await _expire();
      }
      if (record.device.certificate != null) {
        await _platform.verifyClient(record);
        if (!_current(id)) return;
      }
      await remote.recover();
      if (!_current(id)) return;
      if (remote.stage == RemoteStage.interrupted ||
          remote.stage == RemoteStage.cancelling) {
        _show(PairingStage.unavailable, 'Sesión pendiente de conciliación.');
        return;
      }
      await _connect(record, id);
    } catch (e) {
      if (!_current(id)) return;
      if (e is LanException && e.failure == LanFailure.identity) {
        _dropAccess();
        return _networkFailure(e);
      }
      if (e is LanException && e.failure == LanFailure.expired) {
        return _expire();
      }
      _lock();
    }
  }

  Future<void> _connect(PairingRecord record, int id) async {
    final client = LanClient(record.station, _budget);
    var refreshed = false;
    var provisional = record.registration != Registration.activated;
    var authenticating = false;
    _accessTimer?.cancel();
    while (_current(id) && _foreground) {
      try {
        if (!hasAccess) {
          _dropAccess();
          _show(
            provisional ? PairingStage.activating : PairingStage.connecting,
          );
          authenticating = true;
          final access = await client.connect(record.device);
          if (!_current(id)) return;
          authenticating = false;
          if (provisional) {
            await _update(record, Registration.activated, id);
            if (!_current(id) || stage == PairingStage.locked) return;
            provisional = false;
            if (!_foreground) return _show(_saved);
          }
          _access = access;
        }
        final access = _access!;
        _show(PairingStage.connecting);
        final check = await Availability.check(
          client,
          access,
          () => _current(id),
        );
        if (!_current(id)) return;
        if (!hasAccess) throw const LanException(LanFailure.expired);
        _availability = check;
        final grants = check.capabilities;
        if (grants != null) {
          // Con models.read Core reserva cuatro plazas para control de sesión.
          _budget.limit = grants.capabilities.contains('models.read')
              ? 26
              : grants.requestsPerMinute;
        }
        remote.bind(client, access, grants?.capabilities ?? const []);
        _accessTimer = Timer(
          access.expiresAt.difference(DateTime.now()),
          _accessExpired,
        );
        _show(
          check.complete ? PairingStage.connected : PairingStage.restricted,
        );
        return;
      } catch (e) {
        if (!_current(id)) return;
        _dropAccess();
        if (!record.device.expiresAt.isAfter(DateTime.now())) {
          return await _expire();
        }
        if (e is LanException && e.failure == LanFailure.storage) {
          return _lock();
        }
        final unauthorized = e is LanHttpException && e.status == 401;
        final expired = e is LanException && e.failure == LanFailure.expired;
        if (!authenticating && (unauthorized || expired) && !refreshed) {
          // Solo una renovación tras un GET. Las dos lecturas deben usar
          // el nuevo acceso, incluso si la primera ya había respondido.
          refreshed = true;
          continue;
        }
        if (unauthorized) {
          await _update(record, Registration.review, id);
          if (_current(id) && stage != PairingStage.locked) _show(_saved);
        } else {
          _networkFailure(e);
        }
        return;
      }
    }
  }

  void _accessExpired() {
    if (_disposed) return;
    final renew =
        stage == PairingStage.connected &&
        !_renewed &&
        _foreground &&
        !remote.holdsAccess;
    _dropAccess(RemoteProblem.expired);
    if (!_verified) return;
    _show(_saved, 'El acceso temporal venció. Vuelve a comprobar la conexión.');
    // A lo sumo una renovación por actividad del usuario, nunca sondeo.
    if (renew) {
      _renewed = true;
      unawaited(_revalidate(renewal: true));
    }
  }

  void suspend() {
    if (_disposed || !_foreground) return;
    _foreground = false;
    if (remote.stage == RemoteStage.preparing ||
        remote.stage == RemoteStage.discovering) {
      unawaited(_abort());
    }
    _backgroundCleanup = remote.suspend();
    _recovery?.cancel();
    if (canCancel) cancel();
    if (_verified) _show(_saved);
  }

  Future<void> resume() async {
    if (_disposed || _foreground) return;
    await _backgroundCleanup;
    if (_disposed) return;
    _foreground = true;
    if (stage == PairingStage.linked || stage == PairingStage.unavailable) {
      await reconnect();
    }
  }

  void networkChanged(bool available) {
    if (_disposed || !_foreground) return;
    _recovery?.cancel();
    if (!available) {
      if (stage == PairingStage.approval || stage == PairingStage.generating) {
        cancel();
        return;
      }
      if (!_verified &&
          stage != PairingStage.connecting &&
          stage != PairingStage.activating) {
        return;
      }
      ++_epoch;
      if (remote.holdsAccess) {
        remote.offline();
      } else {
        _dropAccess();
      }
      unawaited(_abort());
      _show(
        PairingStage.unavailable,
        'Se perdió la red local. Comprueba el Wi-Fi.',
      );
    } else if (stage == PairingStage.unavailable && !limited) {
      // Una transición de red puede producir varias notificaciones.
      _recovery = Timer(const Duration(milliseconds: 600), () {
        if (stage == PairingStage.unavailable) unawaited(reconnect());
      });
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
    final retry = e is LanHttpException
        ? e.retryAfter
        : e is LanException && e.failure == LanFailure.rateLimited
        ? const Duration(minutes: 1)
        : null;
    if (retry != null) {
      _rateTimer?.cancel();
      _rateTimer = Timer(retry, () {
        if (_disposed) return;
        if (stage == PairingStage.throttled) {
          _show(_saved, 'Ya puedes reintentar la conexión.');
        } else if (stage == PairingStage.idle) {
          _show(stage);
        } else {
          notifyListeners();
        }
      });
    }
    final message = switch (e) {
      LanHttpException(status: 401) =>
        'Invitación rechazada o inválida. Solicita otro QR.',
      LanHttpException(status: 404) =>
        'Invitación no disponible o ya utilizada. Solicita otro QR.',
      LanHttpException(status: 429) ||
      LanException(
        failure: LanFailure.rateLimited,
      ) => 'Demasiados intentos. Espera ${retry!.inSeconds} segundos.',
      LanException(failure: LanFailure.identity) => 'No se pudo verificar la identidad TLS. Comprueba la huella y los relojes. Si se perdió la clave o cambió la CA, revisa la baja en Core y vincula con un QR nuevo.',
      LanException(failure: LanFailure.expired) when _station == null =>
        'Invitación vencida. Solicita otro QR.',
      _ when invitationExpired => 'Invitación vencida. Solicita otro QR.',
      _ when _station == null =>
        'No se confirmó el alta. Revisa la red y solicita otra invitación.',
      _ => 'No se confirmó la conexión. Se conserva la credencial. Revisa la red antes de reintentar.',
    };
    final identity = e is LanException && e.failure == LanFailure.identity;
    _show(
      identity
          ? PairingStage.identityError
          : retry != null && _station != null
          ? PairingStage.throttled
          : _station != null
          ? PairingStage.unavailable
          : _saved,
      message,
    );
  }

  Future<void> _abort() async {
    try {
      await _budget.transport.cancel();
    } catch (_) {
      // El resultado ya está invalidado y el socket tiene un plazo absoluto.
    }
  }

  void cancel() {
    if (!canCancel || _disposed) return;
    ++_epoch;
    _dropAccess();
    _clearInvitation();
    unawaited(_abort());
    _show(_saved, 'Operación cancelada.');
  }

  Future<void> _expire() async {
    if (_disposed) return;
    unawaited(_abort());
    if (_station?.version == 2) {
      ++_epoch;
      _dropAccess();
      _credentialTimer?.cancel();
      _saved = PairingStage.expired;
      return _show(_saved);
    }
    await _erase('Credencial vencida. Solicita una nueva invitación.');
  }

  /// La baja se confirma en la consola del propietario. Un 401 no la acredita.
  Future<void> unlink() async {
    if (_disposed || !canUnlink) return;
    await _erase('Credencial eliminada de este teléfono.');
  }

  Future<void> _erase(String message) async {
    final id = ++_epoch;
    _forgetMemory();
    _show(PairingStage.unlinking);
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
    remote.dispose();
    _rateTimer?.cancel();
    super.dispose();
  }
}
