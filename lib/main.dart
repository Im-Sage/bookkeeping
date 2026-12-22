import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/supabase/supabase_config.dart';
import 'features/account/providers/account_provider.dart';
import 'features/auth/widgets/auth_gate.dart';
import 'features/category/providers/category_provider.dart';
import 'features/dashboard/providers/dashboard_provider.dart';
import 'features/statistics/providers/statistics_provider.dart';
import 'features/transaction/providers/transaction_provider.dart';
import 'features/wealth/providers/wealth_provider.dart';
import 'shared/themes/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final initResult = await SupabaseConfig.initialize();
  runApp(BookkeepingApp(initResult: initResult));
}

class BookkeepingApp extends StatefulWidget {
  const BookkeepingApp({super.key, required this.initResult});

  final SupabaseInitResult initResult;

  @override
  State<BookkeepingApp> createState() => _BookkeepingAppState();
}

class _BookkeepingAppState extends State<BookkeepingApp> {
  ThemeMode _themeMode = ThemeMode.system;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => CategoryProvider()),
        ChangeNotifierProvider(create: (_) => AccountProvider()),
        ChangeNotifierProvider(create: (_) => TransactionProvider()),
        ChangeNotifierProvider(create: (_) => WealthProvider()),
        ChangeNotifierProvider(create: (_) => DashboardProvider()),
        ChangeNotifierProvider(create: (_) => StatisticsProvider()),
      ],
      child: MaterialApp(
        title: '轻账本',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: _themeMode,
        home: AuthGate(
          initResult: widget.initResult,
          themeMode: _themeMode,
          onThemeModeChanged: (mode) => setState(() => _themeMode = mode),
        ),
      ),
    );
  }
}
