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
final class LanBudget implements LanTransport {
  LanBudget(this.transport);

  final CancellableLanTransport transport;
  final _clock = Stopwatch()..start();
  final _starts = Queue<Duration>();
  int limit = 30;

  @override
  Future<Uint8List> exchange(LanRequest request) {
    final now = _clock.elapsed;
    while (_starts.isNotEmpty &&
        now - _starts.first >= const Duration(minutes: 1)) {
      _starts.removeFirst();
    }
    if (_starts.length >= limit || _starts.length >= 30) {
      throw const LanException(LanFailure.rateLimited);
    }
    _starts.addLast(now);
    return transport.exchange(request);
  }
}
