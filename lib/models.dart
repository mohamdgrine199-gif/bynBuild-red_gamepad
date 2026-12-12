import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Physical controls that can be pressed (each one can be remapped to a function).
const List<String> kControlIds = [
  'a', 'b', 'x', 'y', 'lb', 'rb', 'lt', 'rt',
  'back', 'start', 'guide', 'l3', 'r3',
  'up', 'down', 'left', 'right',
];

/// Functions a control can send (same names as controls + "none").
const List<String> kFunctionIds = [
  'none',
  'a', 'b', 'x', 'y', 'lb', 'rb', 'lt', 'rt',
  'back', 'start', 'guide', 'l3', 'r3',
  'up', 'down', 'left', 'right',
];

/// Widgets whose position can be moved on screen.
const List<String> kPositionIds = [
  'a', 'b', 'x', 'y', 'lb', 'rb', 'lt', 'rt',
  'back', 'start', 'guide', 'l3', 'r3',
  'dpad', 'ls', 'rs',
];

const Map<String, String> kControlLabels = {
  'a': 'A', 'b': 'B', 'x': 'X', 'y': 'Y',
  'lb': 'LB', 'rb': 'RB', 'lt': 'LT', 'rt': 'RT',
  'back': 'BACK', 'start': 'START', 'guide': 'GUIDE',
  'l3': 'L3', 'r3': 'R3',
  'up': 'D-PAD UP', 'down': 'D-PAD DOWN', 'left': 'D-PAD LEFT', 'right': 'D-PAD RIGHT',
};

/// Default centre of each widget as a fraction of the screen (landscape).
const Map<String, List<double>> kDefaultPositions = {
  'lt': [0.12, 0.07],
  'lb': [0.12, 0.22],
  'rt': [0.88, 0.07],
  'rb': [0.88, 0.22],
  'ls': [0.17, 0.55],
  'dpad': [0.37, 0.76],
  'rs': [0.64, 0.76],
  'y': [0.83, 0.40],
  'a': [0.83, 0.68],
  'x': [0.77, 0.54],
  'b': [0.89, 0.54],
  'back': [0.40, 0.40],
  'guide': [0.50, 0.40],
  'start': [0.60, 0.40],
  'l3': [0.27, 0.28],
  'r3': [0.73, 0.28],
};

/// Base height of each widget as a fraction of screen height.
const Map<String, double> kBaseSize = {
  'a': 0.19, 'b': 0.19, 'x': 0.19, 'y': 0.19,
  'lt': 0.13, 'rt': 0.13, 'lb': 0.11, 'rb': 0.11,
  'back': 0.10, 'start': 0.10, 'guide': 0.12,
  'l3': 0.09, 'r3': 0.09,
  'dpad': 0.36, 'ls': 0.40, 'rs': 0.40,
};

const Set<String> kWide = {'lt', 'rt', 'lb', 'rb'};
const Set<String> kPill = {'back', 'start'};

const List<int> kAccentPresets = [
  0xFFE10600, 0xFFFF6A00, 0xFF2979FF, 0xFF00C853, 0xFFFFFFFF, 0xFFD500F9,
];
const List<int> kBodyPresets = [
  0xFF0A0A0A, 0xFF1A0505, 0xFF05101A, 0xFF121212, 0xFF200000,
];

int _counter = 0;
String newId() => '${DateTime.now().microsecondsSinceEpoch}_${_counter++}';

int _asInt(dynamic v, int d) => v is int ? v : d;
double _asDouble(dynamic v, double d) => v is num ? v.toDouble() : d;

class PadLayout {
  PadLayout({
    required this.id,
    required this.name,
    this.accent = 0xFFE10600,
    this.body = 0xFF0A0A0A,
    this.shape = 'circle',
    this.colorFaces = true,
    this.scale = 1.0,
    this.opacity = 0.92,
    Map<String, String>? mapping,
    Map<String, List<double>>? positions,
  })  : mapping = mapping ?? {for (final c in kControlIds) c: c},
        positions = positions ??
            {
              for (final e in kDefaultPositions.entries)
                e.key: List<double>.from(e.value)
            };

  String id;
  String name;
  int accent;
  int body;
  String shape; // 'circle' | 'rounded'
  bool colorFaces;
  double scale;
  double opacity;
  Map<String, String> mapping;
  Map<String, List<double>> positions;

  Map<String, dynamic> toJson() => {
        'format': 'red_gamepad_layout',
        'version': 1,
        'id': id,
        'name': name,
        'accent': accent,
        'body': body,
        'shape': shape,
        'colorFaces': colorFaces,
        'scale': scale,
        'opacity': opacity,
        'mapping': mapping,
        'positions': positions,
      };

  factory PadLayout.fromJson(Map<String, dynamic> j, {String? id}) {
    final map = <String, String>{for (final c in kControlIds) c: c};
    final m = j['mapping'];
    if (m is Map) {
      for (final e in m.entries) {
        final k = e.key.toString();
        final v = e.value.toString();
        if (kControlIds.contains(k) && kFunctionIds.contains(v)) map[k] = v;
      }
    }
    final pos = <String, List<double>>{
      for (final e in kDefaultPositions.entries)
        e.key: List<double>.from(e.value)
    };
    final p = j['positions'];
    if (p is Map) {
      for (final e in p.entries) {
        final k = e.key.toString();
        final v = e.value;
        if (kPositionIds.contains(k) &&
            v is List &&
            v.length >= 2 &&
            v[0] is num &&
            v[1] is num) {
          pos[k] = [
            (v[0] as num).toDouble().clamp(0.03, 0.97).toDouble(),
            (v[1] as num).toDouble().clamp(0.03, 0.97).toDouble(),
          ];
        }
      }
    }
    final shape = j['shape'] == 'rounded' ? 'rounded' : 'circle';
    return PadLayout(
      id: id ?? (j['id']?.toString() ?? newId()),
      name: (j['name']?.toString().trim().isNotEmpty ?? false)
          ? j['name'].toString()
          : 'Layout',
      accent: _asInt(j['accent'], 0xFFE10600),
      body: _asInt(j['body'], 0xFF0A0A0A),
      shape: shape,
      colorFaces: j['colorFaces'] is bool ? j['colorFaces'] as bool : true,
      scale: _asDouble(j['scale'], 1.0).clamp(0.6, 1.4).toDouble(),
      opacity: _asDouble(j['opacity'], 0.92).clamp(0.3, 1.0).toDouble(),
      mapping: map,
      positions: pos,
    );
  }

  PadLayout copy() => PadLayout.fromJson(toJson(), id: id);

  void resetPositions() {
    positions = {
      for (final e in kDefaultPositions.entries)
        e.key: List<double>.from(e.value)
    };
  }
}

class AppSettings {
  bool haptics = true;
  double deadzone = 0.10;
  bool invertY = false;
  bool swapSticks = false;
  bool keepScreenOn = true;

  void load(SharedPreferences p) {
    haptics = p.getBool('haptics') ?? true;
    deadzone = p.getDouble('deadzone') ?? 0.10;
    invertY = p.getBool('invertY') ?? false;
    swapSticks = p.getBool('swapSticks') ?? false;
    keepScreenOn = p.getBool('keepScreenOn') ?? true;
  }

  Future<void> save(SharedPreferences p) async {
    await p.setBool('haptics', haptics);
    await p.setDouble('deadzone', deadzone);
    await p.setBool('invertY', invertY);
    await p.setBool('swapSticks', swapSticks);
    await p.setBool('keepScreenOn', keepScreenOn);
  }
}

Color faceColor(PadLayout l, String id) {
  final acc = Color(l.accent);
  if (!l.colorFaces) return acc;
  switch (id) {
    case 'a':
      return const Color(0xFF4CAF50);
    case 'b':
      return const Color(0xFFE53935);
    case 'x':
      return const Color(0xFF2196F3);
    case 'y':
      return const Color(0xFFFFC107);
    default:
      return acc;
  }
}
