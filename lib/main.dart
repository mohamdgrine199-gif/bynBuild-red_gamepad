import 'package:flutter/material.dart';
import 'app_state.dart';
import 'screens/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await app.init();
  runApp(const RedGamepadApp());
}

class RedGamepadApp extends StatelessWidget {
  const RedGamepadApp({super.key});

  ThemeData _theme() {
    const red = Color(0xFFE10600);
    final scheme = ColorScheme.fromSeed(
      seedColor: red,
      brightness: Brightness.dark,
    ).copyWith(primary: red, secondary: red);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFF0B0B0B),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0B0B0B),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        return MaterialApp(
          title: 'RED GAMEPAD',
          debugShowCheckedModeBanner: false,
          theme: _theme(),
          builder: (context, child) => Directionality(
            textDirection: app.ar ? TextDirection.rtl : TextDirection.ltr,
            child: child ?? const SizedBox.shrink(),
          ),
          home: const HomeScreen(),
        );
      },
    );
  }
}
