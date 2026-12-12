package com.redgamepad.app

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private companion object {
        const val CHANNEL = "red_gamepad/hid"
        const val EVENTS = "red_gamepad/events"
        const val REQ_PERMISSIONS = 7001
        const val REQ_ENABLE_BT = 7002
        const val REQ_DISCOVERABLE = 7003
    }

    private lateinit var hid: HidController

    private var pendingPermissions: MethodChannel.Result? = null
    private var pendingEnable: MethodChannel.Result? = null
    private var pendingDiscoverable: MethodChannel.Result? = null

    private fun requiredPermissions(): Array<String> =
        if (Build.VERSION.SDK_INT >= 31) {
            arrayOf(
                Manifest.permission.BLUETOOTH_CONNECT,
                Manifest.permission.BLUETOOTH_SCAN,
                Manifest.permission.BLUETOOTH_ADVERTISE
            )
        } else {
            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }

    private fun hasPermissions(): Boolean =
        requiredPermissions().all { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        hid = HidController(applicationContext)
        hid.start()

        val messenger = flutterEngine.dartExecutor.binaryMessenger

        EventChannel(messenger, EVENTS).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                hid.sink = events
                hid.emitStatus()
            }

            override fun onCancel(arguments: Any?) {
                hid.sink = null
            }
        })

        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "hasPermissions" -> result.success(hasPermissions())
                    "requestPermissions" -> {
                        if (hasPermissions()) {
                            result.success(true)
                        } else if (pendingPermissions != null) {
                            result.error("busy", "Permission request already running", null)
                        } else {
                            pendingPermissions = result
                            requestPermissions(requiredPermissions(), REQ_PERMISSIONS)
                        }
                    }
                    "getStatus" -> result.success(hid.statusMap())
                    "enableBluetooth" -> {
                        val a = BluetoothAdapter.getDefaultAdapter()
                        if (a == null) {
                            result.error("no_bluetooth", "This device has no Bluetooth adapter", null)
                        } else if (a.isEnabled) {
                            result.success(true)
                        } else if (pendingEnable != null) {
                            result.error("busy", "Enable request already running", null)
                        } else {
                            pendingEnable = result
                            @Suppress("DEPRECATION")
                            startActivityForResult(
                                Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE), REQ_ENABLE_BT
                            )
                        }
                    }
                    "initialize" -> hid.initialize(result)
                    "registerApp" -> result.success(hid.registerApp())
                    "unregisterApp" -> result.success(hid.unregisterApp())
                    "makeDiscoverable" -> {
                        if (pendingDiscoverable != null) {
                            result.error("busy", "Discoverable request already running", null)
                        } else {
                            pendingDiscoverable = result
                            val i = Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE)
                            i.putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, 300)
                            @Suppress("DEPRECATION")
                            startActivityForResult(i, REQ_DISCOVERABLE)
                        }
                    }
                    "bondedDevices" -> result.success(hid.bondedDevices())
                    "startDiscovery" -> result.success(hid.startDiscovery())
                    "stopDiscovery" -> result.success(hid.stopDiscovery())
                    "pair" -> result.success(hid.pair(call.argument<String>("address") ?: ""))
                    "connect" -> result.success(hid.connect(call.argument<String>("address") ?: ""))
                    "disconnect" -> result.success(hid.disconnect())
                    "sendReport" -> {
                        val data = call.arguments as? ByteArray
                        if (data == null) {
                            result.error("bad_args", "Report must be a byte array", null)
                        } else {
                            result.success(hid.sendReport(data))
                        }
                    }
                    "openBluetoothSettings" -> {
                        startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
                        result.success(true)
                    }
                    "keepScreenOn" -> {
                        val on = call.arguments as? Boolean ?: false
                        if (on) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: SecurityException) {
                result.error("permission", e.message ?: "Missing Bluetooth permission", null)
            } catch (e: Exception) {
                result.error("native", e.message ?: e.javaClass.simpleName, null)
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_PERMISSIONS) {
            val r = pendingPermissions
            pendingPermissions = null
            r?.success(grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED })
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            REQ_ENABLE_BT -> {
                val r = pendingEnable
                pendingEnable = null
                r?.success(resultCode == RESULT_OK)
            }
            REQ_DISCOVERABLE -> {
                val r = pendingDiscoverable
                pendingDiscoverable = null
                r?.success(resultCode != RESULT_CANCELED)
            }
        }
    }

    override fun onDestroy() {
        if (::hid.isInitialized) hid.stop()
        super.onDestroy()
    }
}
