package com.example.red_gamepad

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHidDevice
import android.bluetooth.BluetoothHidDeviceAppSdpSettings
import android.bluetooth.BluetoothProfile
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executor

class MainActivity : FlutterActivity() {
    private val channelName = "red_gamepad/hid"
    private var hid: BluetoothHidDevice? = null
    private var adapter: BluetoothAdapter? = null
    private var connected: BluetoothDevice? = null
    private var channel: MethodChannel? = null
    private var registered = false
    private val executor = Executor { command -> Handler(Looper.getMainLooper()).post(command) }

    private val descriptor = byteArrayOf(
        0x05, 0x01, 0x09, 0x05, 0xA1.toByte(), 0x01,
        0x85.toByte(), 0x01, 0x05, 0x09, 0x19, 0x01, 0x29, 0x12,
        0x15, 0x00, 0x25, 0x01, 0x95.toByte(), 0x12, 0x75, 0x01, 0x81.toByte(), 0x02,
        0x05, 0x01, 0x09, 0x30, 0x09, 0x31, 0x09, 0x33, 0x09, 0x34,
        0x15, 0x81.toByte(), 0x25, 0x7F, 0x75, 0x08, 0x95.toByte(), 0x04, 0x81.toByte(), 0x02,
        0xC0.toByte()
    )

    private val hidCallback = object : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(device: BluetoothDevice?, plugged: Boolean) {
            registered = plugged
            channel?.invokeMethod("ready", plugged)
        }
        override fun onConnectionStateChanged(device: BluetoothDevice, state: Int) {
            connected = if (state == BluetoothProfile.STATE_CONNECTED) device else null
            channel?.invokeMethod("connection", connected != null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "initialize" -> result.success(initializeHid())
                "pairedDevices" -> {
                    if (!hasBluetoothPermission()) { requestBluetoothPermissions(); result.error("PERMISSION", "امنح صلاحية Bluetooth ثم أعد المحاولة", null) }
                    else result.success(pairedDevices())
                }
                "connect" -> {
                    if (!hasBluetoothPermission()) { requestBluetoothPermissions(); result.error("PERMISSION", "صلاحية Bluetooth مطلوبة", null) }
                    else {
                        val address = call.argument<String>("address")
                        val device = try { adapter?.getRemoteDevice(address) } catch (_: Exception) { null }
                        result.success(device != null && hid?.connect(device) == true)
                    }
                }
                "input" -> {
                    sendInput(call.arguments as? Map<String, Any> ?: emptyMap())
                    result.success(true)
                }
                "disconnect" -> { connected?.let { hid?.disconnect(it) }; result.success(true) }
                else -> result.notImplemented()
            }
        }
    }

    private fun hasBluetoothPermission(): Boolean = Build.VERSION.SDK_INT < 31 ||
        (checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED &&
         checkSelfPermission(Manifest.permission.BLUETOOTH_ADVERTISE) == PackageManager.PERMISSION_GRANTED)

    private fun requestBluetoothPermissions() {
        if (Build.VERSION.SDK_INT >= 31) ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_ADVERTISE), 701)
    }

    private fun initializeHid(): Boolean {
        if (Build.VERSION.SDK_INT < 28) return false
        if (!hasBluetoothPermission()) { requestBluetoothPermissions(); return false }
        adapter = BluetoothAdapter.getDefaultAdapter() ?: return false
        adapter?.getProfileProxy(this, object : BluetoothProfile.ServiceListener {
            override fun onServiceConnected(profile: Int, proxy: BluetoothProfile) {
                if (profile != BluetoothProfile.HID_DEVICE) return
                hid = proxy as BluetoothHidDevice
                val sdp = BluetoothHidDeviceAppSdpSettings("RED GAMEPAD", "Android Xbox-style controller", "RED GAMEPAD", BluetoothHidDevice.SUBCLASS2_GAMEPAD, descriptor)
                hid?.registerApp(sdp, null, null, executor, hidCallback)
                try {
                    startActivity(Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE).putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, 300))
                } catch (_: Exception) { }
            }
            override fun onServiceDisconnected(profile: Int) { hid = null; registered = false; connected = null; channel?.invokeMethod("connection", false) }
        }, BluetoothProfile.HID_DEVICE)
        return true
    }

    private fun pairedDevices(): List<Map<String, String>> {
        if (!hasBluetoothPermission()) return emptyList()
        return adapter?.bondedDevices?.map { mapOf("name" to (it.name ?: "Bluetooth device"), "address" to it.address) } ?: emptyList()
    }

    private fun sendInput(args: Map<String, Any>) {
        val device = connected ?: return
        if (!registered || hid == null) return
        val pressed = (args["buttons"] as? List<*>)?.mapNotNull { (it as? Number)?.toInt() }?.toSet() ?: emptySet()
        val report = ByteArray(7)
        for (id in 0..17) if (pressed.contains(id)) report[id / 8] = (report[id / 8].toInt() or (1 shl (id % 8))).toByte()
        fun axis(key: String): Byte {
            val value = (args[key] as? Number)?.toDouble() ?: 0.0
            return (128 + (value.coerceIn(-1.0, 1.0) * 127.0)).toInt().coerceIn(0, 255).toByte()
        }
        report[3] = axis("lx"); report[4] = axis("ly"); report[5] = axis("rx"); report[6] = axis("ry")
        try { hid?.sendReport(device, 1, report) } catch (_: SecurityException) { }
    }

    override fun onDestroy() {
        try {
            connected?.let { hid?.disconnect(it) }
            hid?.unregisterApp()
            hid?.let { adapter?.closeProfileProxy(BluetoothProfile.HID_DEVICE, it) }
        } catch (_: Exception) { }
        super.onDestroy()
    }
}
