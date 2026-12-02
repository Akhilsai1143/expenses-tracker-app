import 'package:flutter/material.dart';
import '../services/database_service.dart';
import '../theme/app_theme.dart';

class ThemeService {
  ThemeService._();
  static final ThemeService instance = ThemeService._();

  final ValueNotifier<AppThemeMode> themeModeNotifier = ValueNotifier(AppThemeMode.system);

  AppThemeMode get currentMode => themeModeNotifier.value;
  AppThemeMode get currentThemeMode => themeModeNotifier.value;

  Future<void> initialize() async {
    final saved = await DatabaseService.instance.getSetting('app_theme_mode', 'system');
    themeModeNotifier.value = AppThemeMode.values.firstWhere(
      (m) => m.name == saved,
      orElse: () => AppThemeMode.system,
    );
  }

  Future<void> setThemeMode(AppThemeMode mode) async {
    themeModeNotifier.value = mode;
    await DatabaseService.instance.setSetting('app_theme_mode', mode.name);
  }
}
