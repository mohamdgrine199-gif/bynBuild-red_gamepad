import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'app_state.dart';
import 'models.dart';

const Map<String, int> kButtonBit = {
  'a': 0, 'b': 1, 'x': 2, 'y': 3, 'lb': 4, 'rb': 5,
  'back': 6, 'start': 7, 'l3': 8, 'r3': 9, 'guide': 10,
};

/// Keeps the pressed controls / stick values and builds the 13-byte HID report
/// (see HidController.kt for the exact layout).
class GamepadController extends ChangeNotifier {
  GamepadController({
    required this.layout,
    required this.settings,
    required this.send,
  });

  final PadLayout layout;
  final AppSettings settings;
  final bool send;

  final Set<String> _pressed = <String>{};
  double _lx = 0, _ly = 0, _rx = 0, _ry = 0;
  Uint8List _last = Uint8List(13);
  List<int> axes = [0, 0, 0, 0, 0, 0];

  Uint8List get report => _last;

  Set<String> get _functions {
    final out = <String>{};
    for (final c in _pressed) {
      final f = layout.mapping[c] ?? c;
      if (f != 'none') out.add(f);
    }
    return out;
  }

  List<String> get activeFunctions =>
      _functions.map((f) => kControlLabels[f] ?? f).toList()..sort();

  void setControl(String id, bool down) {
    final changed = down ? _pressed.add(id) : _pressed.remove(id);
    if (changed) _refresh();
  }

  void setDpad(bool up, bool down, bool left, bool right) {
    final before = _pressed.length;
    void s(String id, bool v) {
      if (v) {
        _pressed.add(id);
      } else {
        _pressed.remove(id);
      }
    }

    final snapshot = Set<String>.from(_pressed);
    s('up', up);
    s('down', down);
    s('left', left);
    s('right', right);
    if (before != _pressed.length || !setEquals(snapshot, _pressed)) _refresh();
  }

  void setStick(bool leftStick, double x, double y) {
    if (leftStick) {
      _lx = x;
      _ly = y;
    } else {
      _rx = x;
      _ry = y;
    }
    _refresh();
  }

  void releaseAll() {
    _pressed.clear();
    _lx = _ly = _rx = _ry = 0;
    final r = _build();
    _last = r;
    if (send) app.sendReport(r);
  }

  void _refresh() {
    final r = _build();
    if (!listEquals(r, _last)) {
      _last = r;
      if (send) app.sendReport(r);
      notifyListeners();
    } else {
      notifyListeners();
    }
  }

  List<double> _deadzone(double x, double y) {
    final m = math.sqrt(x * x + y * y);
    final d = settings.deadzone;
    if (m <= d || m == 0) return [0, 0];
    final scale = ((m - d) / (1 - d)) / m;
    return [x * scale, y * scale];
  }

  int _toInt16(double v) => (v.clamp(-1.0, 1.0) * 32767).round();

  Uint8List _build() {
    final fns = _functions;
    var buttons = 0;
    for (final f in fns) {
      final bit = kButtonBit[f];
      if (bit != null) buttons |= 1 << bit;
    }

    final up = fns.contains('up');
    final down = fns.contains('down');
    final left = fns.contains('left');
    final right = fns.contains('right');
    final v = up && !down ? 1 : (down && !up ? -1 : 0);
    final h = right && !left ? 1 : (left && !right ? -1 : 0);
    int hat = 0; // 0 = released
    if (v == 1 && h == 0) hat = 1;
    if (v == 1 && h == 1) hat = 2;
    if (v == 0 && h == 1) hat = 3;
    if (v == -1 && h == 1) hat = 4;
    if (v == -1 && h == 0) hat = 5;
    if (v == -1 && h == -1) hat = 6;
    if (v == 0 && h == -1) hat = 7;
    if (v == 1 && h == -1) hat = 8;

    var lx = _lx, ly = _ly, rx = _rx, ry = _ry;
    if (settings.swapSticks) {
      final tx = lx, ty = ly;
      lx = rx;
      ly = ry;
      rx = tx;
      ry = ty;
    }
    final l = _deadzone(lx, ly);
    final r = _deadzone(rx, ry);
    final ySign = settings.invertY ? -1.0 : 1.0;

    final ilx = _toInt16(l[0]);
    final ily = _toInt16(l[1] * ySign);
    final irx = _toInt16(r[0]);
    final iry = _toInt16(r[1] * ySign);
    final lt = fns.contains('lt') ? 255 : 0;
    final rt = fns.contains('rt') ? 255 : 0;

    axes = [ilx, ily, irx, iry, lt, rt];

    final bd = ByteData(13);
    bd.setUint8(0, buttons & 0xFF);
    bd.setUint8(1, (buttons >> 8) & 0xFF);
    bd.setUint8(2, hat & 0x0F);
    bd.setInt16(3, ilx, Endian.little);
    bd.setInt16(5, ily, Endian.little);
    bd.setInt16(7, irx, Endian.little);
    bd.setInt16(9, iry, Endian.little);
    bd.setUint8(11, lt);
    bd.setUint8(12, rt);
    return bd.buffer.asUint8List();
  }
}
