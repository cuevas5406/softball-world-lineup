import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_collapsible_section.dart';
import 'swl_lineup_draft.dart';
import 'swl_lineup_identity.dart';

typedef SwlTemplateRequest = Future<Map<String, dynamic>> Function(
  String operation, {
  int? revision,
  String? id,
  String? name,
  SwlLineupDraft? draft,
});

SwlTemplateRequest swlLineupTemplates(
  SupabaseClient client,
  String team,
  String? game,
) =>
    (operation, {revision, id, name, draft}) async => Map<String, dynamic>.from(
      await client
              .rpc(
                'swl_v59_lineup_templates',
                params: {
                  'p_team': team,
                  'p_game': game,
                  'p_operation': operation,
                  'p_revision': revision,
                  'p_id': id,
                  'p_name': name,
                  'p_draft': draft?.toLocalJson(),
                },
              )
              .timeout(const Duration(seconds: 12))
          as Map,
    );

SwlLineupDraft swlTemplateDraft(Map data) {
  final positions = Map<String, String>.from(data['positions'] as Map? ?? {});
  if (data['pitcherId'] case final String id) positions[id] = 'P';
  return SwlLineupDraft(
    data['selected'] is List
        ? List<String>.from(data['selected'] as List)
        : swlConfirmedBattingSlots(data['lineup'])
              .map((row) => row['player_id'] as String)
              .toList(),
    positions,
    pitcherBats: data['pitcherBats'] != false,
    designatedId: data['designatedId'] as String?,
  );
}

class SwlLineupTemplatePanel extends StatefulWidget {
  const SwlLineupTemplatePanel({
    super.key,
    required this.request,
    required this.draft,
    required this.available,
    this.load,
    this.editing,
    this.editingRevision,
  });

  final SwlTemplateRequest request;
  final SwlLineupDraft draft;
  final bool Function() available;
  final void Function(SwlLineupDraft, Map<String, String>, String?, int?)? load;
  final String? editing;
  final int? editingRevision;

  @override
  State<SwlLineupTemplatePanel> createState() => _SwlLineupTemplatePanelState();
}

class _SwlLineupTemplatePanelState extends State<SwlLineupTemplatePanel> {
  Map<String, dynamic>? _snapshot;
  bool _busy = false;
  String? _notice;
  int? _savedEditingRevision;

  @override
  void didUpdateWidget(covariant SwlLineupTemplatePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.editing != widget.editing ||
        oldWidget.editingRevision != widget.editingRevision) {
      _savedEditingRevision = null;
    }
  }

  @override
  void initState() {
    super.initState();
    _request('read');
  }

  Future<void> _request(
    String operation, {
    String? id,
    String? name,
    SwlLineupDraft? draft,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final replacing = operation == 'update' && draft != null;
      final result = await widget.request(
        operation,
        revision: replacing
            ? _savedEditingRevision ?? widget.editingRevision
            : _snapshot?['revision'] as int?,
        id: id,
        name: name,
        draft: draft,
      );
      if (!mounted) return;
      setState(() {
        _snapshot = result;
        if (replacing) _savedEditingRevision = result['revision'] as int;
        if (operation != 'read') _notice = 'Plantillas actualizadas.';
      });
    } catch (error) {
      if (!mounted) return;
      final code = error is PostgrestException ? error.code : null;
      setState(
        () => _notice = switch (code) {
          'PGRST202' =>
            'Las plantillas aún no están habilitadas en este entorno.',
          '40001' => 'Otro dispositivo actualizó las plantillas. Actualiza la lista y vuelve a cargar la plantilla antes de editarla.',
          '42501' =>
            'Tu cuenta no puede administrar las plantillas de este equipo.',
          _ => 'No se pudo completar la operación. Actualiza las plantillas antes de reintentar.',
        },
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _name(
    String operation, {
    String? id,
    String initial = '',
    SwlLineupDraft? draft,
  }) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _SwlTemplateName(
        initial: initial,
        duplicate: operation == 'duplicate',
      ),
    );
    if (name != null && mounted)
      await _request(operation, id: id, name: name, draft: draft);
  }

  Future<void> _load(Map data, String? id) async {
    try {
      final draft = swlTemplateDraft(data);
      final labels = Map<String, String>.from(data['labels'] as Map? ?? {});
      if (!mounted) return;
      if (widget.draft.selected.isNotEmpty ||
          widget.draft.positions.isNotEmpty) {
        if (!await _confirm(
          '¿Reemplazar el borrador del partido?',
          'El cambio se aplica al editor. La alineación confirmada se conserva hasta que guardes el partido.',
        ))
          return;
      }
      if (mounted)
        widget.load?.call(
          draft,
          labels,
          id,
          id == null ? null : _snapshot?['revision'] as int?,
        );
    } catch (_) {
      if (mounted)
        setState(() => _notice = 'No se pudo recuperar esa alineación.');
    }
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Confirmar'),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final templates = Map<String, dynamic>.from(
      _snapshot?['templates'] as Map? ?? {},
    );
    final main = _snapshot?['defaultId'];
    final latest = _snapshot?['lastUsed'];
    final editing = widget.editing;
    final ready = _snapshot != null && !_busy;
    final canUpdate =
        ready &&
        (_savedEditingRevision ?? widget.editingRevision) ==
            _snapshot?['revision'];
    final valid = widget.draft.validate() == null && widget.available();
    final entries = templates.entries.toList()
      ..sort(
        (a, b) =>
            (a.value['name'] as String).compareTo(b.value['name'] as String),
      );
    return SwlCollapsibleSection(
      title: 'Alineaciones preguardadas',
      children: [
        if (_notice != null) ListTile(subtitle: Text(_notice!)),
        if (widget.load != null) ...[
          if (_snapshot != null && entries.isEmpty)
            const ListTile(
              subtitle: Text('Todavía no hay plantillas para este equipo.'),
            ),
          if (main != null && templates[main] != null)
            ListTile(
              leading: const Icon(Icons.star, color: Colors.amber),
              title: const Text('Cargar predeterminada'),
              subtitle: Text(templates[main]['name'] as String),
              onTap: ready
                  ? () => _load(templates[main]['draft'] as Map, main as String)
                  : null,
            ),
          if (latest is Map)
            ListTile(
              leading: const Icon(Icons.history),
              title: const Text('Recuperar última alineación utilizada'),
              onTap: ready ? () => _load(latest, null) : null,
            ),
          for (final entry in entries)
            ListTile(
              title: Text(entry.value['name'] as String),
              subtitle: main == entry.key ? const Text('Predeterminada') : null,
              onTap: ready
                  ? () => _load(entry.value['draft'] as Map, entry.key)
                  : null,
              trailing: PopupMenuButton<String>(
                enabled: ready,
                tooltip: 'Opciones de ${entry.value['name']}',
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'default',
                    child: Text('Usar como predeterminada'),
                  ),
                  PopupMenuItem(value: 'duplicate', child: Text('Duplicar')),
                  PopupMenuItem(value: 'update', child: Text('Cambiar nombre')),
                  PopupMenuItem(value: 'delete', child: Text('Eliminar')),
                ],
                onSelected: (operation) async {
                  final label = entry.value['name'] as String;
                  switch (operation) {
                    case 'default':
                      await _request(operation, id: entry.key);
                    case 'duplicate':
                      await _name(operation, id: entry.key);
                    case 'update':
                      await _name(operation, id: entry.key, initial: label);
                    case 'delete':
                      if (await _confirm(
                            '¿Eliminar $label?',
                            'Se eliminará la plantilla de este equipo.',
                          ) &&
                          mounted) {
                        await _request(operation, id: entry.key);
                      }
                  }
                },
              ),
            ),
          ListTile(
            title: const Text('Empezar desde cero'),
            onTap: () => _load(const {
              'selected': <String>[],
              'positions': <String, String>{},
            }, null),
          ),
        ],
        Wrap(
          spacing: 8,
          children: [
            TextButton(
              onPressed: _busy ? null : () => _request('read'),
              child: const Text('Actualizar'),
            ),
            TextButton(
              onPressed: ready && valid
                  ? () => _name('create', draft: widget.draft)
                  : null,
              child: const Text('Guardar como plantilla'),
            ),
            if (editing != null && templates[editing] != null)
              TextButton(
                onPressed: canUpdate && valid
                    ? () => _name(
                        'update',
                        id: editing,
                        initial: templates[editing]['name'] as String,
                        draft: widget.draft,
                      )
                    : null,
                child: const Text('Actualizar plantilla cargada'),
              ),
            if (editing != null && ready && !canUpdate)
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text(
                  'Vuelve a cargar la plantilla para modificar la versión vigente.',
                ),
              ),
          ],
        ),
        if (!valid)
          const ListTile(
            subtitle: Text(
              'Completa una alineación válida con peloteros disponibles para guardarla.',
            ),
          ),
      ],
    );
  }
}

class _SwlTemplateName extends StatefulWidget {
  const _SwlTemplateName({required this.initial, required this.duplicate});
  final String initial;
  final bool duplicate;

  @override
  State<_SwlTemplateName> createState() => _SwlTemplateNameState();
}

class _SwlTemplateNameState extends State<_SwlTemplateName> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.duplicate ? 'Duplicar plantilla' : 'Nombre de la plantilla',
    ),
    content: TextField(
      controller: _name,
      autofocus: true,
      maxLength: 60,
      decoration: const InputDecoration(labelText: 'Nombre'),
      onChanged: (_) => setState(() {}),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _name.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, _name.text.trim()),
        child: const Text('Guardar plantilla'),
      ),
    ],
  );
}
