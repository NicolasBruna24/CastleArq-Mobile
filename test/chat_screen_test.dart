import 'dart:async';

import 'package:castlearq_mobile/src/features/chat/domain/inference_provider.dart';
import 'package:castlearq_mobile/src/features/chat/domain/message.dart';
import 'package:castlearq_mobile/src/features/chat/infrastructure/mock_inference_provider.dart';
import 'package:castlearq_mobile/src/features/chat/presentation/chat_screen.dart';
import 'package:castlearq_mobile/src/features/settings/application/theme_controller.dart';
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
  Future<void> pumpChat(
    WidgetTester tester, {
    InferenceProvider? provider,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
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

  testWidgets('shows the empty state and the disconnected banner', (
    tester,
  ) async {
    await pumpChat(tester);

    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Aún no hay conversaciones'), findsOneWidget);
    expect(find.text('Workstation: Desconectado'), findsOneWidget);
    expect(
      find.text(
        'Modo demostración local — Respuestas simuladas, sin '
        'modelo ni conexión.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('send is disabled with empty or whitespace-only text', (
    tester,
  ) async {
    await pumpChat(tester);

    FilledButton sendButton() {
      return tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Enviar'),
      );
    }

    expect(sendButton().onPressed, isNull);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    expect(sendButton().onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'Hola');
    await tester.pump();
    expect(sendButton().onPressed, isNotNull);
  });

  testWidgets('a valid send shows the user message and a simulated reply', (
    tester,
  ) async {
    await pumpChat(tester);

    await sendText(tester, 'Hola');

    expect(find.text('Hola'), findsOneWidget);
    expect(find.text('Respuesta simulada'), findsOneWidget);
    expect(
      find.text(
        'Respuesta simulada: este es un texto de demostración local, '
        'no es una respuesta de un modelo.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('shows the typing indicator while the provider is pending', (
    tester,
  ) async {
    final provider = _GatedProvider()..gate = Completer<String>();
    await pumpChat(tester, provider: provider);

    await tester.enterText(find.byType(TextField), 'Hola');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Enviar'));
    await tester.pump();

    expect(find.text('Generando respuesta simulada…'), findsOneWidget);

    provider.gate!.complete('Respuesta simulada: falsa.');
    await tester.pumpAndSettle();

    expect(find.text('Generando respuesta simulada…'), findsNothing);
    expect(find.text('Respuesta simulada: falsa.'), findsOneWidget);
  });

  testWidgets(
    'an error shows the banner and retry recovers without duplicating',
    (tester) async {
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

      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(find.text('Hola'), findsOneWidget);
      expect(
        find.text(
          'Respuesta simulada: este es un texto de demostración local, '
          'no es una respuesta de un modelo.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'going back from the workstation screen restores the conversation',
    (tester) async {
      await pumpChat(tester);
      await sendText(tester, 'Hola');

      await tester.tap(find.byTooltip('Workstation'));
      await tester.pumpAndSettle();
      expect(find.text('Conectar una workstation'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Hola'), findsOneWidget);
      expect(find.text('Respuesta simulada'), findsOneWidget);
    },
  );
}
