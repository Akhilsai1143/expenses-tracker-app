import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:expense_tracker/main.dart';
import 'package:expense_tracker/services/database_service.dart';
import 'package:expense_tracker/services/theme_service.dart';
import 'package:expense_tracker/theme/app_theme.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets(
    'Theme switcher icon exists beside bell icon and opens modal',
    (WidgetTester tester) async {
      // Initialize database and theme settings.
      await tester.runAsync(() async {
        await DatabaseService.instance.database;
        await ThemeService.instance.initialize();
      });

      // Launch the application.
      await tester.pumpWidget(const ExpenseTrackerApp());

      // Wait for the dashboard's asynchronous database queries.
      bool dashboardLoaded = false;

      for (int i = 0; i < 30; i++) {
        await tester.runAsync(() async {
          await Future<void>.delayed(
            const Duration(milliseconds: 250),
          );
        });

        await tester.pump();

        if (find.byTooltip('Notification Center').evaluate().isNotEmpty) {
          dashboardLoaded = true;
          break;
        }
      }

      // Confirm the dashboard loaded before testing its buttons.
      expect(
        dashboardLoaded,
        isTrue,
        reason: 'Dashboard did not finish loading its database data.',
      );

      // Verify notification bell.
      expect(
        find.byTooltip('Notification Center'),
        findsOneWidget,
      );

      // Verify theme switcher.
      final themeSwitcherFinder = find.byTooltip('Appearance & Theme');

      expect(themeSwitcherFinder, findsOneWidget);

      // Open theme picker.
      await tester.tap(themeSwitcherFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Verify theme options.
      expect(find.text('Appearance & Theme'), findsWidgets);
      expect(find.text('True AMOLED'), findsOneWidget);
      expect(find.text('Light Theme'), findsOneWidget);
      expect(find.text('Dark Slate'), findsOneWidget);
      expect(find.text('System Default'), findsOneWidget);

      // Select True AMOLED.
      await tester.tap(find.text('True AMOLED'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Verify selected theme.
      expect(
        ThemeService.instance.currentThemeMode,
        AppThemeMode.amoled,
      );
    },
  );
}
