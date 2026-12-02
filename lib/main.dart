
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'home.dart';
import 'state.dart';
import 'theme.dart';

void main() => runApp(
  ChangeNotifierProvider(
    create: (_) => AppState(),
    child: const MerciApp(),
  ),
);

class MerciApp extends StatelessWidget {
  const MerciApp({super.key});

  @override
  Widget build(BuildContext context) {
    final masuk = context.watch<AppState>().role != null;

    return MaterialApp(
      title: 'Merci Cafe Monitor',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: kopi,
          surface: cream,
        ),
        scaffoldBackgroundColor: cream,
        appBarTheme: const AppBarTheme(
          backgroundColor: cream,
          elevation: 0,
          scrolledUnderElevation: 0,
          foregroundColor: gelap,
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: karamel.withValues(alpha: .3),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: kopi,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ),
      home: masuk ? const HomeScreen() : const LoginScreen(),
    );
  }
}

