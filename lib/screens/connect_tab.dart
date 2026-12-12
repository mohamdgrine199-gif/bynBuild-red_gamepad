import 'package:flutter/material.dart';
import '../app_state.dart';

class ConnectTab extends StatelessWidget {
  const ConnectTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          children: [
            _statusCard(),
            const SizedBox(height: 10),
            _methodsCard(context),
            const SizedBox(height: 10),
            _stepsCard(),
            const SizedBox(height: 10),
            _devicesCard(),
          ],
        );
      },
    );
  }

  Widget _check(String label, bool ok) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(ok ? Icons.check_circle : Icons.cancel,
              size: 18, color: ok ? Colors.greenAccent : Colors.white30),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }

  Widget _statusCard() {
    final h = app.hid;
    Color c;
    IconData icon;
    String title;
    if (h.supported == false) {
      c = Colors.redAccent;
      icon = Icons.bluetooth_disabled;
      title = app.unsupportedMessage();
    } else if (h.connected) {
      c = Colors.greenAccent;
      icon = Icons.bluetooth_connected;
      title = '${app.t('connected_to')} ${h.deviceName ?? h.deviceAddress ?? ''}';
    } else if (h.registered) {
      c = Colors.amber;
      icon = Icons.bluetooth_searching;
      title = app.t('ready_waiting');
    } else {
      c = Colors.white70;
      icon = Icons.bluetooth;
      title = app.t('not_active');
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: c, size: 34),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(title,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: c)),
                ),
              ],
            ),
            const Divider(height: 20),
            _check(app.t('chk_enabled'), h.enabled),
            _check(app.t('chk_profile'), h.profileReady),
            _check(app.t('chk_registered'), h.registered),
            _check(app.t('chk_connected'), h.connected),
            if (app.banner != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: SelectableText(
                  app.banner!,
                  style: TextStyle(
                    fontSize: 13,
                    color: app.bannerIsError ? Colors.redAccent : Colors.greenAccent,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _info(BuildContext context, String title, String body) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(body)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(app.t('ok'))),
        ],
      ),
    );
  }

  Widget _methodsCard(BuildContext context) {
    return Card(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(app.t('conn_methods'),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.bluetooth, color: Color(0xFFE10600)),
            title: Text(app.t('m_bt')),
            subtitle: Text(app.t('m_bt_sub')),
            trailing: Chip(label: Text(app.t('m_active'))),
          ),
          ListTile(
            leading: const Icon(Icons.wifi, color: Colors.white54),
            title: Text(app.t('m_wifi')),
            subtitle: Text(app.t('m_wifi_sub')),
            trailing: const Icon(Icons.info_outline),
            onTap: () => _info(context, app.t('m_wifi'), app.t('wifi_req')),
          ),
          ListTile(
            leading: const Icon(Icons.usb, color: Colors.white54),
            title: Text(app.t('m_usb')),
            subtitle: Text(app.t('m_usb_sub')),
            trailing: const Icon(Icons.info_outline),
            onTap: () => _info(context, app.t('m_usb'), app.t('usb_req')),
          ),
        ],
      ),
    );
  }

  Widget _stepsCard() {
    final h = app.hid;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(app.t('steps'), style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: app.busy ? null : app.setupGamepadMode,
              icon: app.busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.power_settings_new),
              label: Text(app.t('btn_activate')),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: h.registered ? app.makeDiscoverable : null,
              icon: const Icon(Icons.visibility),
              label: Text(app.t('btn_discoverable')),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: app.openBluetoothSettings,
              icon: const Icon(Icons.settings_bluetooth),
              label: Text(app.t('btn_bt_settings')),
            ),
            if (h.registered)
              TextButton.icon(
                onPressed: app.unregister,
                icon: const Icon(Icons.power_off),
                label: Text(app.t('btn_unregister')),
              ),
            const SizedBox(height: 8),
            Text(app.t('howto_pc'),
                style: const TextStyle(fontSize: 12.5, color: Colors.white70, height: 1.5)),
          ],
        ),
      ),
    );
  }

  Widget _devicesCard() {
    final h = app.hid;
    final foundNew = app.found.where((f) => !app.bonded.any((b) => b.address == f.address)).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(app.t('paired_devices'),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                IconButton(
                  tooltip: app.t('refresh'),
                  icon: const Icon(Icons.refresh),
                  onPressed: app.refreshBonded,
                ),
              ],
            ),
            if (app.bonded.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(app.t('no_paired'),
                    style: const TextStyle(color: Colors.white60, fontSize: 13)),
              ),
            for (final d in app.bonded)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.computer),
                title: Text(d.name),
                subtitle: Text(d.address, textDirection: TextDirection.ltr),
                trailing: (h.connected && h.deviceAddress == d.address)
                    ? OutlinedButton(onPressed: app.disconnect, child: Text(app.t('btn_disconnect')))
                    : FilledButton(
                        onPressed: h.registered ? () => app.connectTo(d) : null,
                        child: Text(app.t('btn_connect')),
                      ),
              ),
            const Divider(),
            OutlinedButton.icon(
              onPressed: app.scanning ? app.stopScan : app.startScan,
              icon: app.scanning
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.search),
              label: Text(app.scanning ? app.t('btn_stop_scan') : app.t('btn_scan')),
            ),
            for (final d in foundNew)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.devices_other),
                title: Text(d.name),
                subtitle: Text(d.address, textDirection: TextDirection.ltr),
                trailing: OutlinedButton(
                  onPressed: () => app.pair(d),
                  child: Text(app.t('btn_pair')),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
