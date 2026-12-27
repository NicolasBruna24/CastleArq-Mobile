part of 'pairing_test.dart';

void _realChatCases() {
  group('Chat real integrado', () {
    Future<PairingController> pump(
      WidgetTester tester,
      _Runtime net, {
      bool linked = true,
      double scale = 1,
    }) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final platform = _Platform()..qr = _qr({'version': net.version});
      final flow = PairingController(platform, net);
      if (linked) {
        await flow.restore();
        await flow.scan();
        await flow.confirm(flow.endpoint!);
      }
      final theme = ThemeController();
      addTearDown(theme.dispose);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: ChatScreen(
            provider: MockInferenceProvider(delay: Duration.zero),
            themeController: theme,
            createPairing: () => flow,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return flow;
    }

    Future<void> tap(WidgetTester tester, String text) async {
      final item = find.text(text).last;
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    Future<void> mode(WidgetTester tester, [bool real = true]) async {
      await tester.tap(find.byTooltip('Modo de chat'));
      await tester.pumpAndSettle();
      await tap(tester, real ? 'Chat real' : 'Demostración local');
    }

    Future<void> send(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump();
      await tap(tester, 'Enviar');
    }

    Future<void> finish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }

    testWidgets(
      'modo explícito, catálogo, continuidad y conversaciones separadas',
      (tester) async {
        final net = _Runtime();
        await pump(tester, net);
        await send(tester, 'solo demo');
        expect(net.actions, isEmpty);
        await mode(tester);
        expect(find.text('solo demo'), findsNothing);
        expect(find.text('Oferta B'), findsOneWidget);
        expect(find.textContaining('16384 tokens'), findsOneWidget);
        expect(net.operations, isEmpty);
        await tap(tester, 'Abrir sesión');
        expect(find.text('Máx. 32 tokens'), findsOneWidget);
        await send(tester, 'primero');
        await send(tester, 'segundo');
        expect(find.textContaining('2 de 32 turnos'), findsOneWidget);
        expect(net.actions.where((e) => e == 'POST sessions'), hasLength(1));
        await tap(tester, 'Cerrar sesión');
        expect(find.textContaining('Sesión cerrada'), findsOneWidget);
        await mode(tester, false);
        expect(find.text('solo demo'), findsOneWidget);
        expect(find.text('Respuesta simulada'), findsOneWidget);
        expect(find.text('segundo'), findsNothing);
        await finish(tester);
      },
    );

    for (final item in [
      'desconectada',
      'v1',
      'permisos',
      'deshabilitada',
      'vacío',
      '403',
    ]) {
      testWidgets('disponibilidad $item', (tester) async {
        final net = _Runtime();
        final expected = switch (item) {
          'desconectada' => 'Workstation: Desconectado',
          'v1' => 'LAN v1 solo permite',
          'permisos' => 'Permisos insuficientes',
          'deshabilitada' => 'inferencia está deshabilitada',
          '403' => 'Chat no autorizado o sin publicación',
          _ => 'no tiene modelos publicados',
        };
        if (item == 'v1') {
          net.version = 1;
          net.respond = (r) => _response(201, approval: r.awaitsApproval);
        }
        if (item == 'permisos' || item == 'v1') {
          net.grants = ['capabilities.read', 'status.read'];
        }
        if (item == 'deshabilitada') net.discovery = _response(404);
        if (item == '403') net.discovery = _response(403);
        if (item == 'vacío') net.discovery = _wire(200, {'models': []});
        await pump(tester, net, linked: item != 'desconectada');
        await mode(tester);
        expect(find.textContaining(expected), findsOneWidget);
        expect(find.text('Abrir sesión'), findsNothing);
        expect(
          tester.widget<TextField>(find.byType(TextField)).enabled,
          isFalse,
        );
        await finish(tester);
      });
    }

    testWidgets('esperas largas y texto provisional hasta cierre HTTP', (
      tester,
    ) async {
      final net = _Runtime()..preparation = Completer<Uint8List>();
      await pump(tester, net);
      await mode(tester);
      await tap(tester, 'Abrir sesión');
      await tester.pump(const Duration(seconds: 40));
      expect(find.textContaining('Abriendo sesión'), findsOneWidget);
      expect(find.text('Detener'), findsNothing);
      net.preparation!.complete(
        _wire(201, {
          'session_id': _sid,
          'turn_count': 0,
          'status': 'ready',
          'limits': _limits,
          'expires_at': net.expiry,
        }),
      );
      await tester.pumpAndSettle();
      final gate = Completer<void>();
      late void Function(Uint8List) append;
      net.onStream = (id, add) async {
        append = add;
        await gate.future;
      };
      await send(tester, 'pregunta');
      await tester.pump(const Duration(seconds: 40));
      expect(find.textContaining('Esperando respuesta'), findsOneWidget);
      expect(find.text('Detener'), findsOneWidget);
      final id = net.operations.single;
      append(utf8.encode('$_head${_chunk(_start(id, 0) + _delta(id))}'));
      await tester.pumpAndSettle();
      expect(find.text('Respuesta provisional'), findsOneWidget);
      expect(find.text('¡Hola 🌎'), findsOneWidget);
      append(utf8.encode(_chunk(_commit(id, 0))));
      await tester.pump();
      expect(find.text('Respuesta confirmada'), findsNothing);
      append(utf8.encode(_end));
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Respuesta confirmada'), findsOneWidget);
      expect(find.text('Mensaje pendiente'), findsNothing);
      await finish(tester);
    });

    testWidgets(
      'detener no confirma 202, GET confirma y descarta el borrador',
      (tester) async {
        final net = _Runtime();
        await pump(tester, net);
        await mode(tester);
        await tap(tester, 'Abrir sesión');
        final gate = Completer<void>();
        net.onStream = (id, add) async {
          add(
            utf8.encode(
              '$_head${_chunk(_start(id, 0) + _delta(id, 'parcial'))}',
            ),
          );
          await gate.future;
        };
        net.getSession = () => net.snapshot('cancelling', 'pending');
        await send(tester, 'genera');
        await tap(tester, 'Detener');
        expect(find.textContaining('Detención pendiente'), findsOneWidget);
        expect(find.text('parcial'), findsNothing);
        gate.complete();
        net.getSession = () => net.snapshot('closed', 'cancelled');
        await tap(tester, 'Comprobar estado');
        expect(find.textContaining('Detención confirmada'), findsOneWidget);
        expect(net.operations, hasLength(1));
        await finish(tester);
      },
    );

    testWidgets(
      'Wi-Fi y turno confirmado irrecuperable conservan solo el anterior',
      (tester) async {
        final net = _Runtime();
        final flow = await pump(tester, net);
        await mode(tester);
        await tap(tester, 'Abrir sesión');
        await send(tester, 'confirmado');
        final gate = Completer<void>();
        net.onStream = (id, add) => gate.future;
        await send(tester, 'incierto');
        flow.networkChanged(false);
        gate.complete();
        await tester.pumpAndSettle();
        expect(find.textContaining('Resultado incierto'), findsOneWidget);
        net.getSession = () => net.snapshot('ready', 'committed', count: 2);
        await tap(tester, 'Reconectar');
        expect(find.textContaining('no se pudo recuperar'), findsOneWidget);
        expect(find.text('confirmado'), findsOneWidget);
        expect(find.text('incierto'), findsNothing);
        expect(net.operations, hasLength(2));
        await finish(tester);
      },
    );

    testWidgets('presupuesto efectivo, mensaje, cierre y cambio de modelo', (
      tester,
    ) async {
      final net = _Runtime()
        ..limits = {..._limits, 'max_tokens': 48, 'max_message_bytes': 8};
      await pump(tester, net);
      await mode(tester);
      await tap(tester, 'Abrir sesión');
      await tap(tester, 'Máx. 32 tokens');
      final input = find.byType(TextField).last;
      for (final bad in ['0', '49', '-2']) {
        await tester.enterText(input, bad);
        await tester.pump();
        expect(find.text('Valor fuera del intervalo'), findsOneWidget);
      }
      await tester.enterText(input, '41');
      await tester.pump();
      await tap(tester, 'Aplicar');
      await tester.enterText(find.byType(TextField), 'ááááá');
      await tester.pump();
      expect(find.text('Máximo 8 bytes'), findsOneWidget);
      await send(tester, 'texto');
      expect(net.generationLimit, 41);
      await tap(tester, 'Cerrar sesión');
      net.ref = _opaque();
      net.modelName = 'Otro modelo';
      await tap(tester, 'Nueva conversación');
      await tap(tester, 'Abrir sesión');
      expect(find.text('Otro modelo'), findsOneWidget);
      expect(find.text('texto'), findsNothing);
      expect(net.actions.last, 'POST sessions');
      await finish(tester);
    });

    testWidgets('lector de pantalla y texto ampliado en el selector', (
      tester,
    ) async {
      final net = _Runtime();
      await pump(tester, net, scale: 1.7);
      await mode(tester);
      expect(tester.takeException(), isNull);
      await tap(tester, 'Abrir sesión');
      expect(find.bySemanticsLabel('Cerrar sesión'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await finish(tester);
    });
  });
}
