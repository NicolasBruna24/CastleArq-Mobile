import 'package:flutter/services.dart';

import 'lan_client.dart';

final class AndroidLanTransport implements LanTransport {
  const AndroidLanTransport();

  static const _channel = MethodChannel('dev.nicobrunaf.castlearq_mobile/lan');

  @override
  Future<Uint8List> exchange(LanRequest request) async {
    final station = request.workstation;
    try {
      final response = await _channel.invokeMethod<Uint8List>('exchange', {
        'ip': station.endpoint.ip,
        'port': station.endpoint.port,
        'serverId': station.serverId,
        'caDer': station.caDer,
        'request': request.bytes,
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
    }
  }
}
