import 'package:flutter/material.dart';

typedef SwlActiveFielder = ({String id, String name, String position, String jersey});

const swlFieldingCaptureEnabled = bool.fromEnvironment('SWL_V59_FIELDING_ENABLED');
String swlFielderLabel(SwlActiveFielder player) =>
    '${player.position} · ${player.name} · #${player.jersey}';

const swlFieldingPayloadKey = 'swl_fielding_credits';

Future<List<Map<String, dynamic>>?> swlChooseFieldingCredits(
  BuildContext context, {
  required List<SwlActiveFielder> fielders,
  required int outs,
  required bool canChargeError,
  String? errorFielderId,
}) => showDialog<List<Map<String, dynamic>>>(
  context: context,
  builder: (dialog) => _FieldingCapture(
    fielders: fielders,
    outs: outs,
    canChargeError: canChargeError,
    errorFielderId: errorFielderId,
  ),
);

class _FieldingCapture extends StatefulWidget {
  const _FieldingCapture({
    required this.fielders,
    required this.outs,
    required this.canChargeError,
    this.errorFielderId,
  });

  final List<SwlActiveFielder> fielders;
  final int outs;
  final bool canChargeError;
  final String? errorFielderId;

  @override
  State<_FieldingCapture> createState() => _FieldingCaptureState();
}

class _FieldingCaptureState extends State<_FieldingCapture> {
  final _putouts = <String, int>{};
  final _assists = <String>{};
  String? _errorFielder;

  @override
  Widget build(BuildContext context) {
    final total = _putouts.values.fold(0, (sum, value) => sum + value);
    final result = [
      for (final player in widget.fielders)
        if ((_putouts[player.id] ?? 0) > 0 ||
            _assists.contains(player.id) || player.id == _errorFielder)
          <String, dynamic>{
            'player_id': player.id,
            'position': player.position,
            'putouts': _putouts[player.id] ?? 0,
            'assist': _assists.contains(player.id),
            'errors': player.id == _errorFielder ? 1 : 0,
          },
    ];
    final errorFielder = widget.errorFielderId ?? _errorFielder;
    final assistConflict = _assists.contains(errorFielder) &&
        (_putouts[errorFielder] ?? 0) == 0;
    return AlertDialog(
      title: const Text('Créditos de defensa'),
      scrollable: true,
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Acredita a los defensores identificados o continúa solo con la jugada.'),
        if (assistConflict)
          const Text('El responsable del error requiere un PO para acreditar también una asistencia.'),
        if (total > widget.outs)
          const Text('Hay más outs acreditados que outs de la jugada.'),
        for (final player in widget.fielders)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(swlFielderLabel(player)),
            subtitle: Wrap(spacing: 4, children: [
              if (widget.outs > 0) DropdownButton<int>(
                value: _putouts[player.id] ?? 0,
                items: [
                  for (var value = 0; value <= widget.outs; value++)
                    DropdownMenuItem(value: value, child: Text('PO $value')),
                ],
                onChanged: (value) => setState(() => _putouts[player.id] = value ?? 0),
              ),
              if (widget.outs > 0)
                FilterChip(
                  label: const Text('Asistencia'),
                  selected: _assists.contains(player.id),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      _assists.add(player.id);
                    } else {
                      _assists.remove(player.id);
                    }
                  }),
                ),
              if (widget.canChargeError)
                FilterChip(
                  label: const Text('Error'),
                  selected: _errorFielder == player.id,
                  onSelected: (selected) => setState(() {
                    _errorFielder = selected ? player.id : null;
                  }),
                ),
            ]),
          ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Volver')),
        TextButton(
          onPressed: () => Navigator.pop(context, <Map<String, dynamic>>[]),
          child: const Text('Solo jugada'),
        ),
        FilledButton(
          onPressed: result.isEmpty || total > widget.outs || assistConflict
              ? null : () => Navigator.pop(context, result),
          child: const Text('Registrar créditos'),
        ),
      ],
    );
  }
}
