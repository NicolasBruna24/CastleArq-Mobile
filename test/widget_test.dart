import 'package:castlearq_mobile/src/app.dart';
import 'package:castlearq_mobile/src/features/chat/presentation/chat_screen.dart';
import 'package:castlearq_mobile/src/features/home/home_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('shows the chat as home, disconnected, in demonstration mode', (
    tester,
  ) async {
    await tester.pumpWidget(CastleArqApp());
    await tester.pumpAndSettle();

    expect(find.byType(ChatScreen), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Workstation: Desconectado'), findsOneWidget);
    expect(
      find.text('Todavía no existe una workstation vinculada.'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Modo demostración local — Respuestas simuladas, sin '
        'modelo ni conexión.',
      ),
      findsOneWidget,
    );
    expect(find.text('Aún no hay conversaciones'), findsOneWidget);
  });

  testWidgets(
    'navigates from the chat to the disconnected workstation screen',
    (tester) async {
      await tester.pumpWidget(CastleArqApp());
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Workstation'));
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('Workstation: Desconectado'), findsOneWidget);
      expect(find.text('Conectar una workstation'), findsOneWidget);
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Conectar una workstation'),
      );
      expect(button.onPressed, isNull);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ChatScreen), findsOneWidget);
    },
  );
}
