import 'package:flutter/material.dart';
import 'core/theme/app_theme.dart';
import 'screens/get_started_screen.dart';

void main() {
  runApp(const UpstageApp());
}

class UpstageApp extends StatelessWidget {
  const UpstageApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Upstage',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      home: const GetStartedScreen(),
    );
  }
}
