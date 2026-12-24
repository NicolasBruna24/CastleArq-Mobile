import 'package:castlearq_mobile/src/features/chat/presentation/chat_screen.dart';
import 'package:castlearq_mobile/src/features/settings/application/theme_controller.dart';
import 'package:material_ui/material_ui.dart';

class CastleArqApp extends StatefulWidget {
  const CastleArqApp({super.key});

  @override
  State<CastleArqApp> createState() => _CastleArqAppState();
}

class _CastleArqAppState extends State<CastleArqApp> {
  late final ThemeController _themeController = ThemeController();

  @override
  void dispose() {
    _themeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _themeController,
      builder: (context, _) {
        return MaterialApp(
          title: 'CastleArq Mobile',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
          ),
          darkTheme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.teal,
              brightness: Brightness.dark,
            ),
          ),
          themeMode: _themeController.themeMode,
          home: ChatScreen(themeController: _themeController),
        );
      },
    );
  }
}
