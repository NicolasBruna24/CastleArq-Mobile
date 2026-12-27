import 'dart:async';
import 'dart:math';

import '../../workstation/infrastructure/lan_client.dart';
import '../domain/inference_provider.dart';
import '../domain/message.dart';
import '../domain/remote_inference.dart';

final class _Attempt {
  final id = LanInference.newOperation();
  bool reading = true;
  Completer<void>? decision;
  bool complete = false;
  bool conflict = false;
  bool acceptedCancel = false;
  bool rejectedBudget = false;
}

/// Una instancia por controlador de vínculo. Solo conserva metadatos de sesión.
/// La pareja pendiente pertenece al consumidor hasta recibir TurnConfirmed.
final class RemoteInferenceProvider implements SessionInferenceProvider {
  RemoteInferenceProvider({
    required this.onRateLimit,
    required this.onInvalidAccess,
    required this.canStart,
  });
  final void Function(RemoteProblem) onInvalidAccess;
  final bool Function() canStart;
  final void Function(Duration) onRateLimit;
  final _events = StreamController<RemoteEvent>.broadcast();
  @override
  Stream<RemoteEvent> get events => _events.stream;
  @override
  bool get isSimulated => false;
  @override
  RemoteStage get stage => _stage;
  RemoteStage _stage = RemoteStage.unavailable;
  @override
  List<PublishedModel> get models => _models;
  List<PublishedModel> _models = const [];
  @override
  int get turnCount => _count;
  @override
  ModelLimits? get limits => _session?.limits;
  @override
  DateTime? get expiresAt => _session?.expires;

  LanInference? _api;
  LanSession? _session;
  LastOperation? _last;
  _Attempt? _turn;
  int _count = 0, _attempts = 0, _epoch = 0;
  bool _full = false, _control = false, _online = false;
  Timer? _idle, _expiry;
  bool _idleElapsed = false;
  bool _retiring = false;
  bool get hasPendingTurn => _turn != null;
  bool get holdsAccess =>
      _session != null ||
      _stage == RemoteStage.preparing ||
      _stage == RemoteStage.openingUnconfirmed;
  bool get busy =>
      _control ||
      _turn?.reading == true ||
      _stage == RemoteStage.discovering ||
      _stage == RemoteStage.preparing;

  void _set(RemoteStage stage) {
    _stage = stage;
    _events.add(RemoteStateChanged(stage));
  }

  void bind(LanClient client, LanAccess access, List<String> grants) {
    if (identical(access, _api?.access) &&
        _full == (grants.length == 9) &&
        grants.contains('models.read')) {
      _online = true;
      return;
    }
    invalidate();
    _online = true;
    if (client.workstation.version != 2) return _set(RemoteStage.incompatible);
    if (grants.isEmpty) return _set(RemoteStage.unauthorized);
    if (!grants.contains('models.read')) {
      return _set(RemoteStage.insufficientPermissions);
    }
    _api = LanInference(client, access);
    _full = grants.length == 9;
    _set(RemoteStage.idle);
  }

  void invalidate([RemoteProblem reason = RemoteProblem.accessReplaced]) {
    final lost = holdsAccess;
    _clear();
    _api = null;
    _online = false;
    _models = const [];
    if (lost) _events.add(SessionLost(reason));
    _set(
      reason == RemoteProblem.expired
          ? RemoteStage.expired
          : lost
          ? RemoteStage.lost
          : RemoteStage.unavailable,
    );
  }

  void _clear() {
    ++_epoch;
    _stopReader();
    _turn = null;
    _session = null;
    _retiring = false;
    _last = null;
    _control = false;
    _idle?.cancel();
    _expiry?.cancel();
    _count = _attempts = 0;
  }

  void _stopReader() {
    if (_turn?.reading == true) {
      _turn!.reading = false;
      unawaited(_api!.abort());
    }
  }

  void dispose() {
    invalidate();
    unawaited(_events.close());
  }

  void _ready({bool resetIdle = true}) {
    _turn = null;
    if (resetIdle) {
      _idle?.cancel();
      _idleElapsed = false;
      _idle = Timer(const Duration(seconds: 300), () {
        // El plazo de reposo anterior deja de regir si Core admitió el turno.
        _idleElapsed = true;
        if (_turn == null && !_retiring) _lost(RemoteProblem.expired);
      });
    } else if (_idleElapsed) {
      return _lost(RemoteProblem.expired);
    }
    _set(RemoteStage.ready);
  }

  void _lost(RemoteProblem problem) {
    _clear();
    _models = const [];
    _events.add(SessionLost(problem));
    _set(
      problem == RemoteProblem.expired ? RemoteStage.expired : RemoteStage.lost,
    );
  }

  RemoteProblem _failure(Object error) {
    final problem = switch (error) {
      LanHttpException(errorCode: 'CLEANUP_UNCONFIRMED') ||
      TurnError(uncertain: true) => RemoteProblem.cleanup,
      LanHttpException(errorCode: 'ADMISSION_DENIED') =>
        RemoteProblem.admissionDenied,
      LanHttpException(errorCode: 'CANCELLED') ||
      TurnError(cancelled: true) => RemoteProblem.cancelUnconfirmed,
      LanHttpException(errorCode: 'OFFER_STALE') => RemoteProblem.staleOffer,
      LanHttpException(status: 401 || 403) => RemoteProblem.authorization,
      LanHttpException(status: 404 || 503) => RemoteProblem.unavailable,
      LanHttpException(status: 409) ||
      LanException(failure: LanFailure.busy) => RemoteProblem.busy,
      LanHttpException(status: 422) => RemoteProblem.budget,
      LanHttpException(status: 429) ||
      LanException(
        failure: LanFailure.rateLimited,
      ) => RemoteProblem.rateLimited,
      LanHttpException(status: 504) ||
      LanException(failure: LanFailure.timeout) => RemoteProblem.timeout,
      LanException(failure: LanFailure.expired) => RemoteProblem.expired,
      LanException(failure: LanFailure.configuration) =>
        RemoteProblem.invalidInput,
      LanException(failure: LanFailure.identity || LanFailure.storage) =>
        RemoteProblem.identity,
      LanException(failure: LanFailure.disconnected) => RemoteProblem.network,
      TurnError() => RemoteProblem.execution,
      _ => RemoteProblem.protocol,
    };
    final retry = error is LanHttpException ? error.retryAfter : null;
    if (retry != null) onRateLimit(retry);
    _events.add(RemoteFailure(problem, retryAfter: retry));
    return problem;
  }

  bool _fatal(Object error, RemoteProblem problem) {
    if (problem == RemoteProblem.cleanup) {
      invalidate(problem);
      _set(RemoteStage.cleanupUnconfirmed);
    } else if (problem == RemoteProblem.identity ||
        problem == RemoteProblem.expired ||
        error is LanHttpException && error.status == 401) {
      invalidate(problem);
      if (problem == RemoteProblem.authorization) {
        _set(RemoteStage.unauthorized);
      }
      onInvalidAccess(problem);
    } else if (error is LanHttpException &&
        (error.status == 403 || error.status == 404)) {
      if (_session != null) _lost(problem);
      _models = const [];
      if (error.status == 403) {
        _set(
          problem == RemoteProblem.admissionDenied
              ? RemoteStage.unauthorized
              : RemoteStage.unauthorizedOrUnpublished,
        );
      }
      if (error.status == 404 && _stage == RemoteStage.discovering) {
        _set(RemoteStage.disabled);
      }
      if (_stage == RemoteStage.preparing) _set(RemoteStage.idle);
    } else {
      return false;
    }
    return true;
  }

  @override
  Future<void> discover() async {
    final api = _api;
    if (api == null || !_online || !canStart() || holdsAccess || busy) return;
    final epoch = ++_epoch;
    _models = const [];
    _set(RemoteStage.discovering);
    try {
      final offers = await api.discover();
      if (epoch != _epoch) return;
      _models = offers;
      _set(
        offers.isEmpty
            ? RemoteStage.empty
            : _full
            ? RemoteStage.available
            : RemoteStage.insufficientPermissions,
      );
    } catch (e) {
      if (epoch == _epoch && !_fatal(e, _failure(e))) {
        _set(RemoteStage.unavailable);
      }
    }
  }

  bool _margin(DateTime deadline, int seconds) =>
      deadline.difference(DateTime.now()) >= Duration(seconds: seconds);

  @override
  Future<void> open(PublishedModel model) async {
    final api = _api;
    if (api == null ||
        !_online ||
        !canStart() ||
        !_full ||
        holdsAccess ||
        busy ||
        !_models.contains(model)) {
      return;
    }
    if (!_margin(api.access.expiresAt, 90)) {
      _events.add(const RemoteFailure(RemoteProblem.budget));
      return;
    }
    final epoch = ++_epoch;
    _set(RemoteStage.preparing);
    try {
      final session = await api.open(model);
      if (epoch != _epoch) return;
      _session = session;
      _expiry = Timer(
        session.expires.difference(DateTime.now()),
        () => _lost(RemoteProblem.expired),
      );
      _ready();
    } catch (e) {
      if (epoch != _epoch) return;
      final problem = _failure(e);
      if (_fatal(e, problem)) return;
      if (problem == RemoteProblem.staleOffer) {
        _models = const [];
        _set(RemoteStage.idle);
      } else if (e is LanHttpException && e.status != 504 ||
          problem == RemoteProblem.rateLimited ||
          problem == RemoteProblem.busy) {
        _set(RemoteStage.available);
      } else {
        _set(RemoteStage.openingUnconfirmed);
      }
    }
  }

  @override
  Future<String> generateReply({
    required String prompt,
    required List<Message> history,
  }) => send(prompt);

  static const _incomplete = InferenceException(
    'Turno remoto sin respuesta confirmada.',
  );

  @override
  Future<String> send(String prompt, {int? maxTokens}) async {
    final api = _api;
    final session = _session;
    if (api == null ||
        session == null ||
        !_online ||
        !canStart() ||
        _stage != RemoteStage.ready ||
        busy) {
      throw _incomplete;
    }
    final limits = session.limits;
    if (_attempts >= 64 ||
        _count >= limits.maxTurns ||
        !_margin(session.expires, limits.operationSeconds) ||
        !_margin(api.access.expiresAt, limits.operationSeconds)) {
      _events.add(const RemoteFailure(RemoteProblem.budget));
      throw _incomplete;
    }
    final op = _turn = _Attempt();
    final epoch = _epoch;
    _set(RemoteStage.waiting);
    bool current() => epoch == _epoch && _turn == op && op.reading;
    try {
      final result = await api.turn(
        session,
        _count,
        op.id,
        prompt,
        maxTokens ?? min(32, limits.maxTokens),
        (event) {
          if (!current()) return;
          if (event is ProvisionalDelta && _stage == RemoteStage.waiting) {
            _set(RemoteStage.generating);
          }
          _events.add(event);
        },
      );
      // Un 202 concurrente veta la confirmación, incluso con el cuerpo completo.
      op.complete = true;
      if (op.decision != null) await op.decision!.future;
      if (!current()) throw _incomplete;
      _last = (id: op.id, status: 'committed');
      ++_attempts;
      _count = result.turnCount;
      _events.add(result);
      _ready();
      if (op.conflict) await reconcile();
      return result.text;
    } catch (e) {
      if (!current()) throw _incomplete;
      op.reading = false;
      final problem = _failure(e);
      if (_fatal(e, problem)) throw _incomplete;
      if (problem == RemoteProblem.invalidInput ||
          problem == RemoteProblem.rateLimited ||
          e is LanException && e.failure == LanFailure.busy) {
        _ready(resetIdle: false);
      } else {
        op.rejectedBudget = problem == RemoteProblem.budget;
        _set(RemoteStage.interrupted);
        if (!_control) await reconcile();
      }
      throw _incomplete;
    }
  }

  /// Un segundo intercambio. El lector puede completar mientras se espera el POST.
  @override
  Future<void> cancel() async {
    final op = _turn;
    if (op == null || _control || !_online) return;
    final epoch = _epoch;
    _control = true;
    final decision = op.decision = Completer<void>();
    _set(RemoteStage.requestingCancel);
    try {
      final done = await _api!.cancel(_session!.id, op.id);
      if (epoch != _epoch || op != _turn) return;
      _stopReader();
      op.acceptedCancel = true;
      if (done) return await _cancelled(op);
      _set(RemoteStage.cancelling);
    } catch (e) {
      if (epoch != _epoch || op != _turn) return;
      if (op.complete &&
          e is LanHttpException &&
          e.errorCode == 'OPERATION_CONFLICT') {
        op.conflict = true;
        return;
      }
      if (_fatal(e, _failure(e))) return;
      _events.add(const RemoteFailure(RemoteProblem.cancelUnconfirmed));
      _stopReader();
      _set(RemoteStage.interrupted);
      if (e is LanHttpException && e.status == 429) return;
    } finally {
      if (epoch == _epoch) _control = false;
      decision.complete();
    }
    await reconcile();
  }

  Future<void> _cancelled(_Attempt op) async {
    _events.add(CancellationConfirmed(op.id));
    _turn = null;
    await _retire(RemoteStage.cancelled);
  }

  @override
  Future<void> reconcile() async {
    final session = _session;
    if (session == null || !_online || busy) return;
    final epoch = _epoch;
    _control = true;
    _set(RemoteStage.reconciling);
    try {
      final state = await _api!.snapshot(session.id);
      if (epoch != _epoch) return;
      if (_retiring) return _set(RemoteStage.closeUnconfirmed);
      final op = _turn;
      final same = state.turns == _count;
      final last = state.last;
      if (state.expires == session.expires) {
        if (state.status == 'ready' &&
            same &&
            last == _last &&
            (op == null || (op.rejectedBudget && !op.acceptedCancel))) {
          return _ready(resetIdle: false);
        }
        if (op != null && last != null && last.id == op.id) {
          if (same && state.status == 'closed' && last.status == 'cancelled') {
            return await _cancelled(op);
          }
          if (same &&
              ((state.status == 'generating' && last.status == 'running') ||
                  (state.status == 'cancelling' && last.status == 'pending'))) {
            // Una consulta por acción. El consumidor puede consultar más tarde.
            return _set(
              last.status == 'pending'
                  ? RemoteStage.cancelling
                  : RemoteStage.interrupted,
            );
          }
          if (same &&
              !op.acceptedCancel &&
              last.status == 'failed' &&
              state.status == 'ready') {
            _last = last;
            ++_attempts;
            return _ready();
          }
          if (state.turns == _count + 1 && last.status == 'committed') {
            return await _retire(RemoteStage.lost, RemoteProblem.missingReply);
          }
        }
      }
      await _retire(RemoteStage.lost, RemoteProblem.inconsistent);
    } catch (e) {
      if (epoch != _epoch || _fatal(e, _failure(e))) return;
      if (e is LanException &&
          const {
            LanFailure.protocol,
            LanFailure.tooLarge,
          }.contains(e.failure)) {
        await _retire(RemoteStage.lost, RemoteProblem.inconsistent);
      } else {
        _set(RemoteStage.interrupted);
      }
    } finally {
      if (epoch == _epoch) _control = false;
    }
  }

  @override
  Future<void> close() async {
    if (_session == null || busy || !_online || _turn != null) return;
    await _retire(RemoteStage.closed);
  }

  Future<void> _retire(RemoteStage target, [RemoteProblem? loss]) async {
    final epoch = _epoch;
    final sid = _session!.id;
    _retiring = true;
    _turn = null;
    if (loss != null) _events.add(SessionLost(loss));
    _control = true;
    _set(RemoteStage.closing);
    try {
      await _api!.close(sid);
      if (epoch != _epoch) return;
      _clear();
      _set(target);
    } catch (e) {
      if (epoch != _epoch || _fatal(e, _failure(e))) return;
      // Un acuse perdido no acredita liberación. Consultar sin repetir DELETE.
      if (e is! LanHttpException || e.status != 429) {
        try {
          await _api!.snapshot(sid);
        } catch (check) {
          if (epoch != _epoch || _fatal(check, _failure(check))) return;
        }
      }
      if (epoch == _epoch) _set(RemoteStage.closeUnconfirmed);
    } finally {
      if (epoch == _epoch) _control = false;
    }
  }

  void offline() {
    _online = false;
    ++_epoch;
    _control = false;
    _stopReader();
    if (_session != null) {
      _set(RemoteStage.interrupted);
    } else if (holdsAccess) {
      _set(RemoteStage.openingUnconfirmed);
    } else {
      invalidate(RemoteProblem.network);
    }
  }

  Future<void> recover() async {
    _online = true;
    if (_stage == RemoteStage.interrupted ||
        _stage == RemoteStage.cancelling ||
        _stage == RemoteStage.closeUnconfirmed) {
      await reconcile();
    }
  }

  Future<void> suspend() async {
    if (_turn != null) {
      _stopReader();
      await cancel();
    }
    if (_stage == RemoteStage.ready) await close();
    if (busy) offline();
    _online = false;
  }
}
