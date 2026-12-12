import 'package:flutter/material.dart';
import '../app_state.dart';
import '../models.dart';

class LayoutEditor extends StatefulWidget {
  const LayoutEditor({super.key, required this.layoutId});

  final String layoutId;

  @override
  State<LayoutEditor> createState() => _LayoutEditorState();
}

class _LayoutEditorState extends State<LayoutEditor> {
  late PadLayout l;
  late TextEditingController nameCtl;

  @override
  void initState() {
    super.initState();
    final src = app.layouts.firstWhere(
      (x) => x.id == widget.layoutId,
      orElse: () => app.active,
    );
    l = src.copy();
    nameCtl = TextEditingController(text: l.name);
  }

  @override
  void dispose() {
    nameCtl.dispose();
    super.dispose();
  }

  Widget _colorRow(List<int> presets, int current, void Function(int) onPick) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final c in presets)
          GestureDetector(
            onTap: () => setState(() => onPick(c)),
            child: CircleAvatar(
              radius: 18,
              backgroundColor: Color(c),
              child: current == c
                  ? Icon(Icons.check,
                      color: Color(c).computeLuminance() > 0.5 ? Colors.black : Colors.white)
                  : null,
            ),
          ),
      ],
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: Text(app.t('edit_layout')),
            actions: [
              TextButton(
                onPressed: () {
                  l.name = nameCtl.text.trim().isEmpty ? l.name : nameCtl.text.trim();
                  app.saveLayout(l);
                  Navigator.of(context).pop();
                },
                child: Text(app.t('save')),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              TextField(
                controller: nameCtl,
                decoration: InputDecoration(
                  labelText: app.t('layout_name'),
                  border: const OutlineInputBorder(),
                ),
              ),
              _section(app.t('accent_color')),
              _colorRow(kAccentPresets, l.accent, (c) => l.accent = c),
              _section(app.t('bg_color')),
              _colorRow(kBodyPresets, l.body, (c) => l.body = c),
              _section(app.t('button_shape')),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'circle', label: Text(app.t('shape_circle'))),
                  ButtonSegment(value: 'rounded', label: Text(app.t('shape_rounded'))),
                ],
                selected: {l.shape},
                onSelectionChanged: (s) => setState(() => l.shape = s.first),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(app.t('colored_faces')),
                value: l.colorFaces,
                onChanged: (v) => setState(() => l.colorFaces = v),
              ),
              _section('${app.t('size')}: ${(l.scale * 100).round()}%'),
              Slider(
                value: l.scale,
                min: 0.7,
                max: 1.3,
                divisions: 12,
                onChanged: (v) => setState(() => l.scale = v),
              ),
              _section('${app.t('opacity')}: ${(l.opacity * 100).round()}%'),
              Slider(
                value: l.opacity,
                min: 0.4,
                max: 1.0,
                divisions: 12,
                onChanged: (v) => setState(() => l.opacity = v),
              ),
              _section(app.t('button_functions')),
              Text(app.t('button_functions_hint'),
                  style: const TextStyle(fontSize: 12, color: Colors.white60)),
              const SizedBox(height: 6),
              for (final id in kControlIds)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(kControlLabels[id]!,
                      textDirection: TextDirection.ltr,
                      textAlign: app.ar ? TextAlign.right : TextAlign.left,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  trailing: DropdownButton<String>(
                    value: l.mapping[id],
                    underline: const SizedBox(),
                    items: [
                      for (final f in kFunctionIds)
                        DropdownMenuItem(
                          value: f,
                          child: Text(f == 'none' ? app.t('none') : kControlLabels[f]!),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => l.mapping[id] = v);
                    },
                  ),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => setState(() {
                  l.mapping = {for (final c in kControlIds) c: c};
                }),
                icon: const Icon(Icons.restart_alt),
                label: Text(app.t('reset_mapping')),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => setState(() => l.resetPositions()),
                icon: const Icon(Icons.grid_view),
                label: Text(app.t('reset_positions')),
              ),
              const SizedBox(height: 8),
              Text(app.t('positions_hint'),
                  style: const TextStyle(fontSize: 12, color: Colors.white60)),
              const SizedBox(height: 30),
            ],
          ),
        );
      },
    );
  }
}
