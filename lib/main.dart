import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/router_provider.dart';
import 'screens/dashboard_screen.dart';
import 'screens/login_screen.dart';
import 'services/background_monitor_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await BackgroundMonitorService.init();
  runApp(
    ChangeNotifierProvider(
      create: (_) => RouterProvider()..loadPreferences(),
      child: const ZteRouterApp(),
    ),
  );
}

class ZteRouterApp extends StatelessWidget {
  const ZteRouterApp({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RouterProvider>();

    return MaterialApp(
      title: 'NetOps H188A',
      debugShowCheckedModeBanner: false,
      themeMode: provider.themeMode,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F766E),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF00E5A3),
          brightness: Brightness.dark,
        ).copyWith(
          surface: const Color(0xFF0B1215),
        ),
        scaffoldBackgroundColor: const Color(0xFF070C0E),
        cardTheme: const CardThemeData(
          color: Color(0xFF0E171B),
          elevation: 0,
        ),
        useMaterial3: true,
      ),
      builder: (context, child) => Directionality(
        textDirection: provider.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: child!,
      ),
      home: provider.isLoggedIn ? const DashboardScreen() : const LoginScreen(),
    );
  }
}
