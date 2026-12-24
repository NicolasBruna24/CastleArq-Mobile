import 'package:castlearq_mobile/src/features/settings/application/theme_controller.dart';
import 'package:castlearq_mobile/src/features/settings/presentation/appearance_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('selecting an option changes the theme mode in memory', (
    tester,
  ) async {
    final controller = ThemeController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(home: AppearanceScreen(themeController: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Apariencia'), findsOneWidget);
    expect(find.text('Tema'), findsOneWidget);
    expect(find.text('Sistema'), findsOneWidget);
    expect(find.text('Claro'), findsOneWidget);
    expect(find.text('Oscuro'), findsOneWidget);
    expect(
      find.text('La elección no se guarda tras reiniciar (M1).'),
      findsOneWidget,
    );
    expect(controller.themeMode, ThemeMode.system);

    await tester.tap(find.text('Claro'));
    await tester.pumpAndSettle();
    expect(controller.themeMode, ThemeMode.light);

    await tester.tap(find.text('Oscuro'));
    await tester.pumpAndSettle();
    expect(controller.themeMode, ThemeMode.dark);

    await tester.tap(find.text('Sistema'));
    await tester.pumpAndSettle();
    expect(controller.themeMode, ThemeMode.system);
  });

  testWidgets('the app applies the selected theme mode', (tester) async {
    final controller = ThemeController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ListenableBuilder(
        listenable: controller,
        builder: (context, _) => MaterialApp(
          theme: ThemeData(),
          darkTheme: ThemeData(brightness: Brightness.dark),
          themeMode: controller.themeMode,
          home: AppearanceScreen(themeController: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      Theme.of(tester.element(find.byType(AppearanceScreen))).brightness,
      Brightness.light,
    );

    await tester.tap(find.text('Oscuro'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(AppearanceScreen))).brightness,
      Brightness.dark,
    );
  });
}
