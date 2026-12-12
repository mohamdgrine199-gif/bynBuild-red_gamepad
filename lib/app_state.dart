import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'hid_service.dart';
import 'l10n.dart';
import 'models.dart';

class HidStatus {
  int sdk = 0;
  bool btAvailable = true;
  bool enabled = false;
  bool profileReady = false;
  bool registered = false;
  bool connected = false;
  int state = 0;
  String? deviceName;
  String? deviceAddress;
  bool? supported;
  String? reason;

  void applyMap(Map<String, dynamic> m) {
    sdk = (m['sdk'] as num?)?.toInt() ?? sdk;
    btAvailable = m['bluetoothAvailable'] as bool? ?? btAvailable;
    enabled = m['enabled'] as bool? ?? enabled;
    profileReady = m['profileReady'] as bool? ?? profileReady;
    registered = m['registered'] as bool? ?? registered;
    connected = m['connected'] as bool? ?? connected;
    state = (m['state'] as num?)?.toInt() ?? state;
    deviceName = m['deviceName'] as String?;
    deviceAddress = m['deviceAddress'] as String?;
    if (!btAvailable) {
      supported = false;
      reason = 'no_bluetooth';
    } else if (sdk != 0 && sdk < 28) {
      supported = false;
      reason = 'android_version';
    }
  }
}

class BtDevice {
  BtDevice(this.name, this.address, this.bonded);

  final String name;
  final String address;
  final bool bonded;

  factory BtDevice.fromMap(Map<dynamic, dynamic> m) {
    final address = (m['address'] as String?) ?? '';
    final rawName = (m['name'] as String?)?.trim() ?? '';
    return BtDevice(rawName.isEmpty ? address : rawName, address, m['bonded'] == true);
  }
}

class AppState extends ChangeNotifier {
  late SharedPreferences prefs;
  bool ar = true;
  final AppSettings settings = AppSettings();
  List<PadLayout> layouts = [];
  String activeId = '';
  final List<String> errorLog = [];
  HidStatus hid = HidStatus();
  List<BtDevice> bonded = [];
  List<BtDevice> found = [];
  bool scanning = false;
  bool busy = false;
  String? banner;
  bool bannerIsError = false;
  final HidService service = HidService();
  StreamSubscription<dynamic>? _sub;
  int _sendFailures = 0;

  String t(String key) => trLang(key, ar);

  PadLayout get active {
    for (final l in layouts) {
      if (l.id == activeId) return l;
    }
    return layouts.first;
  }

  // ------------------------------------------------------------------ init

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    ar = prefs.getBool('ar') ?? true;
    settings.load(prefs);
    final raw = prefs.getStringList('layouts') ?? <String>[];
    for (final s in raw) {
      try {
        final j = jsonDecode(s);
        if (j is Map<String, dynamic>) layouts.add(PadLayout.fromJson(j));
      } catch (e) {
        log('Layout load error: $e');
      }
    }
    if (layouts.isEmpty) {
      layouts.add(PadLayout(id: newId(), name: ar ? 'الافتراضي' : 'Default'));
    }
    activeId = prefs.getString('activeId') ?? layouts.first.id;
    if (!layouts.any((l) => l.id == activeId)) activeId = layouts.first.id;
    await _persistLayouts();
    _sub = service.events.listen(_onEvent, onError: (Object e) {
      log('Event channel error: $e');
    });
    notifyListeners();
    await refreshStatus();
    await refreshBonded();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  // --------------------------------------------------------------- logging

  void log(String msg) {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final ss = now.second.toString().padLeft(2, '0');
    errorLog.insert(0, '[$hh:$mm:$ss] $msg');
    if (errorLog.length > 200) errorLog.removeLast();
  }

  void clearLog() {
    errorLog.clear();
    notifyListeners();
  }

  void _err(String msg) {
    banner = msg;
    bannerIsError = true;
    log(msg);
    notifyListeners();
  }

  void _info(String msg) {
    banner = msg;
    bannerIsError = false;
    notifyListeners();
  }

  String _fmt(Object e) {
    if (e is PlatformException) return '${e.code}: ${e.message ?? ''}';
    return e.toString();
  }

  // -------------------------------------------------------------- settings

  void setLanguage(bool arabic) {
    ar = arabic;
    prefs.setBool('ar', arabic);
    notifyListeners();
  }

  void updateSettings(void Function() change) {
    change();
    settings.save(prefs);
    notifyListeners();
  }

  Future<void> setKeepScreenOn(bool on) async {
    try {
      await service.keepScreenOn(on);
    } catch (e) {
      log('keepScreenOn: ${_fmt(e)}');
    }
  }

  // --------------------------------------------------------------- layouts

  Future<void> _persistLayouts() async {
    await prefs.setStringList(
        'layouts', layouts.map((l) => jsonEncode(l.toJson())).toList());
    await prefs.setString('activeId', activeId);
  }

  void saveLayout(PadLayout l) {
    final i = layouts.indexWhere((x) => x.id == l.id);
    if (i >= 0) {
      layouts[i] = l;
    } else {
      layouts.add(l);
    }
    _persistLayouts();
    notifyListeners();
  }

  void addLayouts(List<PadLayout> ls) {
    if (ls.isEmpty) return;
    layouts.addAll(ls);
    activeId = ls.first.id;
    _persistLayouts();
    notifyListeners();
  }

  void deleteLayout(String id) {
    if (layouts.length <= 1) return;
    layouts.removeWhere((l) => l.id == id);
    if (activeId == id) activeId = layouts.first.id;
    _persistLayouts();
    notifyListeners();
  }

  void setActive(String id) {
    activeId = id;
    _persistLayouts();
    notifyListeners();
  }

  PadLayout duplicateLayout(PadLayout l) {
    final c = PadLayout.fromJson(l.toJson(), id: newId());
    c.name = '${l.name} (2)';
    layouts.add(c);
    _persistLayouts();
    notifyListeners();
    return c;
  }

  // ------------------------------------------------------------- bluetooth

  void _onEvent(dynamic e) {
    if (e is! Map) return;
    switch (e['type']) {
      case 'status':
        hid.applyMap(Map<String, dynamic>.from(e));
        break;
      case 'device':
        final d = BtDevice.fromMap(e);
        if (d.address.isNotEmpty && !found.any((x) => x.address == d.address)) {
          found.add(d);
        }
        break;
      case 'discovery':
        scanning = e['running'] == true;
        break;
      case 'bond':
        refreshBonded();
        break;
      case 'error':
        log('${e['message']}');
        break;
    }
    notifyListeners();
  }

  Future<void> refreshStatus() async {
    try {
      hid.applyMap(await service.getStatus());
    } catch (e) {
      log('getStatus: ${_fmt(e)}');
    }
    notifyListeners();
  }

  Future<void> refreshBonded() async {
    try {
      if (!await service.hasPermissions()) return;
      final l = await service.bondedDevices();
      bonded = l.map(BtDevice.fromMap).toList();
    } catch (e) {
      log('bondedDevices: ${_fmt(e)}');
    }
    notifyListeners();
  }

  String unsupportedMessage() => t('reason_${hid.reason ?? 'no_profile'}');

  Future<bool> _waitFor(bool Function() cond, int ms) async {
    var waited = 0;
    while (waited < ms) {
      if (cond()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      waited += 100;
    }
    return cond();
  }

  /// Full activation: permissions -> Bluetooth on -> HID profile -> register.
  Future<void> setupGamepadMode() async {
    if (busy) return;
    busy = true;
    banner = null;
    notifyListeners();
    try {
      if (!await service.hasPermissions()) {
        final ok = await service.requestPermissions();
        if (!ok) {
          _err(t('err_permission'));
          return;
        }
      }
      await refreshStatus();
      if (!hid.btAvailable) {
        hid.supported = false;
        hid.reason = 'no_bluetooth';
        _err(unsupportedMessage());
        return;
      }
      if (!hid.enabled) {
        final ok = await service.enableBluetooth();
        if (!ok) {
          _err(t('err_bt_off'));
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 600));
        await refreshStatus();
      }
      final init = await service.initialize();
      if (init['supported'] != true) {
        hid.supported = false;
        hid.reason = (init['reason'] as String?) ?? 'no_profile';
        _err(unsupportedMessage());
        return;
      }
      hid.supported = true;
      final reg = await service.registerApp();
      if (!reg) {
        _err(t('err_register'));
        return;
      }
      final ok = await _waitFor(() => hid.registered, 4000);
      if (ok) {
        _info(t('ok_registered'));
      } else {
        _err(t('err_register_timeout'));
      }
    } catch (e) {
      _err(_fmt(e));
    } finally {
      busy = false;
      await refreshStatus();
      await refreshBonded();
    }
  }

  Future<void> unregister() async {
    try {
      await service.unregisterApp();
      _info(t('ok_unregistered'));
    } catch (e) {
      _err(_fmt(e));
    }
    await refreshStatus();
  }

  Future<void> makeDiscoverable() async {
    try {
      final ok = await service.makeDiscoverable();
      if (ok) {
        _info(t('ok_discoverable'));
      } else {
        _err(t('err_discoverable'));
      }
    } catch (e) {
      _err(_fmt(e));
    }
  }

  Future<void> startScan() async {
    try {
      if (!await service.hasPermissions()) {
        final ok = await service.requestPermissions();
        if (!ok) {
          _err(t('err_permission'));
          return;
        }
      }
      found = [];
      final ok = await service.startDiscovery();
      if (!ok) _err(t('err_scan'));
    } catch (e) {
      _err(_fmt(e));
    }
    notifyListeners();
  }

  Future<void> stopScan() async {
    try {
      await service.stopDiscovery();
    } catch (e) {
      log('stopDiscovery: ${_fmt(e)}');
    }
  }

  Future<void> pair(BtDevice d) async {
    try {
      final ok = await service.pair(d.address);
      if (!ok) _err(t('err_pair'));
    } catch (e) {
      _err(_fmt(e));
    }
  }

  Future<void> connectTo(BtDevice d) async {
    if (!hid.registered) {
      _err(t('err_not_registered'));
      return;
    }
    try {
      final ok = await service.connect(d.address);
      if (ok) {
        _info('${t('connecting_to')} ${d.name}');
      } else {
        _err(t('err_connect'));
      }
    } catch (e) {
      _err(_fmt(e));
    }
  }

  Future<void> disconnect() async {
    try {
      await service.disconnect();
    } catch (e) {
      _err(_fmt(e));
    }
  }

  Future<void> openBluetoothSettings() async {
    try {
      await service.openBluetoothSettings();
    } catch (e) {
      _err(_fmt(e));
    }
  }

  // ---------------------------------------------------------------- report

  void sendReport(Uint8List r) {
    if (!hid.connected) return;
    _send(r);
  }

  Future<void> _send(Uint8List r) async {
    try {
      final ok = await service.sendReport(r);
      if (ok) {
        _sendFailures = 0;
      } else {
        _sendFailures++;
        if (_sendFailures == 1 || _sendFailures % 300 == 0) {
          log('sendReport returned false ($_sendFailures)');
        }
      }
    } catch (e) {
      _sendFailures++;
      if (_sendFailures == 1 || _sendFailures % 300 == 0) {
        log('sendReport: ${_fmt(e)}');
      }
    }
  }
}

final AppState app = AppState();
