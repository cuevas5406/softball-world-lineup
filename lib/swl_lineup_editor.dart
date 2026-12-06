import 'dart:convert';

import 'package:flutter/material.dart';

import 'swl_lineup_draft.dart';
import 'swl_lineup_templates.dart';
import 'swl_roster_repository.dart';

Future<bool?> showSwlLineupEditor(
  BuildContext context, {
  required String teamName,
  required Map<String, SwlRosterPlayer> roster,
  required SwlLineupDraft draft,
  ValueChanged<SwlLineupDraft>? onDraftChanged,
  Widget? matchDetails,
  SwlTemplateRequest? templates,
  Map<String, String> unavailable = const {},
  bool templateOnly = false,
}) {
  // Edit a detached copy: cancelling the dialog must never mutate the draft.
  final working = SwlLineupDraft(
    List<String>.of(draft.selected),
    Map<String, String>.of(draft.positions),
    pitcherBats: draft.pitcherBats,
    designatedId: draft.designatedId,
  );
  final selected = working.selected;
  final original = jsonEncode(draft.toLocalJson());
  String search = "";
  String? editingTemplate;
  int? editingRevision;
  Map<String, String> savedNames = {};
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialog) => PopScope(
      canPop: false,
      child: StatefulBuilder(
        builder: (context, setDialogState) {
          void update(VoidCallback change) {
            setDialogState(change);
            onDraftChanged?.call(working);
          }

          final batting = working.batting;
          final conflicts = {
            ...selected, ...working.positions.keys, if (working.designatedId != null) working.designatedId!,
          }.where((id) => unavailable.containsKey(id) || !roster.containsKey(id)).toList();

          Future<void> replace(String outgoing) async {
            final candidates = roster.values.where((player) =>
                !unavailable.containsKey(player.playerId) &&
                !selected.contains(player.playerId) &&
                !working.positions.containsKey(player.playerId));
            final incoming = await showDialog<String>(
              context: context,
              builder: (picker) => SimpleDialog(
                title: Text('Reemplazar a ${roster[outgoing]?.name ?? savedNames[outgoing] ?? "pelotero"}'),
                children: [
                  for (final player in candidates)
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(picker, player.playerId),
                      child: Text('${player.name} · #${player.number} · ${player.universalId}'),
                    ),
                  if (candidates.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No hay suplentes disponibles en el roster.'),
                    ),
                ],
              ),
            );
            if (incoming != null && context.mounted) {
              update(() => working.replaceParticipant(outgoing, incoming));
            }
          }
          return AlertDialog(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(templateOnly ? 'Mis alineaciones · $teamName' : 'Elegir mi alineación · $teamName'),
                if (matchDetails != null) matchDetails,
              ],
            ),
            content: SizedBox(
              width: 450,
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (templates != null)
                    SwlLineupTemplatePanel(request: templates, draft: working,
                      available: () => conflicts.isEmpty,
                      editing: editingTemplate,
                      editingRevision: editingRevision,
                      load: (loaded, names, id, revision) => update(() {
                        selected..clear()..addAll(loaded.selected);
                        working.positions..clear()..addAll(loaded.positions);
                        working.pitcherBats = loaded.pitcherBats;
                        working.designatedId = loaded.designatedId;
                        savedNames = names;
                        editingTemplate = id;
                        editingRevision = revision;
                      })),
                  const Text('Selecciona los jugadores. El pitcher que batea y el DH se configuran en la siguiente pantalla.'),
                  const SizedBox(height: 8),
                  Text('Pitcher titular: ${roster[working.pitcherId]?.name ?? "Sin asignar"}'),
                  for (final id in conflicts)
                    ListTile(
                      leading: const Icon(Icons.warning_amber_rounded),
                      title: Text('${roster[id]?.name ?? savedNames[id] ?? "Pelotero"} · ${working.positions[id] ?? ""}'
                          '${batting.contains(id) ? " · Turno ${batting.indexOf(id) + 1}" : ""}'),
                      subtitle: Text('#${roster[id]?.number ?? "—"} · '
                          '${roster[id]?.universalId ?? "—"}\n${unavailable[id] ?? "Ya no pertenece al roster autorizado."}'),
                      trailing: TextButton(
                        onPressed: () => replace(id),
                        child: const Text('Reemplazar'),
                      ),
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Buscar jugador por nombre, número o ID',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (value) => setDialogState(() => search = value),
                  ),
                  const SizedBox(height: 8),
                  Text('${batting.length}/13 bateadores seleccionados'),
                  const SizedBox(height: 6),
                  for (final player in roster.values.where((player) {
                    final query = search.trim().toLowerCase();
                    return query.isEmpty ||
                        player.name.toLowerCase().contains(query) ||
                        player.number.toString().toLowerCase().contains(query) ||
                        player.universalId.toLowerCase().contains(query);
                  }))
                    CheckboxListTile(
                      key: ValueKey('roster-${player.playerId}'),
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      contentPadding: EdgeInsets.zero,
                      value: selected.contains(player.playerId),
                      title: Text('${player.name} · #${player.number}'),
                      subtitle: Text(unavailable[player.playerId] ?? player.positionLabel),
                      secondary: unavailable.containsKey(player.playerId)
                          ? const Icon(Icons.block) : null,
                      onChanged: unavailable.containsKey(player.playerId) || (!working.pitcherBats &&
                                  working.pitcherId == player.playerId &&
                                  !selected.contains(player.playerId)) ||
                              (!selected.contains(player.playerId) &&
                                  working.batting.length >= 13)
                          ? null
                          : (checked) => update(() {
                              working.setBatting(player.playerId, checked == true);
                              if (checked != true &&
                                  working.designatedId == player.playerId) {
                                working.designatedId = null;
                              }
                            }),
                    ),

                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  final dirty = original != jsonEncode(working.toLocalJson());
                  final discard =
                      !dirty ||
                      await showDialog<bool>(
                            context: dialog,
                            builder: (warning) => AlertDialog(
                              title: const Text('¿Descartar cambios?'),
                              content: const Text(
                                'Se recuperará la alineación o el borrador con el que entraste.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(warning, false),
                                  child: const Text('SEGUIR EDITANDO'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(warning, true),
                                  child: const Text('DESCARTAR'),
                                ),
                              ],
                            ),
                          ) ==
                          true;
                  if (discard && dialog.mounted) Navigator.pop(dialog);
                },
                child: const Text('CANCELAR'),
              ),
              if (onDraftChanged != null)
                TextButton(
                  onPressed: () => Navigator.pop(dialog, false),
                  child: const Text('CONTINUAR DESPUÉS'),
                ),
              FilledButton(
                onPressed: conflicts.isNotEmpty ? null : () async {
                  final save = await Navigator.of(dialog).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => _SwlBattingOrderPage(
                        draft: working,
                        roster: roster,
                        onChanged: onDraftChanged,
                        matchDetails: matchDetails,
                        unavailable: unavailable.keys.toSet(),
                        templates: templates,
                        editingTemplate: editingTemplate,
                        editingRevision: editingRevision,
                        templateOnly: templateOnly,
                      ),
                    ),
                  );
                  if (!dialog.mounted) return;
                  if (save != true) {
                    setDialogState(() {});
                    return;
                  }
                  draft.selected
                    ..clear()
                    ..addAll(working.selected);
                  draft.positions
                    ..clear()
                    ..addAll(working.positions);
                  draft.pitcherBats = working.pitcherBats;
                  draft.designatedId = working.designatedId;
                  Navigator.pop(dialog, true);
                },
                child: Text('CONTINUAR · ${batting.length} SELECCIONADOS'),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _SwlBattingOrderPage extends StatefulWidget {
  const _SwlBattingOrderPage({
    required this.draft,
    required this.roster,
    this.onChanged,
    this.matchDetails,
    required this.unavailable,
    this.templates,
    this.editingTemplate,
    this.editingRevision,
    required this.templateOnly,
  });

  final Set<String> unavailable;
  final SwlTemplateRequest? templates;
  final String? editingTemplate;
  final int? editingRevision;
  final bool templateOnly;
  final Widget? matchDetails;
  final SwlLineupDraft draft;
  final Map<String, SwlRosterPlayer> roster;
  final ValueChanged<SwlLineupDraft>? onChanged;

  @override
  State<_SwlBattingOrderPage> createState() => _SwlBattingOrderPageState();
}

class _SwlBattingOrderPageState extends State<_SwlBattingOrderPage> {
  void _reorder(int from, int to) {
    final batting = widget.draft.batting;
    if (to > from) to -= 1; // Flutter's destination includes the removed row.
    if (to == from || to < 0 || to >= batting.length) return;
    final moved = batting.removeAt(from);
    batting.insert(to, moved);
    setState(() {
      final nonBatters = widget.draft.selected
          .where((id) => !batting.contains(id)).toList();
      widget.draft.selected
        ..clear()
        ..addAll(batting)
        ..addAll(nonBatters);
    });
    widget.onChanged?.call(widget.draft);
  }

  void _assignPosition(String id, String? position) {
    setState(() {
      if (position == 'DH') {
        widget.draft.assign(id, null);
        widget.draft.pitcherBats = false;
        final pitcher = widget.draft.pitcherId;
        if (pitcher != null) widget.draft.selected.remove(pitcher);
        widget.draft.designatedId = id;
      } else {
        widget.draft.assign(id, position);
        if (widget.draft.designatedId == id) widget.draft.designatedId = null;
      }
    });
    widget.onChanged?.call(widget.draft);
  }

  @override
  Widget build(BuildContext context) {
    final batting = widget.draft.batting;
    final error = widget.draft.validate();
    final pitcher = widget.draft.pitcherId;
    return Scaffold(
      backgroundColor: const Color(0xFF080D14),
      appBar: AppBar(title: const Text('Orden al bate · desliza para ordenar')),
      body: SafeArea(
        child: Column(
          children: [
            if (widget.matchDetails case final Widget details)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: details,
              ),
            // El pitcher puede ser un jugador defensivo que no batea.
            // Mostrar el roster completo, no solamente los bateadores.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Pitcher titular (roster completo)',
                  border: OutlineInputBorder(),
                ),
                value: pitcher != null && widget.roster.containsKey(pitcher)
                    ? pitcher : null,
                items: [
                  for (final player in widget.roster.values)
                    DropdownMenuItem(
                      value: player.playerId,
                      enabled: !widget.unavailable.contains(player.playerId),
                      child: Text('${player.name} · #${player.number}',
                          overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (id) {
                  if (id == null || id == pitcher) return;
                  // No convertir silenciosamente el pitcher a "no batea":
                  // eso dejaría el DH sin asignar y bloquearía el guardado.
                  if (widget.draft.pitcherBats &&
                      !widget.draft.selected.contains(id) &&
                      widget.draft.selected.length >= 13) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text(
                        'Ya hay 13 bateadores. Retira uno del orden antes de '
                        'asignar un nuevo pitcher que batea.',
                      )),
                    );
                    return;
                  }
                  setState(() {
                    widget.draft.assign(id, 'P');
                    if (widget.draft.pitcherBats &&
                        !widget.draft.selected.contains(id)) {
                      widget.draft.selected.add(id);
                    }
                  });
                  widget.onChanged?.call(widget.draft);
                },
              ),
            ),
            if (pitcher != null)
              SwitchListTile(
                title: const Text('El pitcher batea'),
                subtitle: Text(widget.roster[pitcher]?.name ?? 'Pitcher titular'),
                value: widget.draft.pitcherBats,
                onChanged: (value) {
                  setState(() {
                    if (value && !widget.draft.selected.contains(pitcher)) {
                      if (widget.draft.selected.length >= 13) return;
                      widget.draft.selected.add(pitcher);
                    }
                    if (!value) widget.draft.selected.remove(pitcher);
                    widget.draft.pitcherBats = value;
                    if (value) widget.draft.designatedId = null;
                  });
                  widget.onChanged?.call(widget.draft);
                },
              ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Text('Elige DH en el selector de posición. Mantén presionado el icono para deslizar el orden.'),
            ),
            Expanded(
              child: ReorderableListView.builder(
                header: widget.templates == null ? null : SwlLineupTemplatePanel(
                  request: widget.templates!, draft: widget.draft, editing: widget.editingTemplate,
                  editingRevision: widget.editingRevision,
                  available: () => !{...widget.draft.selected, ...widget.draft.positions.keys}
                    .any(widget.unavailable.contains),
                ),
                itemCount: batting.length,
                onReorder: _reorder,
                buildDefaultDragHandles: false,
                itemBuilder: (context, index) {
                  final id = batting[index];
                  return ListTile(
                    key: ValueKey(id),
                    leading: CircleAvatar(child: Text('${index + 1}')),
                    title: Text(widget.roster[id]!.name),
                    subtitle: Text('Habitual: ${widget.roster[id]!.positionLabel}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 116,
                          child: DropdownButton<String>(
                            isExpanded: true,
                            value: widget.draft.designatedId == id
                                ? 'DH' : (widget.draft.positions[id] ?? ''),
                            items: [
                              const DropdownMenuItem(
                                value: '', child: Text('Sin posición', style: TextStyle(fontSize: 11)),
                              ),
                              if (!widget.draft.pitcherBats && id != pitcher)
                                const DropdownMenuItem(value: 'DH', child: Text('DH')),
                              for (final pos in swlDefensivePositions)
                                DropdownMenuItem(value: pos, child: Text(pos)),
                            ],
                            onChanged: (value) => _assignPosition(
                              id, value == '' ? null : value,
                            ),
                          ),
                        ),
                        ReorderableDelayedDragStartListener(
                          index: index,
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(Icons.drag_handle),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            FilledButton(
              onPressed: error == null
                  ? () => Navigator.pop(context, !widget.templateOnly)
                  : null,
              child: Text(widget.templateOnly ? 'VOLVER AL EDITOR' : 'GUARDAR ALINEACIÓN'),
            ),
          ],
        ),
      ),
    );
  }
}
