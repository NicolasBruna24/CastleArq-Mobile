import 'package:material_ui/material_ui.dart';

/// Apariencia mantenida únicamente en memoria. Poseído por el State
/// de CastleArqApp; al reiniciar la aplicación vuelve a [ThemeMode.system].
class ThemeController extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.system;

  ThemeMode get themeMode => _themeMode;

  void setThemeMode(ThemeMode mode) {
    if (mode == _themeMode) {
      return;
    }
    _themeMode = mode;
    notifyListeners();
  }
}
