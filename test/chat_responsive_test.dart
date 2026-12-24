import 'dart:async';

import 'package:castlearq_mobile/src/features/chat/domain/inference_provider.dart';
import 'package:castlearq_mobile/src/features/chat/domain/message.dart';
import 'package:castlearq_mobile/src/features/chat/infrastructure/mock_inference_provider.dart';
import 'package:castlearq_mobile/src/features/chat/presentation/chat_screen.dart';
import 'package:castlearq_mobile/src/features/home/home_screen.dart';
import 'package:castlearq_mobile/src/features/settings/application/theme_controller.dart';
import 'package:castlearq_mobile/src/features/settings/presentation/appearance_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _GatedProvider implements InferenceProvider {
  Completer<String>? gate;

  @override
  bool get isSimulated => true;

  @override
  Future<String> generateReply({
    required String prompt,
    required List<Message> history,
  }) {
    return gate?.future ?? Future<String>.value('Respuesta simulada: falsa.');
  }
}

void main() {
  void useSize(WidgetTester tester, double width, double height) {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = Size(width, height);
    addTearDown(tester.view.reset);
  }

  Future<void> pumpChat(
    WidgetTester tester, {
    InferenceProvider? provider,
    double textScale = 1.0,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: ChatScreen(
          provider: provider ?? MockInferenceProvider(delay: Duration.zero),
          themeController: ThemeController(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> sendText(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Enviar'));
    await tester.pumpAndSettle();
  }

  void expectNoOverflow(WidgetTester tester) {
    final error = tester.takeException();
    if (error != null) {
      debugPrint('OVERFLOW: $error');
      for (final d in (error as FlutterError).diagnostics) {
        debugPrint('DIAG: $d');
      }
    }
    expect(error, isNull);
  }

  testWidgets('320x568: empty state renders without overflow', (tester) async {
    useSize(tester, 320, 568);
    await pumpChat(tester);

    expect(find.text('Aún no hay conversaciones'), findsOneWidget);
    expect(find.text('Workstation: Desconectado'), findsOneWidget);
    expectNoOverflow(tester);
  });

  testWidgets('320x568: a long message and reply render without overflow', (
    tester,
  ) async {
    useSize(tester, 320, 568);
    await pumpChat(tester);

    await sendText(
      tester,
      'Mensaje largo de prueba para comprobar el ancho de la burbuja '
      'en pantallas pequeñas y que el texto se envuelve correctamente.',
    );

    expect(find.text('Respuesta simulada'), findsOneWidget);
    expectNoOverflow(tester);
  });

  testWidgets('412x915: send and reply render without overflow', (
    tester,
  ) async {
    useSize(tester, 412, 915);
    await pumpChat(tester);

    await sendText(tester, 'Hola');

    expect(find.text('Hola'), findsOneWidget);
    expect(find.text('Respuesta simulada'), findsOneWidget);
    expectNoOverflow(tester);
  });

  testWidgets(
    '320x568 with text scale 2.0: typing indicator does not overflow',
    (tester) async {
      useSize(tester, 320, 568);
      final provider = _GatedProvider()..gate = Completer<String>();
      await pumpChat(tester, provider: provider, textScale: 2.0);

      await tester.enterText(find.byType(TextField), 'Hola');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Enviar'));
      await tester.pump();

      expect(find.text('Generando respuesta simulada…'), findsOneWidget);
      // Accesibilidad: el indicador es anunciable por lectores de pantalla.
      // El árbol de semántica no se construye hasta habilitarlo.
      final semanticsHandle = tester.ensureSemantics();
      await tester.pump();
      // El nodo de texto anuncia la etiqueta sin la elipsis visual.
      expect(
        tester.getSemantics(find.text('Generando respuesta simulada…')),
        matchesSemantics(label: 'Generando respuesta simulada'),
      );
      expectNoOverflow(tester);
      semanticsHandle.dispose();

      provider.gate!.complete('Respuesta simulada: falsa.');
      await tester.pumpAndSettle();
      expect(find.text('Respuesta simulada: falsa.'), findsOneWidget);
      expectNoOverflow(tester);
    },
  );

  testWidgets(
    '412x915 with text scale 2.0: empty state and send do not overflow',
    (tester) async {
      useSize(tester, 412, 915);
      await pumpChat(tester, textScale: 2.0);

      expect(find.text('Aún no hay conversaciones'), findsOneWidget);
      expectNoOverflow(tester);

      await sendText(tester, 'Hola');
      expect(find.text('Respuesta simulada'), findsOneWidget);
      expectNoOverflow(tester);
    },
  );

  testWidgets('320x568: error banner and retry render without overflow', (
    tester,
  ) async {
    useSize(tester, 320, 568);
    await pumpChat(
      tester,
      provider: MockInferenceProvider(
        delay: Duration.zero,
        failuresBeforeSuccess: 1,
      ),
    );

    await sendText(tester, 'Hola');

    expect(
      find.text('No se pudo obtener una respuesta. Inténtalo de nuevo.'),
      findsOneWidget,
    );
    expect(find.text('Reintentar'), findsOneWidget);
    expectNoOverflow(tester);

    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Hola'), findsOneWidget);
    expect(find.text('Respuesta simulada'), findsOneWidget);
    expectNoOverflow(tester);
  });

  testWidgets(
    '320x568: composer targets are at least 48dp and actions are labelled',
    (tester) async {
      useSize(tester, 320, 568);
      await pumpChat(tester);

      expect(find.byTooltip('Workstation'), findsOneWidget);
      expect(find.byTooltip('Apariencia'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Hola');
      await tester.pump();
      final sendSize = tester.getSize(
        find.widgetWithText(FilledButton, 'Enviar'),
      );
      expect(sendSize.height, greaterThanOrEqualTo(48));
      expect(sendSize.width, greaterThanOrEqualTo(48));
      expectNoOverflow(tester);
    },
  );

  testWidgets(
    '412x915: navigation to workstation and appearance, back restores chat',
    (tester) async {
      useSize(tester, 412, 915);
      await pumpChat(tester);
      await sendText(tester, 'Hola');

      await tester.tap(find.byTooltip('Workstation'));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expectNoOverflow(tester);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Hola'), findsOneWidget);

      await tester.tap(find.byTooltip('Apariencia'));
      await tester.pumpAndSettle();
      expect(find.byType(AppearanceScreen), findsOneWidget);
      expectNoOverflow(tester);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Hola'), findsOneWidget);
      expect(find.text('Respuesta simulada'), findsOneWidget);
      expectNoOverflow(tester);
    },
  );

  testWidgets(
    '320x568 with text scale 2.0: appearance screen does not overflow',
    (tester) async {
      useSize(tester, 320, 568);
      final controller = ThemeController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(2.0)),
            child: child!,
          ),
          home: AppearanceScreen(themeController: controller),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sistema'), findsOneWidget);
      expect(find.text('Claro'), findsOneWidget);
      expect(find.text('Oscuro'), findsOneWidget);
      expectNoOverflow(tester);

      await tester.tap(find.text('Oscuro'));
      await tester.pumpAndSettle();
      expect(controller.themeMode, ThemeMode.dark);
      expectNoOverflow(tester);
    },
  );
}
