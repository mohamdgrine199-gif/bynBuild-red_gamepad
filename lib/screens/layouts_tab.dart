import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';
import '../importer.dart';
import '../models.dart';
import 'layout_editor.dart';

class LayoutsTab extends StatelessWidget {
  const LayoutsTab({super.key});

  void _snack(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _import(BuildContext context) async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
      if (r == null || r.files.isEmpty) return;
      final f = r.files.first;
      Uint8List? bytes = f.bytes;
      if (bytes == null && f.path != null) {
        bytes = await File(f.path!).readAsBytes();
      }
      if (bytes == null) {
        if (context.mounted) _snack(context, app.t('err_read_file'));
        return;
      }
      final res = LayoutImporter.importBytes(bytes, f.name, app.ar);
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(res.error == null ? app.t('import_ok') : app.t('import_fail')),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (res.error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(res.error!, style: const TextStyle(color: Colors.redAccent)),
                    ),
                  for (final n in res.notes)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(n, style: const TextStyle(fontSize: 12.5)),
                    ),
                  if (res.layouts.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text('${app.t('import_count')}: ${res.layouts.length}'),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(app.t('ok'))),
          ],
        ),
      );
      if (res.layouts.isNotEmpty) app.addLayouts(res.layouts);
    } catch (e) {
      app.log('import: $e');
      if (context.mounted) _snack(context, '${app.t('import_fail')}: $e');
    }
  }

  Future<void> _export(BuildContext context, PadLayout l) async {
    final jsonStr = const JsonEncoder.withIndent('  ').convert(l.toJson());
    final bytes = Uint8List.fromList(utf8.encode(jsonStr));
    final safe = l.name.replaceAll(RegExp(r'[^A-Za-z0-9_\-\u0600-\u06FF ]'), '_');
    try {
      final path = await FilePicker.platform.saveFile(
        dialogTitle: app.t('export'),
        fileName: '$safe.rgpad',
        bytes: bytes,
        type: FileType.any,
      );
      if (path != null && context.mounted) _snack(context, app.t('export_ok'));
    } catch (e) {
      app.log('export: $e');
      await Clipboard.setData(ClipboardData(text: jsonStr));
      if (context.mounted) _snack(context, app.t('export_clip'));
    }
  }

  Future<void> _confirmDelete(BuildContext context, PadLayout l) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(app.t('delete')),
        content: Text('${app.t('delete_confirm')} «${l.name}»؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(app.t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(app.t('delete'))),
        ],
      ),
    );
    if (ok == true) app.deleteLayout(l.id);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          children: [
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      final l = PadLayout(
                        id: newId(),
                        name: '${app.t('new_layout')} ${app.layouts.length + 1}',
                      );
                      app.saveLayout(l);
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => LayoutEditor(layoutId: l.id)),
                      );
                    },
                    icon: const Icon(Icons.add),
                    label: Text(app.t('new_layout')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _import(context),
                    icon: const Icon(Icons.file_open),
                    label: Text(app.t('import')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(app.t('import_hint'),
                style: const TextStyle(fontSize: 12, color: Colors.white60, height: 1.4)),
            const SizedBox(height: 10),
            for (final l in app.layouts)
              Card(
                child: ListTile(
                  onTap: () => app.setActive(l.id),
                  leading: CircleAvatar(backgroundColor: Color(l.accent), radius: 14),
                  title: Text(l.name),
                  subtitle: Text(l.id == app.activeId ? app.t('active_layout') : ''),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (l.id == app.activeId)
                        const Icon(Icons.check_circle, color: Colors.greenAccent),
                      PopupMenuButton<String>(
                        onSelected: (v) async {
                          switch (v) {
                            case 'use':
                              app.setActive(l.id);
                              break;
                            case 'edit':
                              await Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => LayoutEditor(layoutId: l.id)),
                              );
                              break;
                            case 'dup':
                              app.duplicateLayout(l);
                              break;
                            case 'export':
                              await _export(context, l);
                              break;
                            case 'delete':
                              await _confirmDelete(context, l);
                              break;
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(value: 'use', child: Text(app.t('use'))),
                          PopupMenuItem(value: 'edit', child: Text(app.t('edit'))),
                          PopupMenuItem(value: 'dup', child: Text(app.t('duplicate'))),
                          PopupMenuItem(value: 'export', child: Text(app.t('export'))),
                          if (app.layouts.length > 1)
                            PopupMenuItem(value: 'delete', child: Text(app.t('delete'))),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
