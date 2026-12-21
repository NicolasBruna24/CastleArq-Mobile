import 'package:castlearq_mobile/src/app.dart';
import 'package:castlearq_mobile/src/features/home/home_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows the initial disconnected home screen', (tester) async {
    await tester.pumpWidget(const CastleArqApp());

    expect(find.text('CastleArq Mobile'), findsOneWidget);
    expect(find.text('Workstation: Desconectado'), findsOneWidget);
    expect(
      find.text('Todavía no existe una workstation vinculada.'),
      findsOneWidget,
    );
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Conectar una workstation'), findsOneWidget);
  });
}
