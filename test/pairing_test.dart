import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform, Process;
import 'dart:math';

import 'package:castlearq_mobile/src/features/chat/infrastructure/mock_inference_provider.dart';
import 'package:castlearq_mobile/src/features/chat/domain/inference_provider.dart';
import 'package:castlearq_mobile/src/features/chat/domain/remote_inference.dart';
import 'package:castlearq_mobile/src/features/workstation/infrastructure/android_lan_transport.dart';
import 'package:castlearq_mobile/src/features/home/home_screen.dart';
import 'package:castlearq_mobile/src/features/chat/presentation/chat_screen.dart';
import 'package:castlearq_mobile/src/features/settings/application/theme_controller.dart';
import 'package:castlearq_mobile/src/features/workstation/application/pairing_controller.dart';
import 'package:castlearq_mobile/src/features/workstation/infrastructure/lan_client.dart';
import 'package:castlearq_mobile/src/features/workstation/infrastructure/pairing_platform.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

part 'remote_inference_cases.dart';
part 'real_chat_cases.dart';

String _opaque() {
  final random = Random.secure();
  return base64Url
      .encode(List.generate(32, (_) => random.nextInt(256)))
      .replaceAll('=', '');
}

String _date(int seconds) {
  final time = DateTime.now().toUtc().add(Duration(seconds: seconds));
  return '${time.toIso8601String().split('.').first}Z';
}

final _pin = 'a' * 64;
final _invite = _opaque();
final _device = _opaque();
final _access = _opaque();
const _uuid = '00000000-0000-4000-8000-000000000000';
String _qr([Map<String, Object> overrides = const {}]) => jsonEncode({
  'version': 1,
  'ip': '192.168.247.23',
  'port': 18443,
  'server_id': _pin,
  'ca_der': 'AQI',
  'invitation': _invite,
  'expires_at': _date(115),
  ...overrides,
});

Uint8List _response(
  int status, {
  bool approval = true,
  String? pin,
  String? expiry,
  String? leaf,
}) {
  final fields = status == 201
      ? {
          'device_id': _uuid,
          if (leaf != null) 'client_cert_der': leaf,
          'server_id': pin ?? _pin,
          'expires_at': expiry ?? _date(approval ? 2592000 : 600),
          if (approval) 'device_token': _device else 'access_token': _access,
        }
      : {
          'request_id': _uuid.replaceAll('-', ''),
          'error_code': {
            401: 'UNAUTHORIZED',
            403: 'FORBIDDEN',
            404: 'NOT_FOUND',
            429: 'RATE_LIMITED',
          }[status],
        };
  return _wire(status, fields);
}

Uint8List _wire(int status, Object fields) {
  final body = jsonEncode(fields);
  final retry = status == 429 ? 'Retry-After: 60\r\n' : '';
  return utf8.encode(
    'HTTP/1.1 $status \r\nContent-Type: application/json\r\n'
    'Content-Length: ${body.length}\r\nCache-Control: no-store\r\n'
    'Connection: close\r\n$retry\r\n$body',
  );
}

/// Simula solo la frontera Android. No cifra ni toca disco.
class _Platform implements PairingPlatform {
  String? qr = _qr();
  Uint8List? bytes;
  bool wrongRoot = false;
  bool denied = false;
  bool readFailure = false;
  bool deleteFailure = false;
  bool writeFailure = false;
  final discarded = <String>[];
  bool invalidKey = false;
  int verified = 0;
  @override
  Future<Enrollment> generate() async => Enrollment(
    'castlearq.lan.client.v2.$_uuid',
    Uint8List.fromList([1, 2]),
    'b' * 64,
  );
  @override
  Future<void> discard(String alias) async => discarded.add(alias);
  @override
  Future<void> verifyClient(PairingRecord record) async {
    verified++;
    if (invalidKey) throw const LanException(LanFailure.identity);
  }

  int checks = 0;
  int deletes = 0;
  final writes = <Registration>[];

  @override
  Future<String?> scan() async {
    if (denied) throw PairingFailure.denied;
    return qr;
  }

  @override
  Future<void> leave() async {}

  @override
  Future<void> verifyRoot(Workstation station) async {
    checks++;
    if (wrongRoot) throw const LanException(LanFailure.identity);
  }

  @override
  Future<PairingRecord?> read() async {
    if (readFailure) throw PairingFailure.storage;
    return bytes == null ? null : PairingRecord.decode(bytes!);
  }

  @override
  Future<void> save(PairingRecord record) async {
    if (writeFailure) throw PairingFailure.storage;
    writes.add(record.registration);
    bytes = record.encode();
  }

  @override
  Future<void> delete() async {
    deletes++;
    if (deleteFailure) throw PairingFailure.storage;
    bytes = null;
  }
}

class _Transport implements CancellableLanTransport {
  final calls = <LanRequest>[];
  int cancellations = 0;
  String? expires;
  int version = 1;
  int statusCode = 200;
  int capabilitiesCode = 200;
  FutureOr<Uint8List> Function(bool)? read;
  int get connections => calls
      .where(
        (r) =>
            ascii.decode(r.bytes).startsWith('POST /lan/v$version/connections'),
      )
      .length;

  Uint8List resource(bool status) {
    final code = status ? statusCode : capabilitiesCode;
    if (code != 200) return _response(code);
    return _wire(
      200,
      status
          ? {'server_id': _pin, 'api_version': version, 'status': 'ready'}
          : {
              'capabilities': [
                'capabilities.read',
                if (statusCode == 200) 'status.read',
              ],
              'limits': {'requests_per_minute': 30, 'in_flight': 2},
              'expires_at': expires,
            },
    );
  }

  FutureOr<Uint8List> Function(LanRequest) respond = (request) =>
      _response(201, approval: request.awaitsApproval);

  @override
  Future<Uint8List> exchange(LanRequest request) async {
    calls.add(request);
    final line = ascii.decode(request.bytes).split('\r\n').first;
    if (line.startsWith('GET ')) {
      if (line != 'GET /lan/v$version/status HTTP/1.1' &&
          line != 'GET /lan/v$version/capabilities HTTP/1.1') {
        throw StateError('Ruta GET inesperada');
      }
      return (read ?? resource)(line.contains('/status '));
    }
    final response = await respond(request);
    if (!request.awaitsApproval && response.isNotEmpty) {
      final body =
          jsonDecode(utf8.decode(response).split('\r\n\r\n').last) as Map;
      expires = body['expires_at'] as String?;
    }
    return response;
  }

  @override
  Future<void> cancel() async {
    cancellations++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _remoteCases();
  _realChatCases();
  late _Platform platform;
  late _Transport transport;
  late PairingController flow;

  Future<void> restart() async {
    flow.dispose();
    flow = PairingController(platform, transport);
    await flow.restore();
  }

  setUp(() async {
    platform = _Platform();
    transport = _Transport();
    flow = PairingController(platform, transport);
    await flow.restore();
  });
  tearDown(() => flow.dispose());

  Future<void> pair() async {
    await flow.scan();
    await flow.confirm(flow.endpoint!);
  }

  group('LAN v2 con dobles de canal y red', () {
    Uint8List success(LanRequest request) => _response(
      201,
      approval: request.awaitsApproval,
      leaf: request.awaitsApproval ? 'AwQ' : null,
    );

    setUp(() {
      platform.qr = _qr({'version': 2});
      transport.version = 2;
      transport.respond = success;
    });

    test('QR, cotejo previo, CSR sin certificado y tres solicitudes mTLS', () async {
      await flow.scan();
      expect(flow.version, 2);
      expect(transport.calls, isEmpty);
      expect(platform.checks, 1);
      await flow.confirm(flow.endpoint!);
      expect(flow.stage, PairingStage.connected);
      expect(platform.verified, 1);
      expect(platform.writes, [
        Registration.provisional,
        Registration.activated,
      ]);
      final requests = transport.calls;
      expect(requests.map((r) => ascii.decode(r.bytes).split('\r\n').first), [
        'POST /lan/v2/pairings HTTP/1.1',
        'POST /lan/v2/connections HTTP/1.1',
        'GET /lan/v2/status HTTP/1.1',
        'GET /lan/v2/capabilities HTTP/1.1',
      ]);
      expect(requests.first.certificate, isNull);
      final wire = ascii.decode(requests.first.bytes);
      expect(wire, isNot(contains('Authorization:')));
      expect(jsonDecode(wire.split('\r\n\r\n').last), {
        'invitation': _invite,
        'comparison_code': matches(RegExp(r'^[0-9]{8}$')),
        'csr_der': 'AQI',
      });
      for (final request in requests.skip(1)) {
        expect(request.certificate?.der, [3, 4]);
        expect(request.certificate?.alias, 'castlearq.lan.client.v2.$_uuid');
        expect(
          ascii.decode(request.bytes),
          contains('Accept-Encoding: identity\r\n'),
        );
        expect(
          ascii.decode(request.bytes),
          contains(
            'Authorization: Bearer ${request == requests[1] ? _device : _access}\r\n',
          ),
        );
      }
      final saved = jsonDecode(utf8.decode(platform.bytes!)) as Map;
      expect(saved['version'], 2);
      expect(saved['client_cert_der'], 'AwQ');
      expect(
        saved.keys,
        isNot(
          anyElement(
            isIn([
              'invitation',
              'access_token',
              'csr_der',
              'comparison_code',
              'spki',
            ]),
          ),
        ),
      );
      expect(platform.discarded, isEmpty);
      await restart();
      expect(flow.stage, PairingStage.linked);
      expect(flow.hasAccess, isFalse);
      await flow.reconnect();
      expect(flow.stage, PairingStage.connected);
      expect(transport.connections, 2);
    });

    testWidgets('Expone ambas huellas en espera y descarta un alta tardía', (
      tester,
    ) async {
      final pending = Completer<Uint8List>();
      transport.respond = (_) => pending.future;
      await flow.scan();
      final result = flow.confirm(flow.endpoint!);
      await tester.pumpWidget(MaterialApp(home: HomeScreen(pairing: flow)));
      await tester.pump();
      expect(flow.stage, PairingStage.approval);
      expect(find.text('b' * 64), findsOneWidget);
      expect(find.text(_pin), findsOneWidget);
      expect(find.text(flow.comparisonCode!), findsOneWidget);
      expect(find.textContaining('Modo demostración local'), findsOneWidget);
      flow.cancel();
      pending.complete(success(transport.calls.single));
      await result;
      expect(flow.stage, PairingStage.idle);
      expect(platform.discarded, ['castlearq.lan.client.v2.$_uuid']);
      expect(platform.bytes, isNull);
    });

    test('Alta interrumpida, sin reenvío ni clave pendiente', () async {
      transport.respond = (_) =>
          throw const LanException(LanFailure.disconnected);
      await pair();
      expect(platform.discarded, hasLength(1));
      expect(platform.bytes, isNull);
      await restart();
      expect(transport.calls, hasLength(1));
    });

    test(
      'Respuesta de activación perdida y recuperación sin repetir el QR',
      () async {
        transport.respond = (r) {
          if (!r.awaitsApproval) throw const LanException(LanFailure.timeout);
          return success(r);
        };
        await pair();
        expect(flow.stage, PairingStage.unavailable);
        await restart();
        expect(flow.stage, PairingStage.provisional);
        expect(platform.discarded, isEmpty);
        transport.respond = success;
        await flow.reconnect();
        expect(flow.stage, PairingStage.connected);
        expect(transport.calls.where((r) => r.awaitsApproval), hasLength(1));
      },
    );

    test('Fallo de custodia impide la activación', () async {
      platform.writeFailure = true;
      await pair();
      expect(flow.stage, PairingStage.locked);
      expect(platform.discarded, hasLength(1));
      expect(transport.connections, 0);
    });

    test('No persiste ni activa una hoja rechazada por el canal', () async {
      platform.invalidKey = true;
      await pair();
      expect(flow.stage, PairingStage.identityError);
      expect(platform.discarded, hasLength(1));
      expect(platform.writes, isEmpty);
      expect(transport.connections, 0);
    });

    test(
      'Clave perdida al restaurar, sin tráfico ni alta automática',
      () async {
        await pair();
        platform.invalidKey = true;
        await restart();
        expect(flow.stage, PairingStage.identityError);
        expect(transport.connections, 1);
        expect(flow.canUnlink, isTrue);
        await flow.unlink();
        expect(platform.bytes, isNull);
      },
    );

    test(
      '401 persistente requiere revisión y conserva la clave hasta la baja',
      () async {
        await pair();
        transport.statusCode = 401;
        transport.respond = (_) => _response(401);
        await flow.reconnect();
        expect(flow.stage, PairingStage.review);
        expect(transport.connections, 2);
        expect(platform.deletes, 0);
        await restart();
        expect(flow.stage, PairingStage.review);
        expect(flow.canReconnect, isTrue);
        expect(platform.discarded, isEmpty);
        expect(transport.connections, 2);
        await flow.unlink();
        expect(platform.deletes, 1);
      },
    );

    test('Caducidad v2 queda visible y bloquea el uso', () async {
      await pair();
      final record = jsonDecode(utf8.decode(platform.bytes!)) as Map;
      record['expires_at'] = _date(-1);
      platform.bytes = utf8.encode(jsonEncode(record));
      await restart();
      expect(flow.stage, PairingStage.expired);
      expect(flow.canReconnect, isFalse);
      expect(flow.canUnlink, isTrue);
      expect(transport.connections, 1);
    });

    testWidgets('Permisos, pérdida de Wi-Fi, renovación y 429 variable', (
      tester,
    ) async {
      transport.statusCode = 403;
      transport.capabilitiesCode = 403;
      await pair();
      expect(flow.stage, PairingStage.restricted);
      transport.statusCode = transport.capabilitiesCode = 200;
      flow.networkChanged(false);
      expect(flow.stage, PairingStage.unavailable);
      flow.networkChanged(true);
      await tester.pump(const Duration(seconds: 1));
      expect(flow.stage, PairingStage.connected);
      expect(transport.connections, 2);
      transport.read = (_) => ascii.encode(
        ascii.decode(_response(429)).replaceAll('After: 60', 'After: 95'),
      );
      await flow.reconnect();
      expect(flow.stage, PairingStage.throttled);
      await tester.pump(const Duration(seconds: 61));
      expect(flow.limited, isTrue);
      await tester.pump(const Duration(seconds: 34));
      expect(flow.canReconnect, isTrue);
      await flow.unlink();
    });

    testWidgets('Renueva el acceso v2 una vez con la misma hoja', (
      tester,
    ) async {
      transport.respond = (request) => request.awaitsApproval
          ? success(request)
          : _response(201, approval: false, expiry: _date(10));
      await pair();
      await tester.pump(const Duration(seconds: 11));
      expect(flow.stage, PairingStage.connected);
      expect(transport.connections, 2);
      expect(transport.calls.skip(1).map((r) => r.certificate?.alias).toSet(), {
        'castlearq.lan.client.v2.$_uuid',
      });
      await tester.pump(const Duration(seconds: 11));
      expect(flow.stage, PairingStage.linked);
      expect(transport.connections, 2);
      await flow.unlink();
    });

    test(
      'Reserva cuatro solicitudes con models.read sin abrir otras rutas',
      () async {
        transport.read = (status) => status
            ? transport.resource(true)
            : _wire(200, {
                'capabilities': [
                  'capabilities.read',
                  'models.read',
                  'status.read',
                ],
                'limits': {'requests_per_minute': 30, 'in_flight': 2},
                'expires_at': transport.expires,
              });
        await pair();
        for (var n = 0; n < 12; n++) {
          await flow.reconnect();
        }
        expect(flow.stage, PairingStage.throttled);
        expect(transport.calls, hasLength(26));
        expect(transport.connections, 1);
      },
    );

    test('Una credencial v1 histórica no genera una identidad nueva', () async {
      platform.bytes = utf8.encode(
        jsonEncode({
          'version': 1,
          'registration': 'activated',
          'ip': '192.168.247.23',
          'port': 18443,
          'ca_der': 'AQI=',
          'server_id': _pin,
          'device_id': _uuid,
          'device_token': _device,
          'expires_at': _date(1000),
        }),
      );
      transport.version = 1;
      await restart();
      await flow.scan();
      expect(flow.version, 1);
      expect(flow.stage, PairingStage.linked);
      await flow.reconnect();
      expect(flow.stage, PairingStage.connected);
      expect(platform.verified, 0);
      expect(platform.writes, isEmpty);
      expect(transport.calls.every((r) => r.certificate == null), isTrue);
    });

    test(
      'Registro v2 exige hoja y alias propios, sin cruce de versiones',
      () async {
        await pair();
        final record = jsonDecode(utf8.decode(platform.bytes!)) as Map;
        for (final patch in [
          {'version': 1},
          {'alias': 'castlearq.lan.device.v1'},
          {'client_cert_der': 'AwQ='},
          {'client_cert_der': ''},
          {'client_cert_der': 'AwR'},
          {'alias': null},
        ]) {
          expect(
            () => PairingRecord.decode(
              utf8.encode(jsonEncode({...record, ...patch})),
            ),
            throwsA(isA<LanException>()),
          );
        }
        final saved = (await platform.read())!;
        final legacy = Workstation(saved.station.endpoint, saved.station.caDer);
        await expectLater(
          LanClient(legacy, transport).connect(saved.device),
          throwsA(isA<LanException>()),
        );
        expect(transport.connections, 1);
      },
    );
  });

  test(
    'Android recupera el vínculo desde una respuesta inmutable del motor',
    () async {
      await pair();
      const channel = 'dev.nicobrunaf.castlearq_mobile/credentials';
      const codec = StandardMethodCodec();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMessageHandler(channel, (call) async {
        expect(codec.decodeMethodCall(call!).method, 'read');
        return codec
            .encodeSuccessEnvelope(platform.bytes!)
            .asUnmodifiableView();
      });
      addTearDown(() => messenger.setMockMessageHandler(channel, null));

      final record = await AndroidPairingPlatform(isAndroid: true).read();
      expect(record?.registration, Registration.activated);
      expect(record?.device.deviceId, _uuid);
    },
  );

  test('No hay tráfico antes de confirmar los datos de consola', () async {
    await flow.scan();
    expect(flow.stage, PairingStage.confirm);
    expect(platform.checks, 1);
    expect(transport.calls, isEmpty);
    await flow.confirm(LanEndpoint(flow.endpoint!.ip, 18443, 'b' * 64));
    expect(flow.stage, PairingStage.identityError);
    expect(transport.calls, isEmpty);
    platform.wrongRoot = true;
    await flow.scan();
    expect(flow.stage, PairingStage.identityError);
    expect(transport.calls, isEmpty);
  });

  test('QR no reconocido, duplicado, caducado o fuera de perfil', () async {
    for (final text in [
      null,
      '',
      'http://example.invalid',
      '${_qr()}\n',
      jsonEncode(_qr()),
      _qr().replaceFirst('{', '{"port":18443,'),
      _qr({'version': 3}),
      _qr({'ip': '127.0.0.1'}),
      _qr({'ca_der': 'AA=='}),
      _qr({'invitation': 'x'}),
      _qr({'expires_at': _date(240)}),
      _qr({'unknown': true}),
      _qr({'expires_at': _date(-1)}),
    ]) {
      platform.qr = text;
      await flow.scan();
      expect(flow.stage, PairingStage.idle);
    }
    expect(flow.message, contains('vencida'));
    expect(platform.checks, 0);
    expect(transport.calls, isEmpty);
  });

  test('Aprobación, persistencia provisional antes de activar y reinicio sin acceso', () async {
    final approval = Completer<Uint8List>();
    transport.respond = (request) {
      if (request.awaitsApproval) return approval.future;
      expect(platform.writes, [Registration.provisional]);
      return _response(201, approval: false);
    };
    await flow.scan();
    final future = flow.confirm(flow.endpoint!);
    expect(flow.stage, PairingStage.approval);
    expect(flow.comparisonCode, matches(RegExp(r'^[0-9]{8}$')));
    expect(
      utf8.decode(transport.calls.single.bytes),
      contains(flow.comparisonCode!),
    );
    approval.complete(_response(201));
    await future;
    expect(flow.linked, isTrue);
    expect(flow.hasAccess, isTrue);
    expect(flow.comparisonCode, isNull);
    expect(platform.writes, [Registration.provisional, Registration.activated]);
    final saved = jsonDecode(utf8.decode(platform.bytes!)) as Map;
    expect(saved['device_token'], _device);
    expect(saved['server_id'], _pin);
    expect(saved.keys, isNot(contains('access_token')));
    expect(saved.keys, isNot(contains('invitation')));
    expect(saved.keys, isNot(contains('comparison_code')));
    await restart();
    expect(flow.hasAccess, isFalse);
    expect(flow.linked, isTrue);
    expect(flow.deviceId, _uuid);
    expect(transport.calls, hasLength(4));
    await flow.unlink();
    expect(platform.bytes, isNull);
    expect(flow.stage, PairingStage.idle);
    await restart();
    expect(flow.linked, isFalse);
  });

  for (final status in [401, 404, 429]) {
    test('Alta rechazada o consumida $status sin reenvío', () async {
      transport.respond = (_) => _response(status);
      await pair();
      expect(transport.calls, hasLength(1));
      expect(flow.stage, PairingStage.idle);
      expect(flow.limited, status == 429);
      expect(platform.bytes, isNull);
    });
  }

  test('Cancelar antes de enviar y durante la espera descarta aprobaciones tardías', () async {
    await flow.scan();
    flow.cancel();
    expect(transport.calls, isEmpty);
    final lateReply = Completer<Uint8List>();
    transport.respond = (_) => lateReply.future;
    await flow.scan();
    final future = flow.confirm(flow.endpoint!);
    flow.cancel();
    expect(flow.comparisonCode, isNull);
    expect(transport.cancellations, greaterThan(0));
    lateReply.complete(_response(201));
    await future;
    expect(transport.calls, hasLength(1));
    expect(platform.bytes, isNull);
    expect(flow.stage, PairingStage.idle);
  });

  test(
    'Cancelar la activación no pierde el alta ni acepta el acceso tardío',
    () async {
      final lateAccess = Completer<Uint8List>();
      final started = Completer<void>();
      transport.respond = (request) {
        if (request.awaitsApproval) return _response(201);
        started.complete();
        return lateAccess.future;
      };
      final operation = pair();
      await started.future;
      flow.cancel();
      lateAccess.complete(_response(201, approval: false));
      await operation;
      expect(flow.stage, PairingStage.provisional);
      expect(flow.hasAccess, isFalse);
      expect(platform.writes, [Registration.provisional]);
      await restart();
      expect(flow.stage, PairingStage.provisional);
    },
  );

  test('No activa una identidad incorrecta', () async {
    transport.respond = (_) => _response(201, pin: '0' * 64);
    await pair();
    expect(platform.bytes, isNull);
    expect(flow.stage, PairingStage.identityError);
    expect(transport.calls, hasLength(1));
  });

  test(
    'Corte al activar conserva la credencial y permite reintento explícito',
    () async {
      transport.respond = (request) {
        if (request.awaitsApproval) return _response(201);
        throw const LanException(LanFailure.disconnected);
      };
      await pair();
      await restart();
      expect(flow.stage, PairingStage.provisional);
      transport.respond = (_) => _response(201, approval: false);
      await flow.reconnect();
      expect(flow.stage, PairingStage.connected);
      expect(transport.calls.map((call) => call.awaitsApproval), [
        true,
        false,
        false,
        false,
        false,
      ]);
    },
  );

  test(
    '401 de conexión detiene el uso. Solo la baja confirmada borra',
    () async {
      await pair();
      await restart();
      transport.respond = (_) => _response(401);
      await flow.reconnect();
      expect(flow.hasAccess, isFalse);
      expect(flow.stage, PairingStage.review);
      expect(platform.deletes, 0);
      await restart();
      await flow.reconnect();
      expect(transport.calls, hasLength(5));
      expect(flow.stage, PairingStage.review);
      await flow.unlink();
      expect(platform.deletes, 1);
      expect(platform.bytes, isNull);
    },
  );

  test('Descarta registros vencidos y bloquea datos dañados', () async {
    await pair();
    final expired = jsonDecode(utf8.decode(platform.bytes!)) as Map;
    expired['expires_at'] = _date(-1);
    platform.bytes = utf8.encode(jsonEncode(expired));
    await restart();
    expect(platform.deletes, 1);
    expect(flow.stage, PairingStage.idle);
    platform.bytes = Uint8List(2);
    await restart();
    expect(flow.stage, PairingStage.locked);
    expect(transport.calls, hasLength(4));
  });

  test('No activa ni sobrescribe si falla el almacén. Borrado fallido queda bloqueado', () async {
    platform.writeFailure = true;
    await pair();
    expect(flow.stage, PairingStage.locked);
    expect(transport.calls, hasLength(1));
    platform.readFailure = true;
    await flow.restore();
    await flow.scan();
    expect(flow.stage, PairingStage.locked);
    platform.deleteFailure = true;
    await flow.unlink();
    expect(flow.stage, PairingStage.locked);
    expect(flow.hasAccess, isFalse);
    expect(transport.calls, hasLength(1));
  });

  test('Canal de almacenamiento simulado restaura el registro y sanea errores nativos', () async {
    await pair();
    final record = (await platform.read())!;
    const vault = MethodChannel('dev.nicobrunaf.castlearq_mobile/credentials');
    const controls = MethodChannel('dev.nicobrunaf.castlearq_mobile/pairing');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() {
      messenger.setMockMethodCallHandler(vault, null);
      messenger.setMockMethodCallHandler(controls, null);
    });
    Uint8List? stored;
    messenger.setMockMethodCallHandler(vault, (call) async {
      switch (call.method) {
        case 'read':
          return stored;
        case 'save':
          stored = Uint8List.fromList(call.arguments as Uint8List);
          return null;
        case 'delete':
          stored = null;
          return null;
        default:
          throw PlatformException(code: 'storage', message: _device);
      }
    });
    messenger.setMockMethodCallHandler(
      controls,
      (_) async => throw PlatformException(code: 'denied', message: _invite),
    );
    final android = AndroidPairingPlatform(isAndroid: true);
    final logs = <String>[];
    await runZoned(
      () async {
        await android.save(record);
        final recovered = (await android.read())!;
        expect(recovered.device.deviceToken, _device);
        await android.delete();
        expect(await android.read(), isNull);
        await expectLater(android.scan(), throwsA(PairingFailure.denied));
        await expectLater(
          android.verifyRoot(record.station),
          throwsA(PairingFailure.storage),
        );
        logs.add('$record $recovered $flow ${flow.message}');
      },
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) => logs.add(line),
      ),
    );
    for (final token in [_invite, _device, _access]) {
      expect(logs.join(), isNot(contains(token)));
    }
  });

  testWidgets(
    'La UI muestra el código, espera aprobación y confirma el borrado',
    (tester) async {
      final approval = Completer<Uint8List>();
      transport.respond = (request) => request.awaitsApproval
          ? approval.future
          : _response(201, approval: false);
      await tester.pumpWidget(MaterialApp(home: HomeScreen(pairing: flow)));
      await tester.tap(find.text('Conectar una workstation'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Verifiqué la IP'));
      await tester.pumpAndSettle();
      expect(find.text(flow.comparisonCode!), findsOneWidget);
      expect(find.text('Esperando aprobación'), findsOneWidget);
      expect(find.textContaining(_invite), findsNothing);
      approval.complete(_response(201));
      await tester.pumpAndSettle();
      expect(find.text('Conectada'), findsOneWidget);
      await tester.ensureVisible(find.text('Desvincular'));
      expect(find.textContaining(_device), findsNothing);
      expect(find.textContaining(_access), findsNothing);
      await tester.tap(find.text('Desvincular'));
      await tester.pumpAndSettle();
      expect(platform.deletes, 0);
      await tester.tap(find.widgetWithText(FilledButton, 'Desvincular'));
      await tester.pumpAndSettle();
      expect(platform.deletes, 1);
      expect(flow.hasAccess, isFalse);
    },
  );

  testWidgets('La invitación vence mientras se coteja la huella', (
    tester,
  ) async {
    platform.qr = _qr({'expires_at': _date(10)});
    await flow.scan();
    expect(flow.stage, PairingStage.confirm);
    await tester.pump(const Duration(seconds: 11));
    expect(flow.stage, PairingStage.idle);
    expect(flow.endpoint, isNull);
    expect(transport.calls, isEmpty);
  });

  testWidgets('Permiso denegado y comparación previa en pantalla pequeña', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    platform.denied = true;
    await tester.pumpWidget(MaterialApp(home: HomeScreen(pairing: flow)));
    await tester.tap(find.text('Conectar una workstation'));
    await tester.pumpAndSettle();
    expect(find.textContaining('denegado'), findsOneWidget);
    platform.denied = false;
    await tester.tap(find.text('Conectar una workstation'));
    await tester.pumpAndSettle();
    expect(find.textContaining(_pin), findsOneWidget);
    expect(transport.calls, isEmpty);
    await tester.ensureVisible(find.text('Cancelar'));
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(flow.stage, PairingStage.idle);
    expect(tester.takeException(), isNull);
  });

  group('Conexión de workstation', () {
    test(
      'El alta por sí sola no confirma la disponibilidad. Reinicio autenticado',
      () async {
        final pending = Completer<Uint8List>();
        final started = Completer<void>();
        transport.read = (status) {
          if (!status) return transport.resource(false);
          started.complete();
          return pending.future;
        };
        final pairing = pair();
        await started.future;
        expect(flow.stage, PairingStage.connecting);
        expect(flow.availability, isNull);
        pending.complete(transport.resource(true));
        await pairing;
        expect(flow.stage, PairingStage.connected);
        expect(flow.availability?.complete, isTrue);
        expect(flow.availability?.capabilities?.requestsPerMinute, 30);
        transport.read = null;
        flow.dispose();
        flow = PairingController(platform, transport);
        await flow.start();
        expect(flow.stage, PairingStage.connected);
        expect(transport.connections, 2);
        expect(transport.calls, hasLength(7));
      },
    );

    for (final pairCodes in [(403, 403), (403, 200), (200, 403)]) {
      test(
        '403 parcial o total $pairCodes preserva permisos y credencial',
        () async {
          transport.statusCode = pairCodes.$1;
          transport.capabilitiesCode = pairCodes.$2;
          await pair();
          expect(flow.stage, PairingStage.restricted);
          expect(flow.availability?.statusAllowed, pairCodes.$1 == 200);
          expect(flow.availability?.capabilities != null, pairCodes.$2 == 200);
          expect(transport.calls, hasLength(4));
          expect(flow.hasAccess, isTrue);
          expect(platform.deletes, 0);
        },
      );
    }

    test(
      '401 de lectura sustituye el acceso una vez y repite ambas lecturas',
      () async {
        var deny = true;
        transport.read = (status) {
          if (!status && deny) {
            deny = false;
            return _response(401);
          }
          return transport.resource(status);
        };
        await pair();
        expect(flow.stage, PairingStage.connected);
        expect(transport.connections, 2);
        expect(transport.calls, hasLength(7));
        expect(platform.deletes, 0);
      },
    );

    test(
      '401 persistente detiene el reintento y conserva la identidad local',
      () async {
        transport.statusCode = 401;
        await pair();
        expect(transport.connections, 2);
        expect(flow.stage, PairingStage.review);
        expect(flow.hasAccess, isFalse);
        expect(flow.availability, isNull);
        expect(platform.deletes, 0);
        flow.suspend();
        await flow.resume();
        expect(transport.connections, 2);
        expect((await platform.read())!.registration, Registration.review);
      },
    );

    test(
      'Un cambio de identidad TLS o de server_id detiene las lecturas',
      () async {
        await pair();
        transport.read = (_) => _wire(200, {
          'api_version': 1,
          'status': 'ready',
          'server_id': 'b' * 64,
        });
        await flow.reconnect();
        expect(flow.stage, PairingStage.identityError);
        expect(flow.hasAccess, isFalse);
        expect(flow.availability, isNull);
        final count = transport.calls.length;
        flow.suspend();
        await flow.resume();
        flow.networkChanged(true);
        expect(transport.calls.length, count);
        transport.respond = (_) =>
            throw const LanException(LanFailure.identity);
        await flow.reconnect();
        expect(flow.stage, PairingStage.identityError);
        expect(transport.calls.last.workstation.serverId, _pin);
        expect(platform.deletes, 0);
      },
    );

    test(
      'No reintenta por sí solo ante timeout o desconexión sin respuesta',
      () async {
        transport.read = (_) => throw TimeoutException('test');
        await pair();
        expect(flow.stage, PairingStage.unavailable);
        expect(flow.availability, isNull);
        expect(transport.calls, hasLength(3));
        transport.read = null;
        await flow.reconnect();
        expect(flow.stage, PairingStage.connected);
        expect(platform.deletes, 0);
      },
    );

    test('Cancelación y exclusión mutua durante una lectura', () async {
      await pair();
      final pending = Completer<Uint8List>();
      final started = Completer<void>();
      transport.read = (_) {
        started.complete();
        return pending.future;
      };
      final active = flow.reconnect();
      await started.future;
      final count = transport.calls.length;
      await Future.wait([flow.scan(), flow.reconnect(), flow.unlink()]);
      expect(platform.deletes, 0);
      expect(transport.calls.length, count);
      flow.cancel();
      pending.complete(transport.resource(true));
      await active;
      expect(flow.stage, PairingStage.linked);
      expect(transport.calls.length, count);
      expect(flow.availability, isNull);
      expect(flow.hasAccess, isFalse);
    });

    test(
      'Destruir el controlador interrumpe el TCP y descarta el GET tardío',
      () async {
        await pair();
        final pending = Completer<Uint8List>();
        final started = Completer<void>();
        transport.read = (_) {
          started.complete();
          return pending.future;
        };
        final active = flow.reconnect();
        await started.future;
        final count = transport.calls.length;
        flow.dispose();
        flow = PairingController(platform, transport);
        pending.complete(transport.resource(true));
        await active;
        expect(transport.cancellations, 1);
        expect(transport.calls.length, count);
      },
    );

    test('Límite local impide superar 30 inicios en la ventana', () async {
      await pair();
      for (var i = 0; i < 18; i++) {
        await flow.reconnect();
      }
      expect(transport.calls, hasLength(30));
      expect(flow.limited, isTrue);
      expect(flow.availability, isNull);
      expect(platform.deletes, 0);
    });

    testWidgets('429 bloquea botones y revalidación automática durante 60 s', (
      tester,
    ) async {
      transport.statusCode = 429;
      await pair();
      expect(flow.stage, PairingStage.throttled);
      final count = transport.calls.length;
      flow.suspend();
      await flow.resume();
      flow.networkChanged(true);
      await tester.pump(const Duration(seconds: 59));
      await flow.reconnect();
      expect(flow.limited, isTrue);
      expect(transport.calls.length, count);
      await tester.pump(const Duration(seconds: 1));
      expect(flow.limited, isFalse);
      expect(transport.calls.length, count);
      transport.statusCode = 200;
      await flow.reconnect();
      expect(flow.stage, PairingStage.connected);
      await flow.unlink();
    });

    testWidgets('La pérdida de LAN invalida y la recuperación agrupa eventos', (
      tester,
    ) async {
      await pair();
      flow.networkChanged(false);
      expect(flow.stage, PairingStage.unavailable);
      expect(flow.availability, isNull);
      flow.networkChanged(true);
      flow.networkChanged(true);
      await tester.pump(const Duration(seconds: 1));
      expect(flow.stage, PairingStage.connected);
      expect(transport.connections, 2);
      await tester.pump(const Duration(seconds: 5));
      expect(transport.connections, 2);
      await flow.unlink();
    });

    testWidgets('El acceso vence y se renueva una vez sin crear un bucle', (
      tester,
    ) async {
      transport.respond = (r) => _response(
        201,
        approval: r.awaitsApproval,
        expiry: r.awaitsApproval ? null : _date(10),
      );
      await pair();
      await tester.pump(const Duration(seconds: 11));
      expect(flow.stage, PairingStage.connected);
      expect(transport.connections, 2);
      await tester.pump(const Duration(seconds: 11));
      expect(flow.hasAccess, isFalse);
      expect(flow.stage, PairingStage.linked);
      expect(flow.availability, isNull);
      expect(transport.connections, 2);
      await flow.unlink();
    });

    testWidgets(
      'Segundo plano sin tráfico. Al regresar se revalida una sola vez',
      (tester) async {
        await pair();
        flow.suspend();
        expect(flow.availability, isNull);
        flow.networkChanged(true);
        await tester.pump(const Duration(minutes: 12));
        expect(transport.calls, hasLength(4));
        expect(flow.hasAccess, isFalse);
        await flow.resume();
        await flow.resume();
        expect(flow.stage, PairingStage.connected);
        expect(transport.calls, hasLength(7));
        final stages = <PairingStage>[];
        flow.addListener(() => stages.add(flow.stage));
        await flow.unlink();
        expect(stages, [PairingStage.unlinking, PairingStage.idle]);
        flow.suspend();
        await flow.resume();
        expect(transport.calls, hasLength(7));
      },
    );

    testWidgets('Permisos parciales en 320 × 568 con texto al 200 %', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      transport.statusCode = 403;
      await pair();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: HomeScreen(pairing: flow),
        ),
      );
      expect(find.text('Permisos insuficientes'), findsOneWidget);
      expect(find.text('Estado (status.read) · Sin permiso'), findsOneWidget);
      expect(
        find.text('Capacidades (capabilities.read) · Autorizado'),
        findsOneWidget,
      );
      expect(find.text('Conectada'), findsNothing);
      await tester.ensureVisible(find.text('Actualizar estado'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await flow.unlink();
    });

    for (final brightness in Brightness.values) {
      testWidgets('Chat, estado accesible y permisos en tema $brightness', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final theme = ThemeController();
        addTearDown(theme.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: Colors.teal,
                brightness: brightness,
              ),
            ),
            home: ChatScreen(
              themeController: theme,
              createPairing: () => PairingController(platform, transport),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Workstation'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Conectar una workstation'));
        await tester.pumpAndSettle();
        final confirm = find.textContaining('Verifiqué la IP');
        await tester.ensureVisible(confirm);
        await tester.tap(confirm);
        await tester.pumpAndSettle();
        expect(find.text('Conectada'), findsOneWidget);
        expect(find.textContaining('status.read'), findsOneWidget);
        expect(find.textContaining('capabilities.read'), findsOneWidget);
        expect(find.bySemanticsLabel('Actualizar estado'), findsOneWidget);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('Workstation: Conectada'), findsOneWidget);
        expect(find.textContaining('Modo demostración local'), findsOneWidget);
        final count = transport.calls.length;
        await tester.enterText(find.byType(TextField), 'Prueba local');
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, 'Enviar'));
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.text('Respuesta simulada'), findsOneWidget);
        expect(transport.calls.length, count);
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pumpAndSettle();
        expect(transport.calls.length, count + 2);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  });
}
