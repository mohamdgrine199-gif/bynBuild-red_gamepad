import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'models.dart';

class ImportResult {
  ImportResult(this.layouts, this.notes, this.error);
  final List<PadLayout> layouts;
  final List<String> notes;
  final String? error;
}

/// Imports gamepad layouts.
///
/// Supported with certainty: RED GAMEPAD layout files (.rgpad / .json with
/// format = red_gamepad_layout).
///
/// MLO: the real structure of the MLO format is not documented, so this class
/// does NOT claim full MLO support. It opens the file (also when it is a ZIP
/// container), lists its structure and tries to recognise standard control
/// names (A/B/X/Y/LB/RB/LT/RT/START/BACK/L1/R1/...) together with their
/// positions in JSON or key=value text entries. Anything it cannot convert is
/// reported in clear words.
class LayoutImporter {
  static const Map<String, String> _alias = {
    'a': 'a', 'b': 'b', 'x': 'x', 'y': 'y',
    'lb': 'lb', 'l1': 'lb', 'leftbumper': 'lb', 'leftshoulder': 'lb',
    'rb': 'rb', 'r1': 'rb', 'rightbumper': 'rb', 'rightshoulder': 'rb',
    'lt': 'lt', 'l2': 'lt', 'lefttrigger': 'lt',
    'rt': 'rt', 'r2': 'rt', 'righttrigger': 'rt',
    'start': 'start', 'menu': 'start',
    'back': 'back', 'select': 'back', 'view': 'back',
    'guide': 'guide', 'home': 'guide', 'xbox': 'guide', 'mode': 'guide',
    'l3': 'l3', 'thumbl': 'l3', 'leftthumb': 'l3',
    'r3': 'r3', 'thumbr': 'r3', 'rightthumb': 'r3',
    'up': 'up', 'dpadup': 'up',
    'down': 'down', 'dpaddown': 'down',
    'left': 'left', 'dpadleft': 'left',
    'right': 'right', 'dpadright': 'right',
    'dpad': 'dpad',
    'ls': 'ls', 'leftstick': 'ls', 'lstick': 'ls', 'joystickleft': 'ls',
    'rs': 'rs', 'rightstick': 'rs', 'rstick': 'rs', 'joystickright': 'rs',
  };

  static const List<String> _nameKeys = [
    'name', 'key', 'button', 'label', 'id', 'type', 'action', 'code',
    'function', 'tag', 'control', 'btn',
  ];
  static const List<String> _xKeys = ['x', 'posx', 'pos_x', 'left', 'centerx', 'cx', 'px'];
  static const List<String> _yKeys = ['y', 'posy', 'pos_y', 'top', 'centery', 'cy', 'py'];

  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static ImportResult importBytes(Uint8List bytes, String fileName, bool ar) {
    String m(String a, String e) => ar ? a : e;
    final notes = <String>[];
    final layouts = <PadLayout>[];
    var baseName = fileName;
    final dot = baseName.lastIndexOf('.');
    if (dot > 0) baseName = baseName.substring(0, dot);
    if (baseName.trim().isEmpty) baseName = 'Imported';

    if (bytes.isEmpty) {
      return ImportResult(layouts, notes, m('الملف فارغ.', 'The file is empty.'));
    }

    final isZip = bytes.length > 4 &&
        bytes[0] == 0x50 &&
        bytes[1] == 0x4B &&
        (bytes[2] == 0x03 || bytes[2] == 0x05 || bytes[2] == 0x07);

    if (isZip) {
      Archive archive;
      try {
        archive = ZipDecoder().decodeBytes(bytes);
      } catch (e) {
        return ImportResult(layouts, notes,
            m('تعذّر فتح ملف ZIP (قد يكون تالفاً أو مشفّراً): $e', 'Could not open the ZIP (corrupt or encrypted?): $e'));
      }
      final files = archive.files.where((f) => f.isFile).toList();
      notes.add(m('الملف حاوية ZIP تحتوي ${files.length} ملفاً.', 'The file is a ZIP container with ${files.length} entries.'));
      for (final f in files.take(20)) {
        notes.add('• ${f.name} (${f.size} B)');
      }
      if (files.length > 20) notes.add('• …');
      for (final f in files) {
        final data = f.content;
        if (data is! List<int>) continue;
        final entry = Uint8List.fromList(data);
        final res = _convertOne(entry, f.name, ar, notes);
        if (res != null) layouts.add(res);
      }
    } else {
      final res = _convertOne(bytes, fileName, ar, notes);
      if (res != null) layouts.add(res);
    }

    // Use the file name for generically converted layouts.
    for (var i = 0; i < layouts.length; i++) {
      if (layouts[i].name == 'Layout') {
        layouts[i].name = layouts.length == 1 ? baseName : '$baseName ${i + 1}';
      }
    }

    if (layouts.isEmpty) {
      final head = bytes.take(16).map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
      notes.add(m('أول 16 بايت: $head', 'First 16 bytes: $head'));
      return ImportResult(
        layouts,
        notes,
        m(
          'لم يتم العثور على تخطيط يمكن تحويله. هذا الإصدار لا يملك محوّلاً كاملاً لتنسيق MLO لأن بنيته غير موثّقة؛ يمكنه فقط قراءة ملفات JSON / نص (مفتاح=قيمة) تحتوي أسماء أزرار معروفة. أرسل ملف MLO نموذجياً لبناء المحوّل المناسب.',
          'No convertible layout was found. This version has no full MLO converter because the format is undocumented; it can only read JSON / key=value text entries with well-known button names. Provide a sample MLO file to build the proper converter.',
        ),
      );
    }
    return ImportResult(layouts, notes, null);
  }

  static PadLayout? _convertOne(Uint8List data, String name, bool ar, List<String> notes) {
    String m(String a, String e) => ar ? a : e;
    String text;
    try {
      text = utf8.decode(data);
    } catch (_) {
      notes.add(m('«$name»: ملف ثنائي غير مقروء كنص — غير مدعوم.', '"$name": binary file, not readable as text — unsupported.'));
      return null;
    }
    if (text.startsWith('\uFEFF')) text = text.substring(1);
    final trimmed = text.trimLeft();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      dynamic root;
      try {
        root = jsonDecode(trimmed);
      } catch (e) {
        notes.add(m('«$name»: JSON غير صالح.', '"$name": invalid JSON.'));
        return null;
      }
      if (root is Map<String, dynamic> && root['format'] == 'red_gamepad_layout') {
        notes.add(m('«$name»: تخطيط RED GAMEPAD أصلي.', '"$name": native RED GAMEPAD layout.'));
        return PadLayout.fromJson(root, id: newId());
      }
      return _fromGenericJson(root, name, ar, notes);
    }

    if (trimmed.startsWith('<')) {
      notes.add(m('«$name»: ملف XML — التحويل غير مدعوم في هذا الإصدار.', '"$name": XML file — conversion is not supported in this version.'));
      return null;
    }

    return _fromKeyValue(text, name, ar, notes);
  }

  // --------------------------------------------------------- generic JSON

  static PadLayout? _fromGenericJson(dynamic root, String name, bool ar, List<String> notes) {
    String m(String a, String e) => ar ? a : e;
    final seen = <String>{};
    final pos = <String, List<double>>{};
    _collect(root, seen, pos, 0);
    seen.remove('');
    if (seen.isEmpty) {
      notes.add(m('«$name»: لا توجد أسماء أزرار معروفة.', '"$name": no known button names found.'));
      return null;
    }
    final layout = PadLayout(id: newId(), name: 'Layout');
    notes.add(m('«$name»: تم التعرف على ${seen.length} عنصر تحكم: ${seen.join(', ')}.',
        '"$name": recognised ${seen.length} controls: ${seen.join(', ')}.'));

    if (pos.isNotEmpty) {
      var maxV = 0.0;
      for (final p in pos.values) {
        maxV = [maxV, p[0].abs(), p[1].abs()].reduce((a, b) => a > b ? a : b);
      }
      double? div;
      if (maxV <= 1.0) {
        div = 1.0;
      } else if (maxV <= 100.0) {
        div = 100.0;
      }
      if (div == null) {
        notes.add(m('المواضع بالبكسل ولا يمكن تحويلها (حجم الشاشة غير معروف) — تم استخدام المواضع الافتراضية.',
            'Positions are in pixels and cannot be converted (screen size unknown) — default positions used.'));
      } else {
        var n = 0;
        for (final e in pos.entries) {
          if (kPositionIds.contains(e.key)) {
            layout.positions[e.key] = [
              (e.value[0] / div).clamp(0.03, 0.97).toDouble(),
              (e.value[1] / div).clamp(0.03, 0.97).toDouble(),
            ];
            n++;
          }
        }
        notes.add(m('تم تطبيق $n موضعاً.', 'Applied $n positions.'));
      }
    } else {
      notes.add(m('لا توجد مواضع قابلة للقراءة — تم استخدام المواضع الافتراضية.', 'No readable positions — default positions used.'));
    }
    return layout;
  }

  static double? _num(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  static List<double>? _xy(Map<String, dynamic> lower) {
    double? x, y;
    for (final k in _xKeys) {
      if (lower.containsKey(k)) {
        x = _num(lower[k]);
        if (x != null) break;
      }
    }
    for (final k in _yKeys) {
      if (lower.containsKey(k)) {
        y = _num(lower[k]);
        if (y != null) break;
      }
    }
    if (x != null && y != null) return [x, y];
    return null;
  }

  static void _collect(dynamic node, Set<String> seen, Map<String, List<double>> pos, int depth) {
    if (depth > 12) return;
    if (node is List) {
      for (final v in node) {
        _collect(v, seen, pos, depth + 1);
      }
      return;
    }
    if (node is! Map) return;

    final lower = <String, dynamic>{
      for (final e in node.entries) e.key.toString().toLowerCase(): e.value
    };

    // {"name": "A", "x": .., "y": ..}
    for (final k in _nameKeys) {
      final v = lower[k];
      if (v is String) {
        final id = _alias[_norm(v)];
        if (id != null) {
          seen.add(id);
          final xy = _xy(lower);
          if (xy != null) pos.putIfAbsent(id, () => xy);
          break;
        }
      }
    }

    // {"A": {"x": .., "y": ..}}
    for (final e in node.entries) {
      final id = _alias[_norm(e.key.toString())];
      if (id != null && e.value is Map) {
        seen.add(id);
        final inner = <String, dynamic>{
          for (final ie in (e.value as Map).entries) ie.key.toString().toLowerCase(): ie.value
        };
        final xy = _xy(inner);
        if (xy != null) pos.putIfAbsent(id, () => xy);
      }
    }

    for (final v in node.values) {
      if (v is Map || v is List) _collect(v, seen, pos, depth + 1);
    }
  }

  // -------------------------------------------------------------- key=value

  static PadLayout? _fromKeyValue(String text, String name, bool ar, List<String> notes) {
    String m(String a, String e) => ar ? a : e;
    final layout = PadLayout(id: newId(), name: 'Layout');
    var count = 0;
    for (var line in const LineSplitter().convert(text)) {
      final c = line.indexOf('#');
      if (c >= 0) line = line.substring(0, c);
      line = line.trim();
      if (line.isEmpty || line.startsWith(';') || line.startsWith('//')) continue;
      final sep = line.contains('=') ? '=' : (line.contains(':') ? ':' : '');
      if (sep.isEmpty) continue;
      final i = line.indexOf(sep);
      final k = _alias[_norm(line.substring(0, i))];
      final v = _alias[_norm(line.substring(i + 1))];
      if (k != null && v != null && kControlIds.contains(k) && kControlIds.contains(v)) {
        layout.mapping[k] = v;
        count++;
      }
    }
    if (count == 0) {
      notes.add(m('«$name»: لا توجد أزواج مفتاح=قيمة معروفة.', '"$name": no known key=value pairs.'));
      return null;
    }
    notes.add(m('«$name»: تم قراءة $count تعيين للأزرار.', '"$name": read $count button mappings.'));
    return layout;
  }
}
