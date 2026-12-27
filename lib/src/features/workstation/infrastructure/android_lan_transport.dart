import 'dart:io';

import 'package:flutter/services.dart';

import 'lan_client.dart';

final class AndroidLanTransport implements CancellableLanTransport {
  static Stream<bool> get networkChanges {
    if (!Platform.isAndroid) return const Stream.empty();
    const events = EventChannel('dev.nicobrunaf.castlearq_mobile/network');
    return events.receiveBroadcastStream().cast<bool>();
  }

  static int _nextId = DateTime.now().microsecondsSinceEpoch;
  int? _active;

  @override
  Future<void> cancel() async {
    final id = _active;
    if (id == null) return;
    const controls = MethodChannel('dev.nicobrunaf.castlearq_mobile/pairing');
    await controls.invokeMethod<void>('cancel', id);
  }

  static const _channel = MethodChannel('dev.nicobrunaf.castlearq_mobile/lan');

  @override
  Future<Uint8List> exchange(LanRequest request) async {
    final station = request.workstation;
    if (_active != null) throw const LanException(LanFailure.busy);
    _active = ++_nextId;
    try {
      final response = await _channel.invokeMethod<Uint8List>('exchange', {
        'id': _active,
        'ip': station.endpoint.ip,
        'port': station.endpoint.port,
        'serverId': station.serverId,
        'caDer': station.caDer,
        'request': request.bytes,
        if (request.certificate case final cert?) ...cert.arguments,
        'expiresAt': request.expiresAt.millisecondsSinceEpoch,
        'deadline': DateTime.now().add(request.timeout).millisecondsSinceEpoch,
        'approval': request.awaitsApproval,
      });
      if (response == null) throw const LanException(LanFailure.disconnected);
      return response;
    } on MissingPluginException {
      throw const LanException(LanFailure.unsupported);
    } on PlatformException catch (error) {
      throw LanException(
        LanFailure.values.firstWhere(
          (failure) => failure.name == error.code,
          orElse: () => LanFailure.disconnected,
        ),
      );
    } finally {
      _active = null;
    }
  }
}
