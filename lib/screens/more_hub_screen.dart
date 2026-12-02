import 'package:flutter/material.dart';
import 'financial_calendar_screen.dart';
import 'financial_goals_screen.dart';
import 'financial_health_screen.dart';
import 'monthly_savings_screen.dart';
import 'notification_center_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';

class MoreHubScreen extends StatelessWidget {
  final VoidCallback onDataChanged;

  const MoreHubScreen({
    super.key,
    required this.onDataChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'More Features',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 110),
        children: [
          _hubCard(
            context,
            icon: Icons.calendar_month_rounded,
            iconBg: isDark ? const Color(0xFF78350F).withOpacity(0.3) : const Color(0xFFFEF3C7),
            iconColor: const Color(0xFFF59E0B),
            title: 'Financial Calendar',
            subtitle: 'Day-by-day cashflow dots, income markers, and bill due dates',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => FinancialCalendarScreen(onDataChanged: onDataChanged),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          _hubCard(
            context,
            icon: Icons.notifications_active_rounded,
            iconBg: isDark ? const Color(0xFF5B21B6).withOpacity(0.3) : const Color(0xFFEDE9FE),
            iconColor: const Color(0xFF8B5CF6),
            title: 'Notification Center',
            subtitle: 'Spending limit warnings, bill alerts, and financial insights history',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => NotificationCenterScreen(onDataChanged: onDataChanged),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          _hubCard(
            context,
            icon: Icons.pie_chart_rounded,
            iconBg: isDark ? const Color(0xFF075985).withOpacity(0.3) : const Color(0xFFE0F2FE),
            iconColor: const Color(0xFF0284C7),
            title: 'Analytics & Reports',
            subtitle: 'Category pie charts, payment method breakdown, and spending trends',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ReportsScreen()),
              );
            },
          ),
          const SizedBox(height: 12),
          _hubCard(
            context,
            icon: Icons.monitor_heart_rounded,
            iconBg: isDark ? const Color(0xFF881337).withOpacity(0.35) : const Color(0xFFFFE4E6),
            iconColor: const Color(0xFFE11D48),
            title: 'Financial Health',
            subtitle: 'Understand your financial wellness',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => FinancialHealthScreen(onDataChanged: onDataChanged),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          _hubCard(
            context,
            icon: Icons.savings_rounded,
            iconBg: isDark ? const Color(0xFF064E3B).withOpacity(0.35) : const Color(0xFFCCFBF1),
            iconColor: const Color(0xFF0D9488),
            title: 'Monthly Savings',
            subtitle: 'Automatic month-end savings history and category budget breakdown',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MonthlySavingsScreen()),
              );
            },
          ),
          const SizedBox(height: 12),
          _hubCard(
            context,
            icon: Icons.flag_rounded,
            iconBg: isDark ? const Color(0xFF065F46).withOpacity(0.3) : const Color(0xFFD1FAE5),
            iconColor: const Color(0xFF10B981),
            title: 'Financial Goals',
            subtitle: 'Savings milestones, progress tracking, and target dates',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => FinancialGoalsScreen(onDataChanged: onDataChanged),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          _hubCard(
            context,
            icon: Icons.settings_rounded,
            iconBg: isDark ? const Color(0xFF334155).withOpacity(0.4) : const Color(0xFFF1F5F9),
            iconColor: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
            title: 'Settings & Privacy',
            subtitle: 'SMS auto-tracking, AMOLED theme, JSON backup & restore',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(onDataChanged: onDataChanged),
                ),
              );
            },
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: theme.cardColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: isDark ? theme.colorScheme.outlineVariant.withOpacity(0.5) : const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                const Icon(Icons.shield_rounded, color: Color(0xFF10B981), size: 26),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '100% Offline & Private',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: isDark ? Colors.white : const Color(0xFF0F172A)),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'All expenses, SMS detections, budgets, and bill reminders are safely processed and stored in your local SQLite database on this device.',
                        style: TextStyle(fontSize: 11, color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B), height: 1.35),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _hubCard(
    BuildContext context, {
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(22),
        border: isDark ? Border.all(color: theme.colorScheme.outlineVariant.withOpacity(0.5)) : null,
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withOpacity(0.02),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(icon, color: iconColor, size: 24),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade500,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: Colors.grey.shade500),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
