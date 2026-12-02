import 'package:flutter/material.dart';
import '../services/monthly_savings_service.dart';
import 'bills_screen.dart';
import 'budget_screen.dart';
import 'dashboard_tab.dart';
import 'financial_goals_screen.dart';
import 'more_hub_screen.dart';
import 'transactions_screen.dart';
import 'transaction_form_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _index = 0;
  int _refreshVersion = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _processPendingMonthlySavings();
    }
  }

  Future<void> _processPendingMonthlySavings() async {
    try {
      final recorded = await MonthlySavingsService.instance.processPendingMonths();
      if (recorded.isNotEmpty && mounted) {
        _refresh();
      }
    } catch (_) {
      // Ignore transient lifecycle errors
    }
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _refreshVersion++);
  }

  Future<void> _addTransaction() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => const TransactionFormScreen(),
      ),
    );

    if (!mounted) return;
    if (result == true) {
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardTab(
        refreshTrigger: _refreshVersion,
        onAdd: _addTransaction,
        onDataChanged: _refresh,
        onNavigateToTransactions: () => setState(() => _index = 1),
        onNavigateToBudgets: () => setState(() => _index = 2),
        onNavigateToBills: () => setState(() => _index = 3),
        onNavigateToGoals: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => FinancialGoalsScreen(onDataChanged: _refresh),
            ),
          );
        },
      ),
      TransactionsScreen(
        refreshTrigger: _refreshVersion,
        onChanged: _refresh,
      ),
      BudgetScreen(
        refreshTrigger: _refreshVersion,
      ),
      BillsScreen(
        refreshTrigger: _refreshVersion,
        onDataChanged: _refresh,
      ),
      MoreHubScreen(
        onDataChanged: _refresh,
      ),
    ];

    return Scaffold(
      body: SafeArea(
        child: IndexedStack(
          index: _index,
          children: pages,
        ),
      ),
      floatingActionButton: (_index == 0 || _index == 1)
          ? FloatingActionButton.extended(
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
              elevation: 4,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              onPressed: _addTransaction,
              icon: const Icon(Icons.add_rounded, size: 22),
              label: const Text('Add Transaction', style: TextStyle(fontWeight: FontWeight.w700)),
            )
          : null,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Theme.of(context).brightness == Brightness.dark
              ? Border(
                  top: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant.withOpacity(0.3),
                    width: 0.5,
                  ),
                )
              : null,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (value) {
            setState(() => _index = value);
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded, color: Color(0xFF10B981)),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded, color: Color(0xFF10B981)),
              label: 'Transactions',
            ),
            NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(Icons.account_balance_wallet_rounded, color: Color(0xFF10B981)),
              label: 'Budgets',
            ),
            NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined),
              selectedIcon: Icon(Icons.calendar_month_rounded, color: Color(0xFF10B981)),
              label: 'Bills',
            ),
            NavigationDestination(
              icon: Icon(Icons.grid_view_outlined),
              selectedIcon: Icon(Icons.grid_view_rounded, color: Color(0xFF10B981)),
              label: 'More',
            ),
          ],
        ),
      ),
    );
  }
}
