part of 'pairing_test.dart';

const _sid = '00000000-0000-4000-8000-000000000002';
const _limits = {
  'context_tokens': 16384,
  'max_message_bytes': 4096,
  'max_tokens': 512,
  'max_turns': 32,
  'operation_timeout_seconds': 240,
};
const _grants = [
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
const _head =
    'HTTP/1.1 200\r\nContent-Type: text/event-stream; charset=utf-8\r\n'
    'Transfer-Encoding: chunked\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n';
const _end = '0\r\n\r\n';

String _chunk(String s) =>
    '${utf8.encode(s).length.toRadixString(16)}\r\n$s\r\n';
String _frame(String name, String id, Map<String, Object> fields) =>
    'event: $name\ndata: ${jsonEncode({'operation_id': id, ...fields})}\n\n';
String _start(String id, int count) =>
    _frame('start', id, {'turn_count_before': count});
String _delta(String id, [String text = '¡Hola 🌎', int seq = 1]) =>
    _frame('delta', id, {'seq': seq, 'text': text, 'provisional': true});
String _commit(String id, int count) => _frame('commit', id, {
  'turn_count': count + 1,
  'last_seq': 1,
  'generated_tokens': 7,
  'finish_reason': 'stop',
});
String _success(String id, int count) =>
    '$_head${_chunk(_start(id, count) + _delta(id) + _commit(id, count))}$_end';
Uint8List _error(int code, String reason) => _wire(code, {
  'error_code': reason,
  'request_id': _uuid.replaceAll('-', ''),
});

class _Runtime extends _Transport implements StreamingLanTransport {
  _Runtime() {
    version = 2;
    respond = (r) => _response(
      201,
      approval: r.awaitsApproval,
      leaf: r.awaitsApproval ? 'AwQ' : null,
      expiry: r.awaitsApproval ? null : _date(accessSeconds),
    );
  }
  int accessSeconds = 600;
  String ref = _opaque();
  String modelName = 'Oferta B';
  Completer<Uint8List>? preparation;
  int? generationLimit;
  String expiry = _date(550);
  Completer<Uint8List>? pendingControl;
  final actions = <String>[];
  final operations = <String>[];
  final events = <RemoteEvent>[];
  List<String> grants = _grants;
  Uint8List? discovery, opening, control, closing;
  FutureOr<Uint8List> Function()? getSession;
  Future<void> Function(String, void Function(Uint8List))? onStream;
  int aborts = 0;
  AndroidLanTransport? channel;
  Map<String, int> limits = _limits;

  @override
  Uint8List resource(bool status) => status
      ? super.resource(true)
      : _wire(200, {
          'capabilities': grants,
          'limits': {'requests_per_minute': 30, 'in_flight': 2},
          'expires_at': expires,
        });

  Uint8List snapshot(
    String status,
    String? outcome, {
    String? id,
    int count = 0,
  }) => _wire(200, {
    'session_id': _sid,
    'status': status,
    'turn_count': count,
    'expires_at': expiry,
    'last_operation': outcome == null
        ? null
        : {'operation_id': id ?? operations.last, 'status': outcome},
  });

  String _check(LanRequest r) {
    final raw = utf8.decode(r.bytes);
    expect(r.certificate, isNotNull);
    expect(raw, contains('Authorization: Bearer $_access\r\n'));
    expect(raw, contains('Accept-Encoding: identity\r\n'));
    expect(
      raw,
      contains(
        r.generates
            ? 'Accept: text/event-stream\r\n'
            : 'Accept: application/json\r\n',
      ),
    );
    final line = raw.split(' HTTP/1.1').first.replaceFirst('/lan/v2/', '');
    actions.add(line);
    return line;
  }

  Map _body(LanRequest r) {
    final raw = utf8.decode(r.bytes);
    final payload = raw.split('\r\n\r\n').last;
    expect(raw, contains('Content-Length: ${utf8.encode(payload).length}\r\n'));
    return jsonDecode(payload) as Map;
  }

  @override
  Future<Uint8List> exchange(LanRequest r) async {
    final raw = utf8.decode(r.bytes);
    if (!raw.contains('/models ') && !raw.contains('/sessions')) {
      return super.exchange(r);
    }
    switch (_check(r)) {
      case 'GET models':
        return discovery ??
            _wire(200, {
              'models': [
                {
                  'display_name': modelName,
                  'model_ref': ref,
                  'limits': _limits,
                },
              ],
            });
      case 'POST sessions':
        expect(r.timeout.inSeconds, 115);
        expect(_body(r), {'model_ref': ref});
        if (preparation != null) return preparation!.future;
        return opening ??
            _wire(201, {
              'session_id': _sid,
              'turn_count': 0,
              'status': 'ready',
              'limits': limits,
              'expires_at': expiry,
            });
      case 'GET sessions/$_sid':
        return getSession == null ? snapshot('ready', 'failed') : getSession!();
      case 'POST sessions/$_sid/cancel':
        expect(_body(r), {'operation_id': operations.last});
        if (pendingControl != null) return pendingControl!.future;
        return control ?? cancelled(false);
      case 'DELETE sessions/$_sid':
        expect(r.timeout.inSeconds, 37);
        return closing ??
            utf8.encode(
              'HTTP/1.1 204\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n',
            );
      default:
        throw StateError('ruta');
    }
  }

  Uint8List cancelled(bool done) => _wire(done ? 200 : 202, {
    'operation_id': operations.last,
    'status': done ? 'cancelled' : 'pending',
    'session_status': done ? 'closed' : 'cancelling',
  });

  @override
  Future<void> stream(LanRequest r, void Function(Uint8List) receive) async {
    expect(_check(r), 'POST sessions/$_sid/turns/stream');
    expect(r.timeout.inSeconds, 265);
    final body = _body(r);
    expect(
      body.keys,
      unorderedEquals(['operation_id', 'prompt', 'max_tokens']),
    );
    final id = body['operation_id'] as String;
    generationLimit = body['max_tokens'] as int;
    expect(
      id,
      matches(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ),
    );
    expect(operations, isNot(contains(id)));
    operations.add(id);
    if (channel != null) return channel!.stream(r, receive);
    if (onStream != null) return onStream!(id, receive);
    for (final byte in utf8.encode(_success(id, operations.length - 1))) {
      receive(Uint8List.fromList([byte]));
    }
  }

  @override
  Future<void> abortStream() async {
    ++aborts;
  }
}

Future<PairingController> _linked(_Runtime net, {bool open = true}) async {
  final platform = _Platform()..qr = _qr({'version': net.version});
  final flow = PairingController(platform, net);
  addTearDown(flow.dispose);
  await flow.restore();
  await flow.scan();
  await flow.confirm(flow.endpoint!);
  expect(flow.stage, PairingStage.connected);
  flow.remote.events.listen(net.events.add);
  await flow.remote.discover();
  if (open) {
    await flow.remote.open(flow.remote.models.single);
    expect(flow.remote.stage, RemoteStage.ready);
  }
  return flow;
}

Future<void> _failed(Future<String> future) =>
    expectLater(future, throwsA(isA<InferenceException>()));

void _remoteCases() {
  if (Platform.environment['M302_CORE'] == '1') {
    test('Despachador Core en memoria con las seis rutas', () async {
      final process = await Process.start('python3', [
        '-B',
        'test/native/check_core_inference.py',
      ]);
      final errors = process.stderr.transform(utf8.decoder).join();
      addTearDown(() async {
        await process.stdin.close();
        expect(await process.exitCode, 0, reason: await errors);
      });
      final n = _Core(process);
      final remote = (await _linked(n)).remote;
      expect(await remote.send('uno'), '¡Bien!');
      expect(await remote.send('dos'), '¡Bien!');
      expect(remote.turnCount, 2);
      await remote.reconcile();
      expect(remote.stage, RemoteStage.ready);
      final pending = _failed(remote.send('esperar'));
      await n.registered.future.timeout(const Duration(seconds: 6));
      await remote.cancel();
      n.release.complete();
      await pending;
      expect(remote.stage, RemoteStage.cancelled);
    });
  }
  group('Inferencia LAN v2', () {
    for (final accepted in [true, false]) {
      test('carrera entre cierre SSE y control pendiente $accepted', () async {
        final n = _Runtime()..pendingControl = Completer<Uint8List>();
        final remote = (await _linked(n)).remote;
        final result = remote.send('turno');
        final checking = accepted
            ? _failed(result)
            : expectLater(result, completion('¡Hola 🌎'));
        final cancelling = remote.cancel();
        await pumpEventQueue();
        expect(n.events.whereType<TurnConfirmed>(), isEmpty);
        n.getSession = () => accepted
            ? n.snapshot('closed', 'cancelled')
            : n.snapshot('ready', 'committed', count: 1);
        n.pendingControl!.complete(
          accepted ? n.cancelled(false) : _error(409, 'OPERATION_CONFLICT'),
        );
        await cancelling;
        await checking;
        await pumpEventQueue();
        expect(n.events.whereType<TurnConfirmed>().length, accepted ? 0 : 1);
        expect(
          n.events.whereType<CancellationConfirmed>().length,
          accepted ? 1 : 0,
        );
        expect(n.actions, contains('GET sessions/$_sid'));
      });
    }

    test(
      'margen de generación insuficiente conserva posibilidad de cierre',
      () async {
        final n = _Runtime()..expiry = _date(230);
        final remote = (await _linked(n)).remote;
        await _failed(remote.send('uno'));
        expect(n.operations, isEmpty);
        await remote.close();
        expect(remote.stage, RemoteStage.closed);
      },
    );

    test('el límite de turnos por minuto conserva la vía de control', () async {
      final n = _Runtime();
      final remote = (await _linked(n)).remote;
      for (var i = 0; i < 6; i++) {
        await remote.send('turno');
      }
      await _failed(remote.send('otro'));
      expect(n.operations.length, 6);
      await remote.close();
      expect(remote.stage, RemoteStage.closed);
    });

    test('GET de otro UUID retira la sesión, no completa el turno', () async {
      final n = _Runtime();
      final remote = (await _linked(n)).remote;
      n.onStream = (id, add) async {};
      n.getSession = () =>
          n.snapshot('ready', 'committed', count: 1, id: _uuid);
      await _failed(remote.send('uno'));
      await pumpEventQueue();
      expect(
        n.events.whereType<SessionLost>().single.reason,
        RemoteProblem.inconsistent,
      );
      expect(n.events.whereType<TurnConfirmed>(), isEmpty);
    });

    test('revocación durante el turno invalida también conectividad', () async {
      final n = _Runtime();
      final flow = await _linked(n);
      n.onStream = (id, add) async => add(_response(401));
      await _failed(flow.remote.send('uno'));
      expect(flow.hasAccess, isFalse);
      expect(flow.stage, PairingStage.linked);
      expect(n.connections, 1);
    });

    testWidgets('la inactividad previa no interrumpe un turno ya admitido', (
      tester,
    ) async {
      final n = _Runtime();
      final flow = await _linked(n);
      await tester.pump(const Duration(seconds: 280));
      final gate = Completer<void>();
      n.onStream = (id, add) async {
        await gate.future;
        add(utf8.encode(_success(id, 0)));
      };
      final result = flow.remote.send('uno');
      await tester.pump(const Duration(seconds: 40));
      gate.complete();
      expect(await result, '¡Hola 🌎');
      flow.suspend();
      await tester.pump(const Duration(minutes: 12));
    });

    test('DELETE sin acuse y aún visible solo permite nuevo cierre', () async {
      final n = _Runtime()..closing = Uint8List(0);
      n.getSession = () => n.snapshot('ready', null);
      final remote = (await _linked(n)).remote;
      await remote.close();
      await remote.reconcile();
      expect(remote.stage, RemoteStage.closeUnconfirmed);
      await _failed(remote.send('uno'));
      n.closing = null;
      await remote.close();
      expect(remote.stage, RemoteStage.closed);
    });

    test('catálogo opaco, continuidad, UTF-8 byte a byte y cierre', () async {
      final n = _Runtime();
      final remote = (await _linked(n, open: false)).remote;
      expect(remote.isSimulated, isFalse);
      expect(remote.stage, RemoteStage.available);
      expect(remote.models.single.name, 'Oferta B');
      final old = remote.models.single;
      await remote.discover();
      await remote.open(old);
      expect(n.actions, ['GET models', 'GET models']);
      await remote.open(remote.models.single);
      await remote.open(remote.models.single);
      expect(
        await remote.generateReply(prompt: '¿Hola?', history: const []),
        '¡Hola 🌎',
      );
      expect(await remote.send('Sigue'), '¡Hola 🌎');
      expect(remote.turnCount, 2);
      await remote.close();
      expect(remote.stage, RemoteStage.closed);
      await pumpEventQueue();
      expect(n.events.whereType<TurnConfirmed>().length, 2);
      expect(n.actions.where((a) => a == 'POST sessions').length, 1);
      expect(n.actions.last, 'DELETE sessions/$_sid');
    });

    for (final (description, code, grants, expected) in [
      (
        'sin models.read',
        200,
        ['capabilities.read', 'status.read'],
        RemoteStage.insufficientPermissions,
      ),
      (
        'lectura parcial',
        200,
        ['capabilities.read', 'models.read', 'status.read'],
        RemoteStage.insufficientPermissions,
      ),
      ('sin acceso', 401, _grants, RemoteStage.unauthorized),
      (
        'permiso o publicación',
        403,
        _grants,
        RemoteStage.unauthorizedOrUnpublished,
      ),
      ('deshabilitada', 404, _grants, RemoteStage.disabled),
      ('sin ofertas', 204, _grants, RemoteStage.empty),
    ]) {
      test('modelos $description', () async {
        final n = _Runtime()..grants = grants;
        if (code != 200) {
          n.discovery = code == 204
              ? _wire(200, {'models': []})
              : _response(code);
        }
        final remote = (await _linked(n, open: false)).remote;
        expect(remote.stage, expected);
        if (remote.models.isNotEmpty) await remote.open(remote.models.single);
        expect(n.actions, isNot(contains('POST sessions')));
      });
    }
    test('v1 no envía inferencia', () async {
      final n = _Runtime()
        ..version = 1
        ..grants = ['capabilities.read', 'status.read']
        ..respond = (r) => _response(201, approval: r.awaitsApproval);
      final remote = (await _linked(n, open: false)).remote;
      expect(remote.stage, RemoteStage.incompatible);
      expect(n.actions, isEmpty);
    });

    test(
      'start y borrador llegan antes de cierre, confirmación solo al final',
      () async {
        final n = _Runtime();
        final remote = (await _linked(n)).remote;
        final gate = Completer<void>();
        n.onStream = (id, add) async {
          add(utf8.encode(_success(id, 0).split(_end).first));
          await gate.future;
          add(utf8.encode(_end));
        };
        final result = remote.send('uno');
        await pumpEventQueue();
        expect(remote.stage, RemoteStage.generating);
        expect(n.events.whereType<TurnStarted>().length, 1);
        expect(n.events.whereType<ProvisionalDelta>().single.text, '¡Hola 🌎');
        expect(n.events.whereType<TurnConfirmed>(), isEmpty);
        await _failed(remote.send('dos'));
        gate.complete();
        expect(await result, '¡Hola 🌎');
        expect(remote.turnCount, 1);
      },
    );

    for (final (name, mutate) in <(String, String Function(String, String))>[
      ('start repetido', (s, id) => _start(id, 0) + s),
      ('inicio ausente', (s, id) => s.replaceFirst(_start(id, 0), '')),
      ('contador previo', (s, id) => s.replaceFirst('before":0', 'before":1')),
      ('identidad', (s, id) => s.replaceFirst(id, _uuid)),
      ('seq', (s, id) => s.replaceFirst('"seq":1', '"seq":2')),
      (
        'JSON duplicado',
        (s, id) => s.replaceFirst('"seq":1', '"seq":1,"seq":1'),
      ),
      ('provisional', (s, id) => s.replaceFirst('true', 'false')),
      ('last_seq', (s, id) => s.replaceFirst('last_seq":1', 'last_seq":0')),
      ('tokens', (s, id) => s.replaceFirst('tokens":7', 'tokens":33')),
      (
        'contador final',
        (s, id) => s.replaceFirst('turn_count":1', 'turn_count":1.0'),
      ),
      ('sin texto', (s, id) => s.replaceFirst('¡Hola 🌎', '  ')),
      ('terminal doble', (s, id) => s + _commit(id, 0)),
      (
        'evento desconocido',
        (s, id) => s.replaceFirst('event: delta', 'event: extra'),
      ),
      ('sin terminal', (s, id) => s.replaceFirst(_commit(id, 0), '')),
      (
        'error',
        (s, id) =>
            _start(id, 0) +
            _frame('error', id, {
              'committed': false,
              'error_code': 'EXECUTION_FAILED',
            }),
      ),
      ('trama >32KiB', (s, id) => 'x' * 32769),
      ('delta >4096', (s, id) => s.replaceFirst('¡Hola 🌎', 'á' * 2049)),
    ]) {
      test('descarta y concilia $name', () async {
        final n = _Runtime();
        final remote = (await _linked(n)).remote;
        n.onStream = (id, add) async {
          final body = mutate(_start(id, 0) + _delta(id) + _commit(id, 0), id);
          add(utf8.encode('$_head${_chunk(body)}$_end'));
        };
        await _failed(remote.send('turno'));
        await pumpEventQueue();
        expect(remote.stage, RemoteStage.ready);
        expect(n.actions.last, 'GET sessions/$_sid');
        expect(n.operations.length, 1);
        expect(n.events.whereType<TurnConfirmed>(), isEmpty);
      });
    }
    for (final (name, wire) in <(String, List<int> Function(String))>[
      ('EOF parcial', (id) => utf8.encode(_success(id, 0).split(_end).first)),
      ('después del cierre', (id) => utf8.encode('${_success(id, 0)}x')),
      (
        'UTF-8 roto',
        (id) => [
          ...utf8.encode('${_head}4\r\n'),
          255,
          255,
          10,
          10,
          ...utf8.encode('\r\n$_end'),
        ],
      ),
      (
        'sin chunked',
        (id) => utf8.encode(_success(id, 0).replaceFirst('chunked', 'gzip')),
      ),
      (
        'Content-Length',
        (id) => utf8.encode(
          _success(id, 0).replaceFirst(
            'Transfer-Encoding',
            'Content-Length: 1\r\nTransfer-Encoding',
          ),
        ),
      ),
      ('más de 1 MiB', (id) => utf8.encode('${_head}100001\r\n')),
    ]) {
      test('HTTP $name, GET comprometido sin reproducción', () async {
        final n = _Runtime();
        final remote = (await _linked(n)).remote;
        n.onStream = (id, add) async => add(Uint8List.fromList(wire(id)));
        n.getSession = () => n.snapshot('ready', 'committed', count: 1);
        await _failed(remote.send('turno'));
        await pumpEventQueue();
        expect(remote.stage, RemoteStage.lost);
        expect(n.actions.last, 'DELETE sessions/$_sid');
        expect(
          n.events.whereType<SessionLost>().single.reason,
          RemoteProblem.missingReply,
        );
        expect(n.events.whereType<TurnConfirmed>(), isEmpty);
        expect(n.operations.length, 1);
      });
    }

    for (final type in ['202', '200', '409', 'corte']) {
      test('cancelar antes del primer delta con $type', () async {
        final n = _Runtime();
        final remote = (await _linked(n)).remote;
        final gate = Completer<void>();
        n.onStream = (id, add) async {
          await gate.future;
          add(utf8.encode(_success(id, 0)));
        };
        final result = _failed(remote.send('uno'));
        expect(remote.stage, RemoteStage.waiting);
        if (type == '200') n.control = n.cancelled(true);
        if (type == '409') n.control = _error(409, 'OPERATION_CONFLICT');
        if (type == 'corte') n.control = Uint8List(0);
        n.getSession = () => type == '409'
            ? n.snapshot('ready', 'committed', count: 1)
            : n.snapshot('cancelling', 'pending');
        await remote.cancel();
        if (type == '202' || type == 'corte') {
          expect(remote.stage, RemoteStage.cancelling);
          await pumpEventQueue();
          expect(n.events.whereType<CancellationConfirmed>(), isEmpty);
          await _failed(remote.send('otro'));
          n.getSession = () => n.snapshot('closed', 'cancelled');
          await remote.reconcile();
        }
        gate.complete();
        await result;
        await pumpEventQueue();
        expect(
          remote.stage,
          type == '409' ? RemoteStage.lost : RemoteStage.cancelled,
        );
        expect(
          n.events.whereType<CancellationConfirmed>().length,
          type == '409' ? 0 : 1,
        );
        expect(n.actions.last, 'DELETE sessions/$_sid');
        expect(n.aborts, 1);
        expect(n.events.whereType<TurnConfirmed>(), isEmpty);
      });
    }

    test(
      'Wi-Fi conserva acceso, GET antes de revalidar, lector tardío descartado',
      () async {
        final n = _Runtime();
        final flow = await _linked(n);
        final gate = Completer<void>();
        n.onStream = (id, add) async {
          await gate.future;
          add(utf8.encode(_success(id, 0)));
        };
        final result = _failed(flow.remote.send('uno'));
        await flow.reconnect();
        expect(flow.stage, PairingStage.connected);
        flow.networkChanged(false);
        expect(flow.hasAccess, isTrue);
        expect(flow.remote.stage, RemoteStage.interrupted);
        n.getSession = () => n.snapshot('generating', 'running');
        await flow.reconnect();
        expect(flow.stage, PairingStage.unavailable);
        n.getSession = () => n.snapshot('ready', 'failed');
        await flow.reconnect();
        expect(flow.stage, PairingStage.connected);
        gate.complete();
        await result;
        expect(flow.remote.stage, RemoteStage.ready);
        expect(n.connections, 1);
        expect(n.operations.length, 1);
        expect(n.events.whereType<TurnConfirmed>(), isEmpty);
      },
    );

    for (final code in [401, 403, 404]) {
      test('revocación, retirada o reinicio con $code retira sid', () async {
        final n = _Runtime();
        final remote = (await _linked(n)).remote;
        n.onStream = (id, add) async {};
        n.getSession = () => _response(code);
        await _failed(remote.send('uno'));
        await _failed(remote.send('dos'));
        await pumpEventQueue();
        expect(remote.limits, isNull);
        expect(n.operations.length, 1);
        expect(n.events.whereType<SessionLost>().length, 1);
      });
    }

    test('cambiar el acceso invalida incluso en reposo', () async {
      final n = _Runtime();
      final flow = await _linked(n);
      await flow.remote.send('uno');
      await flow.reconnect();
      expect(flow.remote.turnCount, 1);
      await flow.replaceAccess();
      expect(n.connections, 2);
      expect(flow.remote.limits, isNull);
      expect(flow.remote.models, isEmpty);
      await _failed(flow.remote.send('dos'));
      expect(
        n.events.whereType<SessionLost>().single.reason,
        RemoteProblem.accessReplaced,
      );
      expect(n.events.whereType<TurnConfirmed>().length, 1);
    });

    test('límites efectivos, bytes UTF-8 y JSON escapado', () async {
      final n = _Runtime()
        ..limits = {..._limits, 'max_tokens': 9, 'max_turns': 1};
      final remote = (await _linked(n)).remote;
      for (final text in ['', '  ', 'á' * 2049, '\u0000' * 4096, '\ud800']) {
        await _failed(remote.send(text));
      }
      await _failed(remote.send('uno', maxTokens: 10));
      expect(n.operations, isEmpty);
      expect(await remote.send('uno'), '¡Hola 🌎');
      await _failed(remote.send('dos'));
      expect(n.operations.length, 1);
    });

    test('422 sin intento registrado admite ajuste explícito', () async {
      final n = _Runtime();
      final remote = (await _linked(n)).remote;
      n.onStream = (id, add) async => add(_error(422, 'BUDGET_EXCEEDED'));
      n.getSession = () => n.snapshot('ready', null);
      await _failed(remote.send('uno'));
      expect(remote.stage, RemoteStage.ready);
      n.onStream = (id, add) async => add(utf8.encode(_success(id, 0)));
      expect(await remote.send('otro'), '¡Hola 🌎');
      expect(n.operations.length, 2);
    });

    test('apertura sin 201 bloquea repetición ciega', () async {
      final n = _Runtime()..opening = Uint8List(0);
      final flow = await _linked(n, open: false);
      final remote = flow.remote;
      await remote.open(remote.models.single);
      expect(remote.stage, RemoteStage.openingUnconfirmed);
      await remote.open(remote.models.single);
      expect(n.actions.length, 2);
      await flow.replaceAccess();
      expect(remote.stage, RemoteStage.idle);
    });

    test('margen de apertura insuficiente', () async {
      final n = _Runtime()..accessSeconds = 89;
      final remote = (await _linked(n, open: false)).remote;
      await remote.open(remote.models.single);
      expect(n.actions, ['GET models']);
    });

    test('429 respeta Retry-After y detiene consultas', () async {
      final n = _Runtime();
      final remote = (await _linked(n)).remote;
      n.onStream = (id, add) async => add(
        utf8.encode(
          utf8.decode(_response(429)).replaceFirst('After: 60', 'After: 125'),
        ),
      );
      await _failed(remote.send('uno'));
      await _failed(remote.send('dos'));
      await pumpEventQueue();
      expect(n.operations.length, 1);
      expect(
        n.events.whereType<RemoteFailure>().first.retryAfter,
        const Duration(seconds: 125),
      );
    });

    test('limpieza incierta bloquea reutilización', () async {
      final n = _Runtime()..closing = _error(503, 'CLEANUP_UNCONFIRMED');
      final remote = (await _linked(n)).remote;
      await remote.close();
      expect(remote.stage, RemoteStage.cleanupUnconfirmed);
      await _failed(remote.send('uno'));
      expect(n.operations, isEmpty);
    });

    testWidgets('caduca por inactividad sin prolongar con GET', (tester) async {
      final n = _Runtime();
      final flow = await _linked(n);
      await tester.pump(const Duration(seconds: 290));
      n.getSession = () => n.snapshot('ready', null);
      await flow.remote.reconcile();
      await tester.pump(const Duration(seconds: 11));
      expect(flow.remote.stage, RemoteStage.expired);
      await _failed(flow.remote.send('uno'));
      flow.suspend();
      await tester.pump(const Duration(minutes: 12));
    });

    testWidgets('plazo absoluto sin exigir delta periódico', (tester) async {
      final n = _Runtime();
      final flow = await _linked(n);
      final gate = Completer<void>();
      n.onStream = (id, add) => gate.future;
      final result = _failed(flow.remote.send('uno'));
      await tester.pump(const Duration(seconds: 40));
      expect(flow.remote.stage, RemoteStage.waiting);
      await tester.pump(const Duration(seconds: 226));
      await result;
      expect(n.aborts, 1);
      expect(
        n.events.whereType<RemoteFailure>().first.problem,
        RemoteProblem.timeout,
      );
      expect(n.operations.length, 1);
      gate.complete();
      flow.suspend();
      await tester.pump(const Duration(minutes: 12));
    });
    test('canal Android separa lector, dueño y acuses de fragmentos', () async {
      const base = 'dev.nicobrunaf.castlearq_mobile';
      const reader = MethodChannel('$base/lan_stream');
      const codec = StandardMethodCodec();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final net = _Runtime()..channel = AndroidLanTransport();
      final remote = (await _linked(net)).remote;
      messenger.setMockMethodCallHandler(reader, (call) async {
        final args = call.arguments as Map;
        final owner = args['id'] as int;
        expect(args['alias'], isNotNull);
        expect(args['leaf'], isA<Uint8List>());
        final wire = utf8.encode(_success(net.operations.single, 0));
        Future<Object?> fragment(int id, Uint8List bytes) async {
          final ack = Completer<Object?>();
          await messenger.handlePlatformMessage(
            '$base/lan_fragments',
            codec.encodeMethodCall(MethodCall('bytes', [id, bytes])),
            (reply) => ack.complete(codec.decodeEnvelope(reply!)),
          );
          return ack.future;
        }

        expect(await fragment(owner - 1, wire), false);
        expect(await fragment(owner, wire.sublist(0, wire.length - 5)), true);
        expect(remote.stage, RemoteStage.generating);
        expect(await fragment(owner, wire.sublist(wire.length - 5)), true);
        return Uint8List(0);
      });
      addTearDown(() => messenger.setMockMethodCallHandler(reader, null));
      expect(await remote.send('prueba'), '¡Hola 🌎');
    });

    test('reconciliar una sesión fallida no confirma cancelación', () async {
      final n = _Runtime();
      final remote = (await _linked(n)).remote;
      n.onStream = (id, add) async => add(
        utf8.encode(
          '$_head${_chunk(_start(id, 0) + _frame('error', id, {'committed': false, 'error_code': 'CANCELLED'}))}$_end',
        ),
      );
      n.getSession = () => n.snapshot('failed', 'failed');
      await _failed(remote.send('uno'));
      await pumpEventQueue();
      expect(remote.stage, RemoteStage.lost);
      expect(n.events.whereType<CancellationConfirmed>(), isEmpty);
    });

    test('DELETE sin acuse seguido de 404 no acredita cierre', () async {
      final n = _Runtime()
        ..closing = Uint8List(0)
        ..getSession = () => _response(404);
      final remote = (await _linked(n)).remote;
      await remote.close();
      expect(remote.stage, RemoteStage.lost);
      expect(n.actions.last, 'GET sessions/$_sid');
    });

    test('paso a segundo plano cancela y cierra antes de revalidar', () async {
      final n = _Runtime();
      final flow = await _linked(n);
      final gate = Completer<void>();
      n.onStream = (id, add) => gate.future;
      final result = _failed(flow.remote.send('uno'));
      n.control = n.cancelled(true);
      flow.suspend();
      await flow.resume();
      gate.complete();
      await result;
      expect(n.actions.last, 'DELETE sessions/$_sid');
      expect(n.operations.length, 1);
      expect(flow.stage, PairingStage.connected);
    });
  });
}

/// Contraste opcional contra el despachador de Core. Solo se pasan la ruta y
/// el JSON de prueba. Los encabezados de autorización nunca salen del doble.
class _Core extends _Runtime {
  _Core(this.process);
  final Process process;
  late final _lines = StreamIterator(
    process.stdout.transform(utf8.decoder).transform(const LineSplitter()),
  );
  final registered = Completer<void>();
  final release = Completer<void>();

  Future<List> request(LanRequest r) async {
    final raw = utf8.decode(r.bytes);
    final line = raw.split('\r\n').first.split(' ');
    final body = raw.split('\r\n\r\n').last;
    process.stdin.writeln(
      jsonEncode([line[0], line[1], body.isEmpty ? {} : jsonDecode(body)]),
    );
    if (!await _lines.moveNext()) throw StateError('Core no entregó el vector');
    return jsonDecode(_lines.current) as List;
  }

  @override
  Future<Uint8List> exchange(LanRequest r) async {
    final raw = utf8.decode(r.bytes);
    if (!raw.contains('/models ') && !raw.contains('/sessions')) {
      return super.exchange(r);
    }
    final result = await request(r);
    if (result.first == 204) {
      return utf8.encode(
        'HTTP/1.1 204\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n',
      );
    }
    return _wire(result.first as int, result.last as Object);
  }

  @override
  Future<void> stream(LanRequest r, void Function(Uint8List) receive) async {
    final result = await request(r);
    if (result.last == null) {
      registered.complete();
      return release.future;
    }
    receive(utf8.encode('$_head${_chunk(result.last as String)}$_end'));
  }
}
