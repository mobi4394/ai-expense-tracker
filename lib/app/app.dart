import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/theme_provider.dart';
import '../screens/analytics/analytics_screen.dart';
import '../screens/budgets/budgets_screen.dart';
import '../screens/dashboard/dashboard_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/splash/splash_screen.dart';
import '../screens/transactions/transactions_screen.dart';
import '../utils/app_constants.dart';
import 'routes.dart';
import 'theme.dart';

/// Root Material 3 application widget with branded splash launch and reactive themes.
class AiExpenseTrackerApp extends StatelessWidget {
  const AiExpenseTrackerApp({
    super.key,
    this.showSplash = true,
    this.splashDuration = const Duration(milliseconds: 1600),
  });

  /// Controls whether the branded splash screen is displayed on launch.
  final bool showSplash;
  final Duration splashDuration;

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();

    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeProvider.themeMode,
      onGenerateRoute: AppRoutes.onGenerateRoute,
      home: showSplash
          ? SplashScreen(
              displayDuration: splashDuration,
              nextScreen: const MainNavigationShell(),
            )
          : const MainNavigationShell(),
    );
  }
}

/// Persistent five-tab bottom navigation shell with global AI Assistant and
/// Add Transaction floating quick-access actions.
class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({super.key});

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  int _selectedIndex = 0;

  void _selectTab(int index) {
    if (_selectedIndex == index) return;
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final screens = <Widget>[
      DashboardScreen(onNavigateToTab: _selectTab),
      const TransactionsScreen(),
      const BudgetsScreen(),
      const AnalyticsScreen(),
      const SettingsScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: screens,
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            heroTag: 'ai_assistant_fab',
            backgroundColor: AppTheme.primaryNavy,
            foregroundColor: AppTheme.secondaryEmerald,
            tooltip: 'AI Financial Assistant',
            onPressed: () =>
                Navigator.of(context).pushNamed(AppRoutes.aiAssistant),
            child: const Icon(Icons.auto_awesome_rounded),
          ),
          const SizedBox(height: 10),
          FloatingActionButton.extended(
            heroTag: 'add_transaction_fab',
            onPressed: () =>
                Navigator.of(context).pushNamed(AppRoutes.addTransaction),
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'Add',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            tooltip: 'Add Transaction',
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _selectTab,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'Transactions',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet_rounded),
            label: 'Budgets',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart_rounded),
            label: 'Analytics',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
