import 'dart:io';

import 'package:flutter/services.dart';

import 'lan_client.dart';

enum PairingFailure { unsupported, denied, camera, storage }

abstract interface class PairingPlatform {
  Future<String?> scan();
  Future<void> leave();
  Future<void> verifyRoot(Workstation station);
  Future<Enrollment> generate();
  Future<void> discard(String alias);
  Future<void> verifyClient(PairingRecord record);
  Future<PairingRecord?> read();
  Future<void> save(PairingRecord record);
  Future<void> delete();
}

final class AndroidPairingPlatform implements PairingPlatform {
  AndroidPairingPlatform({bool? isAndroid})
    : _isAndroid = isAndroid ?? Platform.isAndroid;

  final bool _isAndroid;
  static const _vault = MethodChannel(
    'dev.nicobrunaf.castlearq_mobile/credentials',
  );
  static const _controls = MethodChannel(
    'dev.nicobrunaf.castlearq_mobile/pairing',
  );

  @override
  Future<String?> scan() async {
    if (!_isAndroid) throw PairingFailure.unsupported;
    try {
      return await _controls.invokeMethod<String>('scan');
    } on PlatformException catch (e) {
      throw switch (e.code) {
        'denied' => PairingFailure.denied,
        'unsupported' => PairingFailure.unsupported,
        _ => PairingFailure.camera,
      };
    } on MissingPluginException {
      throw PairingFailure.unsupported;
    }
  }

  @override
  Future<void> leave() async {
    if (_isAndroid) await _controls.invokeMethod<void>('leave');
  }

  Future<T?> _call<T>(String method, [Object? payload]) async {
    if (!_isAndroid) throw PairingFailure.unsupported;
    try {
      return await _vault.invokeMethod<T>(method, payload);
    } on MissingPluginException {
      throw PairingFailure.unsupported;
    } on PlatformException catch (error) {
      if (error.code == 'unsupported') throw PairingFailure.unsupported;
      if (error.code == 'identity') {
        throw const LanException(LanFailure.identity);
      }
      throw PairingFailure.storage;
    }
  }

  @override
  Future<void> verifyRoot(Workstation station) => _call<void>('verifyRoot', {
    'serverId': station.serverId,
    'caDer': station.caDer,
  });

  @override
  Future<Enrollment> generate() async {
    final result = await _call<Object>('generate');
    if (result case {
      'alias': String alias,
      'csr': Uint8List csr,
      'spki': String spki,
    }) {
      return Enrollment(alias, csr, spki);
    }
    throw PairingFailure.storage;
  }

  @override
  Future<void> discard(String alias) => _call<void>('discard', alias);

  @override
  Future<void> verifyClient(PairingRecord record) =>
      _call<void>('verifyClient', {
        'serverId': record.station.serverId,
        'caDer': record.station.caDer,
        ...record.device.certificate!.arguments,
      });

  @override
  Future<PairingRecord?> read() async {
    final response = await _call<Uint8List>('read');
    if (response == null) return null;
    // El motor puede entregar una vista de solo lectura. Solo podemos
    // sobrescribir nuestra propia copia al terminar la decodificación.
    final bytes = Uint8List.fromList(response);
    try {
      return PairingRecord.decode(bytes);
    } on LanException catch (e) {
      if (e.failure == LanFailure.expired) rethrow;
      throw PairingFailure.storage;
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  @override
  Future<void> save(PairingRecord record) async {
    final bytes = record.encode();
    try {
      await _call<void>('save', bytes);
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  @override
  Future<void> delete() => _call<void>('delete');
}
