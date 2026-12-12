import 'dart:typed_data';
import 'package:flutter/services.dart';

/// Thin wrapper over the native Kotlin Bluetooth HID implementation.
class HidService {
  static const MethodChannel _m = MethodChannel('red_gamepad/hid');
  static const EventChannel _e = EventChannel('red_gamepad/events');

  Stream<dynamic> get events => _e.receiveBroadcastStream();

  Future<bool> hasPermissions() async =>
      (await _m.invokeMethod<bool>('hasPermissions')) ?? false;

  Future<bool> requestPermissions() async =>
      (await _m.invokeMethod<bool>('requestPermissions')) ?? false;

  Future<Map<String, dynamic>> getStatus() async =>
      (await _m.invokeMapMethod<String, dynamic>('getStatus')) ??
      <String, dynamic>{};

  Future<bool> enableBluetooth() async =>
      (await _m.invokeMethod<bool>('enableBluetooth')) ?? false;

  Future<Map<String, dynamic>> initialize() async =>
      (await _m.invokeMapMethod<String, dynamic>('initialize')) ??
      <String, dynamic>{};

  Future<bool> registerApp() async =>
      (await _m.invokeMethod<bool>('registerApp')) ?? false;

  Future<bool> unregisterApp() async =>
      (await _m.invokeMethod<bool>('unregisterApp')) ?? false;

  Future<bool> makeDiscoverable() async =>
      (await _m.invokeMethod<bool>('makeDiscoverable')) ?? false;

  Future<List<Map<dynamic, dynamic>>> bondedDevices() async =>
      (await _m.invokeListMethod<Map<dynamic, dynamic>>('bondedDevices')) ??
      <Map<dynamic, dynamic>>[];

  Future<bool> startDiscovery() async =>
      (await _m.invokeMethod<bool>('startDiscovery')) ?? false;

  Future<bool> stopDiscovery() async =>
      (await _m.invokeMethod<bool>('stopDiscovery')) ?? false;

  Future<bool> pair(String address) async =>
      (await _m.invokeMethod<bool>('pair', {'address': address})) ?? false;

  Future<bool> connect(String address) async =>
      (await _m.invokeMethod<bool>('connect', {'address': address})) ?? false;

  Future<bool> disconnect() async =>
      (await _m.invokeMethod<bool>('disconnect')) ?? false;

  Future<bool> sendReport(Uint8List data) async =>
      (await _m.invokeMethod<bool>('sendReport', data)) ?? false;

  Future<void> openBluetoothSettings() async {
    await _m.invokeMethod<bool>('openBluetoothSettings');
  }

  Future<void> keepScreenOn(bool on) async {
    await _m.invokeMethod<bool>('keepScreenOn', on);
  }
}
