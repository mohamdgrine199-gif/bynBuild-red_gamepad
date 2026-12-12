import 'package:flutter/material.dart';
import '../app_state.dart';
import 'connect_tab.dart';
import 'gamepad_screen.dart';
import 'layouts_tab.dart';
import 'settings_tab.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _i = 0;

  void _open(bool test) {
    if (!test && !app.hid.connected) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(app.t('not_connected_warn'))));
    }
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => GamepadScreen(testMode: test)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                Image.asset(
                  'assets/logo.png',
                  height: 30,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.sports_esports, color: Color(0xFFE10600)),
                ),
                const SizedBox(width: 10),
                const Text('RED GAMEPAD',
                    style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.2)),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => app.setLanguage(!app.ar),
                child: Text(app.ar ? 'English' : 'العربية'),
              ),
            ],
          ),
          body: IndexedStack(
            index: _i,
            children: const [ConnectTab(), LayoutsTab(), SettingsTab()],
          ),
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _open(false),
                        icon: const Icon(Icons.sports_esports),
                        label: Text(app.t('play')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _open(true),
                        icon: const Icon(Icons.touch_app),
                        label: Text(app.t('test')),
                      ),
                    ),
                  ],
                ),
              ),
              NavigationBar(
                selectedIndex: _i,
                onDestinationSelected: (i) => setState(() => _i = i),
                destinations: [
                  NavigationDestination(
                      icon: const Icon(Icons.bluetooth), label: app.t('tab_connect')),
                  NavigationDestination(
                      icon: const Icon(Icons.dashboard_customize), label: app.t('tab_layouts')),
                  NavigationDestination(
                      icon: const Icon(Icons.settings), label: app.t('tab_settings')),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
