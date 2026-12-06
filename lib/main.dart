import 'package:flutter/material.dart';
import 'api.dart';
import 'pages.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Api.load();
  runApp(const GlowApp());
}

class GlowApp extends StatelessWidget {
  const GlowApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Glow Beauty',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: plum).copyWith(primary: plum, secondary: gold),
        scaffoldBackgroundColor: ivory,
        navigationBarTheme: const NavigationBarThemeData(backgroundColor: Colors.white, indicatorColor: blush),
      ),
      home: const Root(),
    );
  }
}

/// One login for everyone: customers get the app, owners are pointed to the web panel.
class Root extends StatelessWidget {
  const Root({super.key});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Api.tick,
      builder: (_, __, ___) {
        if (!Api.seen && Api.token == null) return const Onboarding();
        if (Api.token == null) return const LoginPage();
        if (Api.role != 'Customer') return const OwnerNote();
        return const Shell();
      },
    );
  }
}
