import 'dart:collection';
import 'dart:typed_data';

import '../infrastructure/lan_client.dart';

/// Evidencia de un ciclo de lecturas sobre el mismo acceso. Un 403 solo
/// deniega su propia lectura. Los demás fallos invalidan el ciclo completo.
final class Availability {
  Availability(this.statusAllowed, this.capabilities)
    : checkedAt = DateTime.now();

  final bool statusAllowed;
  final LanCapabilities? capabilities;
  final DateTime checkedAt;
  bool get complete => statusAllowed && capabilities != null;

  static Future<Availability> check(
    LanClient client,
    LanAccess access,
    bool Function() active,
  ) async {
    var statusAllowed = false;
    try {
      await client.status(access);
      statusAllowed = true;
    } on LanHttpException catch (e) {
      if (e.status != 403) rethrow;
    }
    if (!active()) throw const LanException(LanFailure.disconnected);
    LanCapabilities? capabilities;
    try {
      capabilities = await client.capabilities(access);
    } on LanHttpException catch (e) {
      if (e.status != 403) rethrow;
    }
    if (capabilities != null &&
        capabilities.capabilities.contains('status.read') != statusAllowed) {
      throw const LanException(LanFailure.protocol);
    }
    return Availability(statusAllowed, capabilities);
  }
}

/// Límite de inicios por IP de Core. Incluye altas, fallos y lecturas
/// denegadas. El servidor sigue siendo la autoridad para el resto de la red.
final class LanBudget implements StreamingLanTransport {
  LanBudget(this.transport);

  final CancellableLanTransport transport;
  final _clock = Stopwatch()..start();
  final _starts = Queue<Duration>();
  int limit = 30;

  final _opens = Queue<Duration>();
  final _turns = Queue<Duration>();
  Duration _resumeAt = Duration.zero;

  void pause(Duration delay) {
    final until = _clock.elapsed + delay;
    if (until > _resumeAt) _resumeAt = until;
  }

  void _charge(LanRequest request) {
    final now = _clock.elapsed;
    if (now < _resumeAt) throw const LanException(LanFailure.rateLimited);
    final jobs = request.opensSession
        ? _opens
        : request.generates
        ? _turns
        : null;
    if (jobs != null) {
      while (jobs.isNotEmpty &&
          now - jobs.first >= const Duration(minutes: 1)) {
        jobs.removeFirst();
      }
      if (jobs.length >= (request.opensSession ? 2 : 6)) {
        throw const LanException(LanFailure.rateLimited);
      }
    }
    _start(request.control ? 30 : limit);
    jobs?.addLast(now);
  }

  void _start(int limit) {
    final now = _clock.elapsed;
    while (_starts.isNotEmpty &&
        now - _starts.first >= const Duration(minutes: 1)) {
      _starts.removeFirst();
    }
    if (_starts.length >= limit || _starts.length >= 30) {
      throw const LanException(LanFailure.rateLimited);
    }
    _starts.addLast(now);
  }

  @override
  Future<Uint8List> exchange(LanRequest request) {
    _charge(request);
    return transport.exchange(request);
  }

  @override
  Future<void> cancel() => transport.cancel();

  @override
  Future<void> stream(LanRequest request, void Function(Uint8List) receive) {
    final reader = transport;
    if (reader is! StreamingLanTransport) {
      throw const LanException(LanFailure.unsupported);
    }
    _charge(request);
    return reader.stream(request, receive);
  }

  @override
  Future<void> abortStream() async {
    final reader = transport;
    if (reader is StreamingLanTransport) await reader.abortStream();
  }
}
