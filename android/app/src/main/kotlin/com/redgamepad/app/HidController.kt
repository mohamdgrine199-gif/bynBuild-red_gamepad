package com.redgamepad.app

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHidDevice
import android.bluetooth.BluetoothHidDeviceAppSdpSettings
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Makes the phone act as a Bluetooth HID gamepad using the Android
 * BluetoothHidDevice profile (API 28+).
 *
 * Report layout (Report ID 1, 13 bytes of payload):
 *   bytes 0-1  : 16 buttons (bit0=A, 1=B, 2=X, 3=Y, 4=LB, 5=RB, 6=BACK, 7=START, 8=L3, 9=R3, 10=GUIDE)
 *   byte  2    : hat switch (low nibble, 0 = released, 1=N ... 8=NW)
 *   bytes 3-4  : X  (left stick X,  int16 LE)
 *   bytes 5-6  : Y  (left stick Y,  int16 LE)
 *   bytes 7-8  : Rx (right stick X, int16 LE)
 *   bytes 9-10 : Ry (right stick Y, int16 LE)
 *   byte  11   : Z  (left trigger 0..255)
 *   byte  12   : Rz (right trigger 0..255)
 */
@SuppressLint("MissingPermission")
class HidController(private val context: Context) {

    companion object {
        const val REPORT_ID = 1
        const val REPORT_SIZE = 13

        private val DESCRIPTOR_INTS = intArrayOf(
            0x05, 0x01,             // Usage Page (Generic Desktop)
            0x09, 0x05,             // Usage (Game Pad)
            0xA1, 0x01,             // Collection (Application)
            0x85, REPORT_ID,        //   Report ID (1)
            // 16 buttons
            0x05, 0x09,             //   Usage Page (Button)
            0x19, 0x01,             //   Usage Minimum (1)
            0x29, 0x10,             //   Usage Maximum (16)
            0x15, 0x00,             //   Logical Minimum (0)
            0x25, 0x01,             //   Logical Maximum (1)
            0x75, 0x01,             //   Report Size (1)
            0x95, 0x10,             //   Report Count (16)
            0x81, 0x02,             //   Input (Data,Var,Abs)
            // Hat switch (D-PAD)
            0x05, 0x01,             //   Usage Page (Generic Desktop)
            0x09, 0x39,             //   Usage (Hat switch)
            0x15, 0x01,             //   Logical Minimum (1)
            0x25, 0x08,             //   Logical Maximum (8)
            0x35, 0x00,             //   Physical Minimum (0)
            0x46, 0x3B, 0x01,       //   Physical Maximum (315)
            0x65, 0x14,             //   Unit (Degrees)
            0x75, 0x04,             //   Report Size (4)
            0x95, 0x01,             //   Report Count (1)
            0x81, 0x42,             //   Input (Data,Var,Abs,Null state)
            0x65, 0x00,             //   Unit (None)
            0x75, 0x04,             //   Report Size (4)
            0x95, 0x01,             //   Report Count (1)
            0x81, 0x03,             //   Input (Const,Var,Abs) padding
            // Sticks: X, Y, Rx, Ry (int16)
            0x05, 0x01,             //   Usage Page (Generic Desktop)
            0x09, 0x30,             //   Usage (X)
            0x09, 0x31,             //   Usage (Y)
            0x09, 0x33,             //   Usage (Rx)
            0x09, 0x34,             //   Usage (Ry)
            0x35, 0x00,             //   Physical Minimum (0)
            0x45, 0x00,             //   Physical Maximum (0)
            0x16, 0x01, 0x80,       //   Logical Minimum (-32767)
            0x26, 0xFF, 0x7F,       //   Logical Maximum (32767)
            0x75, 0x10,             //   Report Size (16)
            0x95, 0x04,             //   Report Count (4)
            0x81, 0x02,             //   Input (Data,Var,Abs)
            // Triggers: Z, Rz (uint8)
            0x09, 0x32,             //   Usage (Z)
            0x09, 0x35,             //   Usage (Rz)
            0x15, 0x00,             //   Logical Minimum (0)
            0x26, 0xFF, 0x00,       //   Logical Maximum (255)
            0x75, 0x08,             //   Report Size (8)
            0x95, 0x02,             //   Report Count (2)
            0x81, 0x02,             //   Input (Data,Var,Abs)
            0xC0                    // End Collection
        )

        val DESCRIPTOR: ByteArray = ByteArray(DESCRIPTOR_INTS.size) { DESCRIPTOR_INTS[it].toByte() }
    }

    var sink: EventChannel.EventSink? = null

    private val main = Handler(Looper.getMainLooper())
    private val manager: BluetoothManager? =
        context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
    private val adapter: BluetoothAdapter? = manager?.adapter

    private var hid: BluetoothHidDevice? = null
    private var registered = false
    private var host: BluetoothDevice? = null
    private var connState = BluetoothProfile.STATE_DISCONNECTED
    private var lastReport = ByteArray(REPORT_SIZE)

    private var pendingInit: MethodChannel.Result? = null
    private var receiverRegistered = false

    // ---------------------------------------------------------------- events

    private fun emit(map: Map<String, Any?>) {
        main.post { sink?.success(map) }
    }

    private fun safeName(d: BluetoothDevice?): String? =
        try { d?.name } catch (e: SecurityException) { null }

    fun statusMap(): Map<String, Any?> {
        val enabled = try { adapter?.isEnabled == true } catch (e: SecurityException) { false }
        return mapOf(
            "type" to "status",
            "sdk" to Build.VERSION.SDK_INT,
            "bluetoothAvailable" to (adapter != null),
            "enabled" to enabled,
            "profileReady" to (hid != null),
            "registered" to registered,
            "connected" to (connState == BluetoothProfile.STATE_CONNECTED),
            "state" to connState,
            "deviceName" to safeName(host),
            "deviceAddress" to host?.address
        )
    }

    fun emitStatus() = emit(statusMap())

    // ------------------------------------------------------- system receiver

    private val receiver = object : BroadcastReceiver() {
        @Suppress("DEPRECATION")
        override fun onReceive(ctx: Context?, intent: Intent?) {
            val i = intent ?: return
            when (i.action) {
                BluetoothDevice.ACTION_FOUND -> {
                    val d = i.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE) ?: return
                    emit(
                        mapOf(
                            "type" to "device",
                            "name" to (safeName(d) ?: ""),
                            "address" to d.address,
                            "bonded" to (d.bondState == BluetoothDevice.BOND_BONDED)
                        )
                    )
                }
                BluetoothAdapter.ACTION_DISCOVERY_STARTED ->
                    emit(mapOf("type" to "discovery", "running" to true))
                BluetoothAdapter.ACTION_DISCOVERY_FINISHED ->
                    emit(mapOf("type" to "discovery", "running" to false))
                BluetoothDevice.ACTION_BOND_STATE_CHANGED ->
                    emit(mapOf("type" to "bond"))
                BluetoothAdapter.ACTION_STATE_CHANGED -> emitStatus()
            }
        }
    }

    fun start() {
        if (receiverRegistered) return
        val f = IntentFilter().apply {
            addAction(BluetoothDevice.ACTION_FOUND)
            addAction(BluetoothAdapter.ACTION_DISCOVERY_STARTED)
            addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED)
            addAction(BluetoothDevice.ACTION_BOND_STATE_CHANGED)
            addAction(BluetoothAdapter.ACTION_STATE_CHANGED)
        }
        if (Build.VERSION.SDK_INT >= 33) {
            context.registerReceiver(receiver, f, Context.RECEIVER_EXPORTED)
        } else {
            context.registerReceiver(receiver, f)
        }
        receiverRegistered = true
    }

    fun stop() {
        try {
            if (receiverRegistered) context.unregisterReceiver(receiver)
        } catch (e: IllegalArgumentException) {
        }
        receiverRegistered = false
        try {
            if (adapter?.isDiscovering == true) adapter?.cancelDiscovery()
        } catch (e: SecurityException) {
        }
        try {
            hid?.let { h ->
                if (registered) h.unregisterApp()
                adapter?.closeProfileProxy(BluetoothProfile.HID_DEVICE, h)
            }
        } catch (e: Exception) {
        }
        hid = null
        registered = false
    }

    // ----------------------------------------------------------- HID profile

    private val profileListener = object : BluetoothProfile.ServiceListener {
        override fun onServiceConnected(profile: Int, proxy: BluetoothProfile?) {
            if (profile == BluetoothProfile.HID_DEVICE && proxy is BluetoothHidDevice) {
                hid = proxy
                finishInit(true, null)
                emitStatus()
            }
        }

        override fun onServiceDisconnected(profile: Int) {
            if (profile == BluetoothProfile.HID_DEVICE) {
                hid = null
                registered = false
                host = null
                connState = BluetoothProfile.STATE_DISCONNECTED
                emitStatus()
            }
        }
    }

    private fun finishInit(ok: Boolean, reason: String?) {
        val r = pendingInit ?: return
        pendingInit = null
        r.success(mapOf("supported" to ok, "reason" to reason))
    }

    /** Asks Android for the HID Device profile proxy. Completes [result] with {supported, reason}. */
    fun initialize(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 28) {
            result.success(mapOf("supported" to false, "reason" to "android_version"))
            return
        }
        val a = adapter
        if (a == null) {
            result.success(mapOf("supported" to false, "reason" to "no_bluetooth"))
            return
        }
        if (hid != null) {
            result.success(mapOf("supported" to true, "reason" to null))
            return
        }
        if (pendingInit != null) {
            result.success(mapOf("supported" to false, "reason" to "busy"))
            return
        }
        pendingInit = result
        val accepted = a.getProfileProxy(context, profileListener, BluetoothProfile.HID_DEVICE)
        if (!accepted) {
            finishInit(false, "no_profile")
            return
        }
        main.postDelayed({
            if (pendingInit != null) finishInit(false, "timeout")
        }, 6000)
    }

    private val callback = object : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(pluggedDevice: BluetoothDevice?, registered: Boolean) {
            this@HidController.registered = registered
            if (registered && pluggedDevice != null) {
                host = pluggedDevice
            }
            if (!registered) {
                host = null
                connState = BluetoothProfile.STATE_DISCONNECTED
            }
            emitStatus()
        }

        override fun onConnectionStateChanged(device: BluetoothDevice?, state: Int) {
            connState = state
            when (state) {
                BluetoothProfile.STATE_CONNECTED -> {
                    host = device
                    // Send a neutral report so Windows sees a valid initial state.
                    main.postDelayed({ sendReport(lastReport) }, 300)
                }
                BluetoothProfile.STATE_DISCONNECTED -> {
                    if (host == null || host?.address == device?.address) host = null
                }
                else -> {
                    if (device != null) host = device
                }
            }
            emitStatus()
        }

        override fun onGetReport(device: BluetoothDevice?, type: Byte, id: Byte, bufferSize: Int) {
            val h = hid ?: return
            if (device == null) return
            if (type == BluetoothHidDevice.REPORT_TYPE_INPUT) {
                h.replyReport(device, type, REPORT_ID.toByte(), lastReport)
            } else {
                h.reportError(device, BluetoothHidDevice.ERROR_RSP_UNSUPPORTED_REQ)
            }
        }

        override fun onSetReport(device: BluetoothDevice?, type: Byte, id: Byte, data: ByteArray?) {
            val h = hid ?: return
            if (device == null) return
            h.reportError(device, BluetoothHidDevice.ERROR_RSP_UNSUPPORTED_REQ)
        }

        override fun onVirtualCableUnplug(device: BluetoothDevice?) {
            host = null
            connState = BluetoothProfile.STATE_DISCONNECTED
            emitStatus()
        }
    }

    fun registerApp(): Boolean {
        val h = hid ?: throw IllegalStateException("HID profile not initialised")
        if (registered) return true
        val sdp = BluetoothHidDeviceAppSdpSettings(
            "RED GAMEPAD",
            "Phone gamepad",
            "RED GAMEPAD",
            BluetoothHidDevice.SUBCLASS2_GAMEPAD,
            DESCRIPTOR
        )
        return h.registerApp(sdp, null, null, context.mainExecutor, callback)
    }

    fun unregisterApp(): Boolean {
        val h = hid ?: return false
        val ok = h.unregisterApp()
        registered = false
        host = null
        connState = BluetoothProfile.STATE_DISCONNECTED
        emitStatus()
        return ok
    }

    fun connect(address: String): Boolean {
        val h = hid ?: throw IllegalStateException("HID profile not initialised")
        if (!registered) throw IllegalStateException("App is not registered as a HID device")
        val a = adapter ?: throw IllegalStateException("No Bluetooth adapter")
        return h.connect(a.getRemoteDevice(address))
    }

    fun disconnect(): Boolean {
        val h = hid ?: return false
        val d = host ?: return false
        return h.disconnect(d)
    }

    fun sendReport(data: ByteArray): Boolean {
        lastReport = data
        val h = hid ?: return false
        val d = host ?: return false
        if (connState != BluetoothProfile.STATE_CONNECTED) return false
        return h.sendReport(d, REPORT_ID, data)
    }

    // ------------------------------------------------------------- discovery

    fun bondedDevices(): List<Map<String, Any?>> {
        val a = adapter ?: return emptyList()
        return a.bondedDevices.map {
            mapOf(
                "name" to (safeName(it) ?: ""),
                "address" to it.address,
                "bonded" to true
            )
        }
    }

    fun startDiscovery(): Boolean {
        val a = adapter ?: return false
        if (a.isDiscovering) a.cancelDiscovery()
        return a.startDiscovery()
    }

    fun stopDiscovery(): Boolean {
        val a = adapter ?: return false
        return if (a.isDiscovering) a.cancelDiscovery() else true
    }

    fun pair(address: String): Boolean {
        val a = adapter ?: return false
        return a.getRemoteDevice(address).createBond()
    }
}
