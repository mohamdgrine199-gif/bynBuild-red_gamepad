import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';
import '../gamepad_core.dart';
import '../models.dart';
import '../widgets/pad_widgets.dart';

class GamepadScreen extends StatefulWidget {
  const GamepadScreen({super.key, this.testMode = false});

  final bool testMode;

  @override
  State<GamepadScreen> createState() => _GamepadScreenState();
}

class _GamepadScreenState extends State<GamepadScreen> {
  late PadLayout layout;
  late GamepadController ctl;
  bool editMode = false;

  @override
  void initState() {
    super.initState();
    layout = app.active.copy();
    ctl = GamepadController(
      layout: layout,
      settings: app.settings,
      send: !widget.testMode,
    );
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    app.setKeepScreenOn(app.settings.keepScreenOn);
  }

  @override
  void dispose() {
    ctl.releaseAll();
    ctl.dispose();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    app.setKeepScreenOn(false);
    super.dispose();
  }

  Widget _control(String id, double w, double h, double screenW, double screenH) {
    final pos = layout.positions[id]!;
    final base = kBaseSize[id]! * screenH * layout.scale;
    final bool wide = kWide.contains(id);
    final bool pill = kPill.contains(id);
    final cw = wide ? base * 2.6 : (pill ? base * 2.4 : base);
    final ch = base;
    final acc = Color(layout.accent);
    final haptic = app.settings.haptics;
    final op = layout.opacity;

    Widget child;
    switch (id) {
      case 'ls':
        child = PadStick(
            size: cw, accent: acc, opacity: op, onChanged: (x, y) => ctl.setStick(true, x, y));
        break;
      case 'rs':
        child = PadStick(
            size: cw, accent: acc, opacity: op, onChanged: (x, y) => ctl.setStick(false, x, y));
        break;
      case 'dpad':
        child = PadDpad(
          size: cw,
          accent: acc,
          opacity: op,
          haptic: haptic,
          onChanged: (u, d, l, r) => ctl.setDpad(u, d, l, r),
        );
        break;
      case 'guide':
        child = PadButton(
          width: cw,
          height: ch,
          color: acc,
          opacity: op,
          haptic: haptic,
          icon: Icons.sports_esports,
          onChanged: (d) => ctl.setControl(id, d),
        );
        break;
      default:
        child = PadButton(
          width: cw,
          height: ch,
          color: faceColor(layout, id),
          opacity: op,
          haptic: haptic,
          label: kControlLabels[id],
          round: wide || pill || layout.shape == 'circle',
          onChanged: (d) => ctl.setControl(id, d),
        );
    }

    if (editMode) {
      child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanUpdate: (d) {
          setState(() {
            pos[0] = (pos[0] + d.delta.dx / screenW).clamp(0.03, 0.97).toDouble();
            pos[1] = (pos[1] + d.delta.dy / screenH).clamp(0.03, 0.97).toDouble();
          });
        },
        onPanEnd: (_) => app.saveLayout(layout),
        child: Stack(
          children: [
            IgnorePointer(child: child),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.amber, width: 1.5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Positioned(
      left: pos[0] * screenW - cw / 2,
      top: pos[1] * screenH - ch / 2,
      width: cw,
      height: ch,
      child: child,
    );
  }

  Widget _topBar(double w) {
    return Positioned(
      top: 4,
      left: w * 0.22,
      right: w * 0.22,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back),
                iconSize: 20,
                visualDensity: VisualDensity.compact,
                onPressed: () => Navigator.of(context).pop(),
              ),
              ListenableBuilder(
                listenable: app,
                builder: (context, _) {
                  final h = app.hid;
                  Color c = Colors.redAccent;
                  String text = app.t('not_connected');
                  if (widget.testMode) {
                    c = Colors.lightBlueAccent;
                    text = app.t('test_mode');
                  } else if (h.connected) {
                    c = Colors.greenAccent;
                    text = h.deviceName ?? h.deviceAddress ?? app.t('connected');
                  } else if (h.registered) {
                    c = Colors.amber;
                    text = app.t('ready_waiting_short');
                  }
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle, size: 10, color: c),
                      const SizedBox(width: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: Text(text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                  );
                },
              ),
              IconButton(
                tooltip: app.t('edit_positions'),
                icon: Icon(editMode ? Icons.check : Icons.open_with),
                iconSize: 20,
                color: editMode ? Colors.amber : null,
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  setState(() => editMode = !editMode);
                  if (!editMode) app.saveLayout(layout);
                },
              ),
              if (editMode)
                IconButton(
                  tooltip: app.t('reset_positions'),
                  icon: const Icon(Icons.restart_alt),
                  iconSize: 20,
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    setState(() => layout.resetPositions());
                    app.saveLayout(layout);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hud(double w, double h) {
    return Positioned(
      top: h * 0.12,
      left: w * 0.30,
      width: w * 0.40,
      child: AnimatedBuilder(
        animation: ctl,
        builder: (context, _) {
          final fns = ctl.activeFunctions;
          final a = ctl.axes;
          final hex = ctl.report
              .map((b) => b.toRadixString(16).padLeft(2, '0'))
              .join(' ');
          return Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white24),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  fns.isEmpty ? '—' : fns.join('  '),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 4),
                Text(
                  'LS ${a[0]}, ${a[1]}   RS ${a[2]}, ${a[3]}   LT ${a[4]}   RT ${a[5]}',
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                ),
                const SizedBox(height: 2),
                Text(
                  hex,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 10, color: Colors.white54, fontFamily: 'monospace'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(layout.body),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth;
            final h = c.maxHeight;
            return Stack(
              children: [
                for (final id in const [
                  'lt', 'lb', 'rt', 'rb', 'ls', 'rs', 'dpad',
                  'a', 'b', 'x', 'y', 'back', 'start', 'guide', 'l3', 'r3',
                ])
                  _control(id, w, h, w, h),
                if (widget.testMode) _hud(w, h),
                _topBar(w),
              ],
            );
          },
        ),
      ),
    );
  }
}
