import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:xml/xml.dart';

const _cyan = Color(0xFF00D7F2);
const _channel = MethodChannel('red_gamepad/hid');

void main() => runApp(const RedGamepadApp());

class RedGamepadApp extends StatelessWidget {
  const RedGamepadApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'RED GAMEPAD',
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData.dark(useMaterial3: true).copyWith(
          scaffoldBackgroundColor: const Color(0xFF080D18),
          colorScheme: const ColorScheme.dark(primary: _cyan, secondary: _cyan),
        ),
        home: const ControllerScreen(),
      );
}

class ControllerScreen extends StatefulWidget {
  const ControllerScreen({super.key});
  @override
  State<ControllerScreen> createState() => _ControllerScreenState();
}

class _ControllerScreenState extends State<ControllerScreen> {
  bool _ready = false;
  bool _connected = false;
  String _status = 'غير متصل';
  List<Map<String, String>> _devices = [];
  String? _layoutName;
  int _layoutControls = 0;
  final Set<int> _buttons = {};
  final Map<String, double> _axes = {'lx': 0, 'ly': 0, 'rx': 0, 'ry': 0, 'lt': 0, 'rt': 0};

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'connection') {
        final v = call.arguments == true;
        if (mounted) setState(() { _connected = v; _status = v ? 'متصل بالحاسوب' : 'غير متصل'; });
      } else if (call.method == 'ready') {
        final v = call.arguments == true;
        if (mounted) setState(() { _ready = v; _status = v ? 'Bluetooth HID جاهز' : 'Bluetooth HID غير مسجل'; });
      }
    });
    _initHid();
  }

  Future<void> _initHid() async {
    try {
      final result = await _channel.invokeMethod<bool>('initialize') ?? false;
      if (mounted) setState(() { _ready = result; _status = result ? 'جاهز للاتصال' : 'الهاتف لا يدعم Bluetooth HID'; });
    } on PlatformException catch (e) {
      if (mounted) setState(() => _status = e.message ?? 'تعذر تشغيل Bluetooth HID');
    }
  }

  Future<void> _loadDevices() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('pairedDevices') ?? [];
      if (!mounted) return;
      setState(() => _devices = raw.map((e) => Map<String, String>.from(e as Map)).toList());
      if (_devices.isEmpty) _show('لا توجد أجهزة مقترنة. افتح إعدادات Bluetooth في Windows واقرن الهاتف أولاً.');
      else _chooseDevice();
    } on PlatformException catch (e) { _show(e.message ?? 'تعذر قراءة الأجهزة'); }
  }

  Future<void> _chooseDevice() async {
    final selected = await showModalBottomSheet<Map<String, String>>(
      context: context,
      backgroundColor: const Color(0xFF121D30),
      builder: (ctx) => SafeArea(child: ListView(shrinkWrap: true, children: [
        const ListTile(title: Text('اختر الحاسوب المقترن', textAlign: TextAlign.center)),
        ..._devices.map((d) => ListTile(leading: const Icon(Icons.computer), title: Text(d['name'] ?? 'PC'), subtitle: Text(d['address'] ?? ''), onTap: () => Navigator.pop(ctx, d))),
      ])),
    );
    if (selected == null) return;
    try {
      final ok = await _channel.invokeMethod<bool>('connect', {'address': selected['address']}) ?? false;
      if (!ok) _show('لم يبدأ الاتصال. تأكد من إقران الهاتف من Windows ثم أعد المحاولة.');
    } on PlatformException catch (e) { _show(e.message ?? 'فشل الاتصال'); }
  }

  Future<void> _send() async {
    if (!_connected) return;
    try {
      await _channel.invokeMethod('input', {
        'buttons': _buttons.toList(),
        'lx': _axes['lx'], 'ly': _axes['ly'], 'rx': _axes['rx'], 'ry': _axes['ry'],
        'lt': _axes['lt'], 'rt': _axes['rt'],
      });
    } catch (_) {}
  }

  void _button(int id, bool down) {
    setState(() { down ? _buttons.add(id) : _buttons.remove(id); });
    _send();
  }

  void _axis(String key, double value) {
    _axes[key] = value.clamp(-1.0, 1.0).toDouble();
    _send();
  }

  Future<void> _importMlo() async {
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['mlo', 'zip'], withData: true);
      if (result == null) return;
      final bytes = result.files.single.bytes;
      if (bytes == null) throw Exception('تعذر قراءة الملف');
      final archive = ZipDecoder().decodeBytes(bytes);
      ArchiveFile? entry;
      for (final f in archive.files) {
        if (f.name.toLowerCase().endsWith('layout.xml')) { entry = f; break; }
      }
      if (entry == null) throw Exception('الملف لا يحتوي على layout.xml صالح');
      final doc = XmlDocument.parse(String.fromCharCodes(entry.content as List<int>));
      final root = doc.rootElement;
      final count = root.findAllElements('button').length + root.findAllElements('joystick').length;
      final name = root.getAttribute('name') ?? result.files.single.name;
      if (mounted) setState(() { _layoutName = name; _layoutControls = count; });
      _show('تم استيراد $name — عدد عناصر التحكم: $count.');
    } catch (e) { _show('تعذر استيراد MLO: $e'); }
  }

  Future<void> _loadSampleMlo() async {
    try {
      final data = await rootBundle.load('sample/Xbox360 controller(P1)(1).mlo');
      final archive = ZipDecoder().decodeBytes(data.buffer.asUint8List());
      ArchiveFile? entry;
      for (final f in archive.files) {
        if (f.name.toLowerCase().endsWith('layout.xml')) { entry = f; break; }
      }
      if (entry == null) throw Exception('الملف التجريبي غير صالح');
      final doc = XmlDocument.parse(String.fromCharCodes(entry.content as List<int>));
      final root = doc.rootElement;
      final count = root.findAllElements('button').length + root.findAllElements('joystick').length;
      if (mounted) setState(() { _layoutName = root.getAttribute('name') ?? 'Xbox 360'; _layoutControls = count; });
      _show('تم تحميل تخطيط Xbox 360 المرفق.');
    } catch (e) { _show('تعذر تحميل التخطيط: $e'); }
  }

  void _show(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text, textAlign: TextAlign.center)));

  @override
  void dispose() {
    _channel.invokeMethod('disconnect');
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      return Stack(children: [
        Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [const Color(0xFF080D18), const Color(0xFF09232D).withOpacity(.8), const Color(0xFF080D18)], begin: Alignment.topLeft, end: Alignment.bottomRight)))),
        Positioned(left: 10, top: 4, child: Row(children: [
          _smallAction(_connected ? 'متصل' : 'Bluetooth', _connected ? Icons.bluetooth_connected : Icons.bluetooth, _connected ? null : _loadDevices),
          const SizedBox(width: 8), _smallAction('استيراد MLO', Icons.file_open, _importMlo),
          const SizedBox(width: 6), _smallAction('Xbox 360', Icons.gamepad, _loadSampleMlo),
          const SizedBox(width: 6), _smallAction('Wi-Fi', Icons.wifi, () => _show('اتصال Wi-Fi يحتاج مستقبلاً على Windows. بما أنك طلبت تطبيق هاتف فقط، لن أدّعي أنه يعمل دون برنامج استقبال على الحاسوب.')),
          const SizedBox(width: 6), _smallAction('USB', Icons.usb, () => _show('USB HID يحتاج Root ودعم USB Gadget في Kernel الهاتف. هذا غير متاح كتطبيق عادي على كل الأجهزة.')),
          const SizedBox(width: 6), _smallAction('فحص HID', Icons.refresh, _initHid),
        ])),
        Positioned(right: 12, top: 10, child: Text(_status, style: TextStyle(color: _connected ? _cyan : Colors.white70, fontSize: 12))),
        Positioned(left: w*.02, top: h*.29, width: w*.23, height: h*.58, child: _stick('lx','ly')),
        Positioned(left: w*.28, top: h*.54, width: w*.12, height: h*.08, child: _dpad()),
        Positioned(left: w*.48, top: h*.54, width: w*.12, height: h*.08, child: _stick('rx','ry')),
        Positioned(left: w*.31, top: h*.17, width: w*.34, height: h*.23, child: Column(children: [
          Expanded(child: Row(children: [Expanded(child: _gameButton('Back', 5)), const SizedBox(width: 12), Expanded(child: _gameButton('Start', 4))])),
          const SizedBox(height: 8), Expanded(child: Row(children: [Expanded(child: _gameButton('LS', 6)), const SizedBox(width: 12), Expanded(child: _gameButton('RS', 7))])),
        ])),
        Positioned(left: w*.02, right: w*.02, top: h*.02, height: h*.10, child: Row(children: [
          Expanded(child: _gameButton('LT', 16)), const SizedBox(width: 8), Expanded(child: _gameButton('LB', 8)), const SizedBox(width: 8), Expanded(child: _gameButton('Guide', 10)), const SizedBox(width: 8), Expanded(child: _gameButton('RB', 9)), const SizedBox(width: 8), Expanded(child: _gameButton('RT', 17)),
        ])),
        Positioned(right: w*.04, top: h*.22, width: w*.36, height: h*.60, child: _faceButtons()),
        if (_layoutName != null) Positioned(bottom: 2, left: 8, child: Text('MLO: $_layoutName ($_layoutControls)', style: const TextStyle(color: Colors.white54, fontSize: 10))),
        if (!_ready) Positioned(bottom: 2, right: 8, child: const Text('Bluetooth HID غير جاهز — اضغط فحص HID', style: TextStyle(color: Colors.orangeAccent, fontSize: 10))),
      ]);
    })),
  );

  Widget _smallAction(String label, IconData icon, VoidCallback? onTap) => OutlinedButton.icon(onPressed: onTap, icon: Icon(icon, size: 15), label: Text(label, style: const TextStyle(fontSize: 11)), style: OutlinedButton.styleFrom(foregroundColor: _cyan, side: const BorderSide(color: _cyan), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), minimumSize: Size.zero));

  Widget _gameButton(String label, int id) => GestureDetector(onTapDown: (_) => _button(id, true), onTapUp: (_) => _button(id, false), onTapCancel: () => _button(id, false), child: Container(alignment: Alignment.center, decoration: BoxDecoration(color: const Color(0xFF111B2B).withOpacity(.88), border: Border.all(color: _cyan.withOpacity(.45), width: 1.2), borderRadius: BorderRadius.circular(28)), child: Text(label, style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 13, fontWeight: FontWeight.w600))));

  Widget _faceButtons() => LayoutBuilder(builder: (ctx, c) {
    final bw = c.maxWidth*.36, bh = c.maxHeight*.38;
    Widget b(String label, int id, double x, double y) => Positioned(left: x, top: y, width: bw, height: bh, child: _gameButton(label,id));
    return Stack(children: [b('Y',15,c.maxWidth*.32,0), b('X',14,0,c.maxHeight*.31), b('B',13,c.maxWidth*.64,c.maxHeight*.31), b('A',12,c.maxWidth*.32,c.maxHeight*.62)]);
  });

  Widget _stick(String x, String y) => LayoutBuilder(builder: (ctx,c) {
    final d = c.biggest.shortestSide;
    return GestureDetector(onPanDown: (e) => _moveStick(e.localPosition,c.biggest,x,y), onPanUpdate: (e) => _moveStick(e.localPosition,c.biggest,x,y), onPanEnd: (_) { _axis(x,0); _axis(y,0); }, child: Center(child: Container(width:d*.82,height:d*.82,decoration:BoxDecoration(shape:BoxShape.circle,color:const Color(0xFF111B2B),border:Border.all(color:_cyan,width:1.4)),child: Center(child: Container(width:d*.28,height:d*.28,decoration:const BoxDecoration(shape:BoxShape.circle,color:_cyan))))));
  });
  void _moveStick(Offset p, Size size, String x, String y) {
    final center = Offset(size.width/2,size.height/2); final radius = size.shortestSide*.38;
    final delta = p-center; final scale = delta.distance > radius ? radius/delta.distance : 1.0;
    _axis(x, delta.dx*scale/radius); _axis(y, delta.dy*scale/radius);
  }

  Widget _dpad() => LayoutBuilder(builder: (ctx,c) {
    Widget key(String label,int id) => Expanded(child: _gameButton(label,id));
    return Column(children:[Expanded(child: Row(children:[const Spacer(),key('↑',0),const Spacer()])),const SizedBox(height:4),Expanded(child: Row(children:[key('←',2),const SizedBox(width:4),key('→',3)])),const SizedBox(height:4),Expanded(child: Row(children:[const Spacer(),key('↓',1),const Spacer()]))]);
  });
}
