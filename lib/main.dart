import 'package:flutter/material.dart';
import 'screens/home_screen.dart';
import 'services/alert_and_notification_service.dart';
import 'services/database_service.dart';
import 'services/monthly_savings_service.dart';
import 'services/privacy_service.dart';
import 'services/theme_service.dart';
import 'theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await DatabaseService.instance.database;
    await MonthlySavingsService.instance.processPendingMonths();
    await AlertAndNotificationService.instance.initialize();
    await ThemeService.instance.initialize();
    await PrivacyService.instance.initialize();
  } catch (_) {
    // Allow app startup with defaults; screens handle DB recovery cleanly
  }
  runApp(const ExpenseTrackerApp());
}

class ExpenseTrackerApp extends StatelessWidget {
  const ExpenseTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppThemeMode>(
      valueListenable: ThemeService.instance.themeModeNotifier,
      builder: (context, mode, _) {
        final Brightness systemBrightness = MediaQuery.platformBrightnessOf(context);
        final bool isSystemDark = systemBrightness == Brightness.dark;

        ThemeData activeTheme;
        switch (mode) {
          case AppThemeMode.light:
            activeTheme = AppTheme.lightTheme;
            break;
          case AppThemeMode.dark:
            activeTheme = AppTheme.darkTheme;
            break;
          case AppThemeMode.amoled:
            activeTheme = AppTheme.amoledTheme;
            break;
          case AppThemeMode.system:
            activeTheme = isSystemDark ? AppTheme.darkTheme : AppTheme.lightTheme;
            break;
        }

        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Expense Tracker',
          theme: activeTheme,
          home: const HomeScreen(),
        );
      },
    );
  }
}
