import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';

class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});

  Future<void> _showLog(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(app.t('error_log')),
        content: SizedBox(
          width: double.maxFinite,
          height: 320,
          child: app.errorLog.isEmpty
              ? Center(child: Text(app.t('log_empty')))
              : ListView(
                  children: [
                    for (final e in app.errorLog)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: SelectableText(e,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace')),
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: app.errorLog.join('\n')));
            },
            child: Text(app.t('copy')),
          ),
          TextButton(
            onPressed: () {
              app.clearLog();
              Navigator.pop(ctx);
            },
            child: Text(app.t('clear')),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(app.t('ok'))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final s = app.settings;
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(app.t('language'), style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: true, label: Text('العربية')),
                        ButtonSegment(value: false, label: Text('English')),
                      ],
                      selected: {app.ar},
                      onSelectionChanged: (v) => app.setLanguage(v.first),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    title: Text(app.t('haptics')),
                    value: s.haptics,
                    onChanged: (v) => app.updateSettings(() => s.haptics = v),
                  ),
                  SwitchListTile(
                    title: Text(app.t('keep_screen')),
                    value: s.keepScreenOn,
                    onChanged: (v) => app.updateSettings(() => s.keepScreenOn = v),
                  ),
                  SwitchListTile(
                    title: Text(app.t('invert_y')),
                    value: s.invertY,
                    onChanged: (v) => app.updateSettings(() => s.invertY = v),
                  ),
                  SwitchListTile(
                    title: Text(app.t('swap_sticks')),
                    value: s.swapSticks,
                    onChanged: (v) => app.updateSettings(() => s.swapSticks = v),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text('${app.t('deadzone')}: ${(s.deadzone * 100).round()}%'),
                    ),
                  ),
                  Slider(
                    value: s.deadzone,
                    min: 0,
                    max: 0.4,
                    divisions: 20,
                    onChanged: (v) => app.updateSettings(() => s.deadzone = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Card(
              child: ListTile(
                leading: const Icon(Icons.bug_report),
                title: Text(app.t('error_log')),
                subtitle: Text('${app.errorLog.length}'),
                onTap: () => _showLog(context),
              ),
            ),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(app.t('limits_title'),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Text(app.t('limits_body'),
                        style: const TextStyle(fontSize: 13, height: 1.55, color: Colors.white70)),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
