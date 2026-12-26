import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:castlearq_mobile/src/features/home/home_screen.dart';
import 'package:castlearq_mobile/src/features/workstation/application/pairing_controller.dart';
import 'package:castlearq_mobile/src/features/workstation/infrastructure/lan_client.dart';
import 'package:castlearq_mobile/src/features/workstation/infrastructure/pairing_platform.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

Uint8List _response(int status, {bool approval = true, String? pin}) {
  final fields = status == 201
      ? {
          'device_id': _uuid,
          'server_id': pin ?? _pin,
          'expires_at': _date(approval ? 2592000 : 600),
          if (approval) 'device_token': _device else 'access_token': _access,
        }
      : {
          'request_id': _uuid.replaceAll('-', ''),
          'error_code': {
            401: 'UNAUTHORIZED',
            404: 'NOT_FOUND',
            429: 'RATE_LIMITED',
          }[status],
        };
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
  FutureOr<Uint8List> Function(LanRequest) respond = (request) =>
      _response(201, approval: request.awaitsApproval);

  @override
  Future<Uint8List> exchange(LanRequest request) async {
    calls.add(request);
    return respond(request);
  }

  @override
  Future<void> cancel() async {
    cancellations++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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

  test('No hay tráfico antes de confirmar los datos de consola', () async {
    await flow.scan();
    expect(flow.stage, PairingStage.confirm);
    expect(platform.checks, 1);
    expect(transport.calls, isEmpty);
    await flow.confirm(LanEndpoint(flow.endpoint!.ip, 18443, 'b' * 64));
    expect(flow.stage, PairingStage.idle);
    expect(transport.calls, isEmpty);
    platform.wrongRoot = true;
    await flow.scan();
    expect(flow.stage, PairingStage.idle);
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
      _qr({'version': 2}),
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
    expect(transport.calls, hasLength(2));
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
    expect(flow.stage, PairingStage.idle);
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
      expect(flow.stage, PairingStage.linked);
      expect(transport.calls.map((call) => call.awaitsApproval), [
        true,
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
      expect(transport.calls, hasLength(3));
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
    expect(transport.calls, hasLength(2));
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
      expect(find.text('Workstation vinculada'), findsOneWidget);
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
}
