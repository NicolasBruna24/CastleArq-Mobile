import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:castlearq_mobile/src/features/workstation/infrastructure/android_lan_transport.dart';
import 'package:castlearq_mobile/src/features/workstation/infrastructure/lan_client.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Solo fixtures. Ninguna dirección se conecta a la red en esta suite.
class _FixtureTransport implements LanTransport {
  final requests = <LanRequest>[];
  late FutureOr<Uint8List> Function() reply;

  @override
  Future<Uint8List> exchange(LanRequest request) async {
    requests.add(request);
    return reply();
  }
}

String _secret() {
  final random = Random.secure();
  return base64Url
      .encode(List.generate(32, (_) => random.nextInt(256)))
      .replaceAll('=', '');
}

Uint8List _response(int status, Object body, {String extra = '', int? length}) {
  final payload = utf8.encode(body is String ? body : jsonEncode(body));
  return Uint8List.fromList([
    ...ascii.encode(
      'HTTP/1.1 $status \r\nContent-Type: application/json\r\n'
      'Content-Length: ${length ?? payload.length}\r\n'
      'Cache-Control: no-store\r\nConnection: close\r\n$extra\r\n',
    ),
    ...payload,
  ]);
}

Matcher _fails(LanFailure reason) =>
    throwsA(isA<LanException>().having((e) => e.failure, 'failure', reason));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const ip = '192.168.247.23';
  const port = 18443;
  const code = '00123456';
  const deviceId = '00000000-0000-4000-8000-000000000000';
  final pin = 'f' * 64;
  final expected = LanEndpoint(ip, port, pin);
  final invite = _secret();
  final deviceToken = _secret();
  final accessToken = _secret();
  final later = DateTime.now().toUtc().add(const Duration(minutes: 2));
  final expires = '${later.toIso8601String().split('.').first}Z';
  final envelope = {
    'version': 1,
    'ip': ip,
    'port': port,
    'server_id': pin,
    'ca_der': 'AQI',
    'invitation': invite,
    'expires_at': expires,
  };
  final invitation = LanInvitation.parse(jsonEncode(envelope), expected);
  final station = invitation.workstation;
  final common = {
    'server_id': pin,
    'device_id': deviceId,
    'expires_at': expires,
  };
  final paired = {...common, 'device_token': deviceToken};
  final connected = {...common, 'access_token': accessToken};
  final status = {'server_id': pin, 'api_version': 1, 'status': 'ready'};
  final grants = {
    'capabilities': ['capabilities.read', 'status.read'],
    'limits': {'requests_per_minute': 30, 'in_flight': 2},
    'expires_at': expires,
  };
  late _FixtureTransport transport;
  late LanClient client;
  setUp(() {
    transport = _FixtureTransport();
    client = LanClient(station, transport);
  });

  Future<DeviceCredential> pair() {
    transport.reply = () => _response(201, paired);
    return client.pair(invitation, code);
  }

  Future<LanAccess> activate() async {
    final device = await pair();
    transport.reply = () => _response(201, connected);
    return client.connect(device);
  }

  group('Contratos v2', () {
    final v2 = LanInvitation.parse(
      jsonEncode({...envelope, 'version': 2}),
      expected,
    );
    final enrollment = Enrollment(
      'castlearq.lan.client.v2.$deviceId',
      Uint8List.fromList([1, 2]),
      'e' * 64,
    );
    final issued = {...paired, 'client_cert_der': 'AwQ'};
    late LanClient mutual;
    setUp(() => mutual = LanClient(v2.workstation, transport));

    Future<DeviceCredential> issue() {
      transport.reply = () => _response(201, issued);
      return mutual.pair(v2, code, enrollment: enrollment);
    }

    test('No cruza versión, puerto ni credenciales entre clientes', () async {
      await expectLater(
        client.pair(invitation, code, enrollment: enrollment),
        _fails(LanFailure.configuration),
      );
      await expectLater(
        mutual.pair(v2, code),
        _fails(LanFailure.configuration),
      );
      expect(transport.requests, isEmpty);
      final legacy = await pair();
      final device = await issue();
      transport.reply = () => _response(201, connected);
      final session = await mutual.connect(device);
      final oldAccess = await client.connect(legacy);
      await expectLater(mutual.connect(legacy), _fails(LanFailure.identity));
      await expectLater(client.connect(device), _fails(LanFailure.identity));
      await expectLater(client.status(session), _fails(LanFailure.identity));
      await expectLater(
        mutual.capabilities(oldAccess),
        _fails(LanFailure.identity),
      );
      final other = Workstation(
        LanEndpoint(ip, port + 1, pin),
        station.caDer,
        version: 2,
      );
      await expectLater(
        LanClient(other, transport).status(session),
        _fails(LanFailure.identity),
      );
      expect(transport.requests, hasLength(4));
    });

    test(
      'Rechaza alta sin hoja, CSR sobredimensionada y versión incoherente',
      () async {
        expect(
          () => Enrollment(enrollment.alias, Uint8List(2049), enrollment.spki),
          _fails(LanFailure.configuration),
        );
        transport.reply = () => _response(201, paired);
        await expectLater(
          mutual.pair(v2, code, enrollment: enrollment),
          _fails(LanFailure.protocol),
        );
        transport.reply = () => _response(201, issued);
        await expectLater(
          client.pair(invitation, code),
          _fails(LanFailure.protocol),
        );
        final device = await issue();
        transport.reply = () => _response(201, connected);
        final session = await mutual.connect(device);
        transport.reply = () => _response(200, status);
        await expectLater(mutual.status(session), _fails(LanFailure.protocol));
      },
    );

    test('Los nueve permisos no habilitan rutas adicionales y se valida la política', () async {
      final device = await issue();
      transport.reply = () => _response(201, connected);
      final access = await mutual.connect(device);
      const full = [
        'capabilities.read',
        'models.read',
        'sessions.close',
        'sessions.create',
        'sessions.read',
        'status.read',
        'turns.cancel',
        'turns.generate',
        'turns.stream',
      ];
      transport.reply = () => _response(200, {...grants, 'capabilities': full});
      expect((await mutual.capabilities(access)).capabilities, full);
      for (final values in [
        full.reversed.toList(),
        [...full, 'turns.stream'],
        ['capabilities.read', 'unknown'],
        ['capabilities.read', 'models.read'],
        ['capabilities.read', 'models.read', 'sessions.create', 'status.read'],
        full.sublist(0, 8),
      ]) {
        transport.reply = () =>
            _response(200, {...grants, 'capabilities': values});
        await expectLater(
          mutual.capabilities(access),
          _fails(LanFailure.protocol),
        );
      }
      expect(
        transport.requests
            .skip(2)
            .every(
              (r) =>
                  ascii.decode(r.bytes).startsWith('GET /lan/v2/capabilities '),
            ),
        isTrue,
      );
    });

    test('El puente mTLS transporta solo la referencia, hoja e identidad del dispositivo', () async {
      const channel = MethodChannel('dev.nicobrunaf.castlearq_mobile/lan');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      messenger.setMockMethodCallHandler(channel, (call) async {
        final args = call.arguments as Map;
        if (args['approval'] == true) {
          expect(args.containsKey('alias'), isFalse);
          expect(args.containsKey('leaf'), isFalse);
          return _response(201, issued);
        }
        expect(args['alias'], enrollment.alias);
        expect(args['leaf'], [3, 4]);
        expect(args['deviceId'], deviceId);
        expect(
          args['deviceExpiry'],
          DateTime.parse(expires).millisecondsSinceEpoch,
        );
        return _response(201, connected);
      });
      final android = LanClient(v2.workstation, AndroidLanTransport());
      final device = await android.pair(v2, code, enrollment: enrollment);
      expect(
        (await android.connect(device)).certificate,
        same(device.certificate),
      );
    });
  });

  test('Solo IPv4 privada canónica, HTTPS, rango de puertos y SHA-256', () {
    for (final address in ['10.0.0.1', '172.16.0.1', '172.31.255.1', ip]) {
      for (final p in [1024, 65535]) {
        expect(
          LanEndpoint(address, p, pin).origin.toString(),
          'https://$address:$p',
        );
      }
    }
    for (final address in [
      'http://$ip',
      'https://$ip',
      '$ip:$port',
      '$ip/',
      '$ip?x',
      'localhost',
      '127.0.0.1',
      '::1',
      '10.1',
      '10.0.0.256',
      '10.00.0.1',
      '172.32.0.1',
      '172.15.0.1',
      '192.0.2.1',
      '$ip\r\nCookie: x',
      '0.0.0.0',
    ]) {
      expect(
        () => LanEndpoint(address, port, pin),
        _fails(LanFailure.configuration),
      );
    }
    for (final p in [-1, 0, 1023, 65536]) {
      expect(() => LanEndpoint(ip, p, pin), _fails(LanFailure.configuration));
    }
    for (final id in [pin.toUpperCase(), pin.substring(1), 'g' * 64]) {
      expect(() => LanEndpoint(ip, port, id), _fails(LanFailure.configuration));
    }
    expect(
      () => Workstation(expected, Uint8List(4097)),
      _fails(LanFailure.configuration),
    );
    expect(() => station.caDer.first = 4, throwsUnsupportedError);
  });

  test(
    'Sobre validado contra valores independientes, sin campos repetidos',
    () {
      for (final patch in [
        {'version': 1.0},
        {'version': 3},
        {'port': port + 1},
        {'port': port.toDouble()},
        {'ip': '10.2.1.4'},
        {'server_id': 'b' * 64},
        {'ca_der': 'AQI='},
        {'ca_der': 'x'},
        {'invitation': '$invite\n'},
        {'unexpected': 1},
        {'expires_at': '2030-02-30T12:00:00Z'},
      ]) {
        expect(
          () => LanInvitation.parse(
            jsonEncode({...envelope, ...patch}),
            expected,
          ),
          throwsA(isA<LanException>()),
        );
      }
      final duplicate = jsonEncode(envelope).replaceFirst('{', '{"version":2,');
      expect(
        () => LanInvitation.parse(duplicate, expected),
        _fails(LanFailure.protocol),
      );
      expect(
        () => LanInvitation.parse(
          jsonEncode({...envelope, 'expires_at': '2000-01-01T00:00:00Z'}),
          expected,
        ),
        _fails(LanFailure.expired),
      );
    },
  );

  test('No transmite con código o workstation incorrectos', () async {
    for (final bad in ['1234567', '0123456a', '12345678\r\n']) {
      await expectLater(
        client.pair(invitation, bad),
        _fails(LanFailure.configuration),
      );
    }
    final other = LanClient(
      Workstation(LanEndpoint(ip, port, 'a' * 64), station.caDer),
      transport,
    );
    await expectLater(
      other.pair(invitation, code),
      _fails(LanFailure.configuration),
    );
    expect(transport.requests, isEmpty);
    final access = await activate();
    await expectLater(other.status(access), _fails(LanFailure.identity));
    expect(transport.requests, hasLength(2));
  });

  test('Bytes exactos de las cuatro rutas, tokens separados y respuestas tipadas', () async {
    final access = await activate();
    expect(access.accessToken, accessToken);
    transport.reply = () => _response(200, status);
    final state = await client.status(access);
    expect(state.serverId, pin);
    expect(state.apiVersion, 1);
    expect(state.status, 'ready');
    transport.reply = () => _response(200, grants);
    final permissions = await client.capabilities(access);
    expect(permissions.capabilities, grants['capabilities']);
    expect(permissions.requestsPerMinute, 30);
    expect(permissions.inFlight, 2);
    expect(permissions.expiresAt, access.expiresAt);
    const head = 'HTTP/1.1\r\nHost: $ip:$port\r\nConnection: close\r\n';
    final body = '{"invitation":"$invite","comparison_code":"$code"}';
    expect(transport.requests.map((r) => utf8.decode(r.bytes)), [
      'POST /lan/v1/pairings ${head}Content-Type: application/json\r\nContent-Length: ${body.length}\r\n\r\n$body',
      'POST /lan/v1/connections ${head}Authorization: Bearer $deviceToken\r\n\r\n',
      'GET /lan/v1/status ${head}Authorization: Bearer $accessToken\r\n\r\n',
      'GET /lan/v1/capabilities ${head}Authorization: Bearer $accessToken\r\n\r\n',
    ]);
    expect(transport.requests.map((r) => r.awaitsApproval), [
      true,
      false,
      false,
      false,
    ]);
  });

  test('Valida UUID, token, vigencia, identidad y tipos de éxito', () async {
    for (final patch in [
      {'device_id': deviceId.toUpperCase().replaceFirst('-4', '-1')},
      {'device_token': 'a' * 42},
      {'expires_at': '2031-01-01T00:00:00+00:00'},
      {'other': 'value'},
    ]) {
      transport.reply = () => _response(201, {...paired, ...patch});
      await expectLater(
        client.pair(invitation, code),
        _fails(LanFailure.protocol),
      );
    }
    transport.reply = () => _response(201, {...paired, 'server_id': 'b' * 64});
    await expectLater(
      client.pair(invitation, code),
      _fails(LanFailure.identity),
    );
    final device = await pair();
    transport.reply = () => _response(201, {
      ...connected,
      'device_id': deviceId.replaceFirst('0', '1'),
    });
    await expectLater(client.connect(device), _fails(LanFailure.identity));
    final access = await activate();
    transport.reply = () => _response(200, {...status, 'server_id': '0' * 64});
    await expectLater(client.status(access), _fails(LanFailure.identity));
    transport.reply = () => _response(200, {...status, 'api_version': 1.0});
    await expectLater(client.status(access), _fails(LanFailure.protocol));
    transport.reply = () => _response(200, {
      ...grants,
      'capabilities': ['capabilities.read'],
    });
    expect((await client.capabilities(access)).capabilities, [
      'capabilities.read',
    ]);
    transport.reply = () => _response(200, {
      ...grants,
      'capabilities': ['status.read', 'capabilities.read'],
    });
    await expectLater(client.capabilities(access), _fails(LanFailure.protocol));
    transport.reply = () => _response(
      200,
      jsonEncode(grants).replaceFirst('"limits":{', '"limits":{"in_flight":1,'),
    );
    await expectLater(client.capabilities(access), _fails(LanFailure.protocol));
  });

  const errors = {
    400: 'REQUEST_INVALID',
    401: 'UNAUTHORIZED',
    403: 'FORBIDDEN',
    404: 'NOT_FOUND',
    413: 'BODY_TOO_LARGE',
    415: 'UNSUPPORTED_MEDIA_TYPE',
    429: 'RATE_LIMITED',
    431: 'HEADERS_TOO_LARGE',
  };
  for (final entry in errors.entries) {
    test(
      'HTTP ${entry.key} conserva código y request_id sin reintentos',
      () async {
        final id = deviceId.replaceAll('-', '');
        final limited = entry.key == 429;
        transport.reply = () => _response(entry.key, {
          'request_id': id,
          'error_code': entry.value,
        }, extra: limited ? 'Retry-After: 60\r\n' : '');
        await expectLater(
          client.pair(invitation, code),
          throwsA(
            isA<LanHttpException>()
                .having((e) => e.status, 'status', entry.key)
                .having((e) => e.errorCode, 'error', entry.value)
                .having((e) => e.requestId, 'id', id)
                .having(
                  (e) => e.retryAfter,
                  'retry',
                  limited ? const Duration(seconds: 60) : null,
                ),
          ),
        );
        expect(transport.requests, hasLength(1));
      },
    );
  }

  test('Rechaza JSON, UTF-8, estado, cabeceras y marcos ambiguos', () async {
    for (final invalid in [
      _response(201, '{'),
      _response(201, '[]'),
      _response(200, paired),
      _response(301, paired, extra: 'Location: http://$ip/\r\n'),
      _response(201, paired, extra: 'Content-Length: 1\r\n'),
      _response(201, paired, extra: 'Transfer-Encoding: chunked\r\n'),
      _response(201, 'x')..last = 255,
      _response(201, paired, length: 1),
      _response(429, {
        'error_code': 'RATE_LIMITED',
        'request_id': deviceId.replaceAll('-', ''),
      }),
      _response(401, {
        'error_code': 'FORBIDDEN',
        'request_id': deviceId.replaceAll('-', ''),
      }),
    ]) {
      transport.reply = () => invalid;
      await expectLater(
        client.pair(invitation, code),
        _fails(LanFailure.protocol),
      );
    }
  });

  test('Límites declarados y reales, truncamiento, timeout y cierre', () async {
    for (final oversized in [
      _response(201, paired, length: 4097),
      _response(201, 'x' * 4097),
      _response(201, paired, extra: 'X: ${'a' * 8192}\r\n'),
      Uint8List(12289),
    ]) {
      transport.reply = () => oversized;
      await expectLater(
        client.pair(invitation, code),
        _fails(LanFailure.tooLarge),
      );
    }
    for (final truncated in [Uint8List(0), _response(201, '{}', length: 3)]) {
      transport.reply = () => truncated;
      await expectLater(
        client.pair(invitation, code),
        _fails(LanFailure.disconnected),
      );
    }
    transport.reply = () => throw TimeoutException(invite);
    await expectLater(
      client.pair(invitation, code),
      _fails(LanFailure.timeout),
    );
  });

  testWidgets('Acota la espera incluso si el canal no devuelve nada', (
    tester,
  ) async {
    final pending = Completer<Uint8List>();
    transport.reply = () => pending.future;
    final check = expectLater(
      client.pair(invitation, code),
      _fails(LanFailure.timeout),
    );
    await tester.pump(const Duration(seconds: 86));
    await check;
    expect(transport.requests, hasLength(1));
    pending.complete(Uint8List(0));
  });

  test(
    'Impide reconexiones solapadas y libera el turno tras un error',
    () async {
      final device = await pair();
      final pending = Completer<Uint8List>();
      transport.reply = () => pending.future;
      final active = client.connect(device);
      await expectLater(client.connect(device), _fails(LanFailure.busy));
      pending.complete(Uint8List(0));
      await expectLater(active, _fails(LanFailure.disconnected));
      transport.reply = () => _response(201, connected);
      expect((await client.connect(device)).deviceId, deviceId);
    },
  );

  test(
    'Canal simulado transmite parámetros y sanea excepciones y logs',
    () async {
      const channel = MethodChannel('dev.nicobrunaf.castlearq_mobile/lan');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final logs = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'exchange');
        expect(call.arguments['caDer'], station.caDer);
        expect(call.arguments['serverId'], pin);
        expect(call.arguments['ip'], ip);
        expect(call.arguments['port'], port);
        expect(call.arguments['request'], isA<Uint8List>());
        expect(
          call.arguments['expiresAt'],
          invitation.expiresAt.millisecondsSinceEpoch,
        );
        if (call.arguments['approval'] == true) return _response(201, paired);
        throw PlatformException(
          code: 'identity',
          message: deviceToken,
          details: invite,
        );
      });
      final android = LanClient(station, AndroidLanTransport());
      await runZoned(
        () async {
          final device = await android.pair(invitation, code);
          final access = await activate();
          logs.add('$invitation $device $access ${transport.requests.first}');
          try {
            await android.connect(device);
            fail('Se esperaba rechazo');
          } on LanException catch (error) {
            logs.add(error.toString());
            expect(error.failure, LanFailure.identity);
          }
        },
        zoneSpecification: ZoneSpecification(
          print: (_, _, _, line) => logs.add(line),
        ),
      );
      for (final secret in [
        invite,
        deviceToken,
        accessToken,
        code,
        'Authorization',
      ]) {
        expect(logs.join(), isNot(contains(secret)));
      }
    },
  );
}
