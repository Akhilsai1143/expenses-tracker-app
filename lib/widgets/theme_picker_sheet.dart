import 'package:flutter/material.dart';
import '../services/theme_service.dart';
import '../theme/app_theme.dart';

void showAppThemePicker(
  BuildContext context, {
  VoidCallback? onThemeChanged,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).cardColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) {
      final current = ThemeService.instance.currentThemeMode;
      final isDark = Theme.of(ctx).brightness == Brightness.dark;
      final textColor = isDark ? Colors.white : const Color(0xFF0F172A);

      Future<void> selectTheme(AppThemeMode mode) async {
        await ThemeService.instance.setThemeMode(mode);

        // Do not update or close a modal that has been disposed.
        if (!ctx.mounted) return;

        onThemeChanged?.call();

        if (!ctx.mounted) return;
        Navigator.pop(ctx);
      }

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Appearance & Theme',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Select your preferred display theme. True AMOLED uses 100% pitch black for maximum OLED battery savings.',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade500,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 16),
              _themeOptionTile(
                ctx,
                mode: AppThemeMode.system,
                title: 'System Default',
                subtitle: 'Match device system appearance',
                icon: Icons.brightness_auto_rounded,
                isSelected: current == AppThemeMode.system,
                onSelect: selectTheme,
              ),
              _themeOptionTile(
                ctx,
                mode: AppThemeMode.light,
                title: 'Light Theme',
                subtitle: 'Emerald accents & crisp slate cards',
                icon: Icons.light_mode_rounded,
                isSelected: current == AppThemeMode.light,
                onSelect: selectTheme,
              ),
              _themeOptionTile(
                ctx,
                mode: AppThemeMode.dark,
                title: 'Dark Slate',
                subtitle: 'Tappy deep navy slate (#0F172A)',
                icon: Icons.dark_mode_rounded,
                isSelected: current == AppThemeMode.dark,
                onSelect: selectTheme,
              ),
              _themeOptionTile(
                ctx,
                mode: AppThemeMode.amoled,
                title: 'True AMOLED',
                subtitle: 'Pure pitch black (#000000) for OLED panels',
                icon: Icons.contrast_rounded,
                isSelected: current == AppThemeMode.amoled,
                onSelect: selectTheme,
              ),
            ],
          ),
        ),
      );
    },
  );
}

Widget _themeOptionTile(
  BuildContext ctx, {
  required AppThemeMode mode,
  required String title,
  required String subtitle,
  required IconData icon,
  required bool isSelected,
  required ValueChanged<AppThemeMode> onSelect,
}) {
  final isDark = Theme.of(ctx).brightness == Brightness.dark;
  final textColor = isDark ? Colors.white : const Color(0xFF0F172A);

  return ListTile(
    contentPadding: const EdgeInsets.symmetric(
      horizontal: 8,
      vertical: 2,
    ),
    leading: Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: isSelected
            ? const Color(0xFF059669).withOpacity(0.18)
            : (isDark
                ? Colors.white.withOpacity(0.06)
                : Colors.grey.withOpacity(0.1)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        icon,
        color: isSelected ? const Color(0xFF10B981) : Colors.grey.shade500,
        size: 20,
      ),
    ),
    title: Text(
      title,
      style: TextStyle(
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
        fontSize: 14,
        color: textColor,
      ),
    ),
    subtitle: Text(
      subtitle,
      style: TextStyle(
        fontSize: 12,
        color: Colors.grey.shade500,
      ),
    ),
    trailing: isSelected
        ? const Icon(
            Icons.check_circle_rounded,
            color: Color(0xFF10B981),
            size: 22,
          )
        : null,
    onTap: () => onSelect(mode),
  );
}
