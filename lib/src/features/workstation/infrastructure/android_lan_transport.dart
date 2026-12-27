import 'dart:io';

import 'package:flutter/services.dart';

import 'lan_client.dart';

final class AndroidLanTransport implements StreamingLanTransport {
  static Stream<bool> get networkChanges {
    if (!Platform.isAndroid) return const Stream.empty();
    const events = EventChannel('dev.nicobrunaf.castlearq_mobile/network');
    return events.receiveBroadcastStream().cast<bool>();
  }

  static const _base = 'dev.nicobrunaf.castlearq_mobile';
  static const _channel = MethodChannel('$_base/lan');
  static const _stream = MethodChannel('$_base/lan_stream');
  static const _fragments = MethodChannel('$_base/lan_fragments');
  static const _controls = MethodChannel('$_base/pairing');
  static int _nextId = DateTime.now().microsecondsSinceEpoch;
  static int? _reader;
  int? _active, _ownReader;

  @override
  Future<void> cancel() async {
    if (_active != null) await _controls.invokeMethod<void>('cancel', _active);
  }

  @override
  Future<void> abortStream() async {
    if (_ownReader != null) {
      await _controls.invokeMethod<void>('abortStream', _ownReader);
    }
  }

  @override
  Future<Uint8List> exchange(LanRequest request) async {
    if (_active != null) throw const LanException(LanFailure.busy);
    final id = ++_nextId;
    _active = id;
    try {
      return await _invoke(_channel, id, request);
    } finally {
      _active = null;
    }
  }

  @override
  Future<void> stream(
    LanRequest request,
    void Function(Uint8List) receive,
  ) async {
    if (_reader != null) throw const LanException(LanFailure.busy);
    final id = ++_nextId;
    _reader = _ownReader = id;
    LanException? rejected;
    _fragments.setMethodCallHandler((call) async {
      if (_reader != id || call.method != 'bytes' || rejected != null) {
        return false;
      }
      if (call.arguments case [int owner, Uint8List bytes]
          when owner == id && bytes.isNotEmpty && bytes.length <= 8192) {
        try {
          receive(bytes);
          return true;
        } on LanException catch (e) {
          rejected = e;
        } catch (_) {
          rejected = const LanException(LanFailure.protocol);
        }
      }
      return false;
    });
    try {
      await _invoke(_stream, id, request);
      if (rejected != null) throw rejected!;
    } on LanException catch (e) {
      throw rejected ?? e;
    } finally {
      _fragments.setMethodCallHandler(null);
      _reader = _ownReader = null;
    }
  }

  Future<Uint8List> _invoke(
    MethodChannel channel,
    int id,
    LanRequest request,
  ) async {
    final station = request.workstation;
    try {
      final response = await channel.invokeMethod<Uint8List>('exchange', {
        'id': id,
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
    }
  }
}
