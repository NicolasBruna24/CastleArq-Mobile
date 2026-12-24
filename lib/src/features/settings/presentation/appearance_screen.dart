import 'package:castlearq_mobile/src/features/settings/application/theme_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Pantalla de apariencia. Recibe el [ThemeController] por constructor
/// y solo llama a [ThemeController.setThemeMode]. La elección vive
/// únicamente en memoria: al reiniciar, vuelve a [ThemeMode.system].
class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key, required this.themeController});

  final ThemeController themeController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Apariencia')),
      body: ListenableBuilder(
        listenable: themeController,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Tema', style: theme.textTheme.titleMedium),
              const SizedBox(height: 16),
              SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment<ThemeMode>(
                    value: ThemeMode.system,
                    label: Text('Sistema'),
                    icon: Icon(Icons.brightness_auto),
                  ),
                  ButtonSegment<ThemeMode>(
                    value: ThemeMode.light,
                    label: Text('Claro'),
                    icon: Icon(Icons.light_mode),
                  ),
                  ButtonSegment<ThemeMode>(
                    value: ThemeMode.dark,
                    label: Text('Oscuro'),
                    icon: Icon(Icons.dark_mode),
                  ),
                ],
                selected: {themeController.themeMode},
                onSelectionChanged: (selection) {
                  themeController.setThemeMode(selection.first);
                },
              ),
              const SizedBox(height: 16),
              Text(
                'La elección no se guarda tras reiniciar (M1).',
                style: theme.textTheme.bodyMedium,
              ),
            ],
          );
        },
      ),
    );
  }
}
