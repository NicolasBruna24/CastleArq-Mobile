import 'package:castlearq_mobile/src/features/home/home_screen.dart';
import 'package:material_ui/material_ui.dart';

class CastleArqApp extends StatelessWidget {
  const CastleArqApp({super.key});

  @override
  Widget build(BuildContext context) {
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
      themeMode: ThemeMode.system,
      home: const HomeScreen(),
    );
  }
}
