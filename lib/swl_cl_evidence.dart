import 'package:flutter/material.dart';

/// Evidence about the play without the miscue. An omitted source is unknown.
const swlClDestinations = <String, String>{
  'OUT': 'Habría sido retirado',
  'FIRST': 'Primera',
  'SECOND': 'Segunda',
  'THIRD': 'Tercera',
  'SCORED': 'Habría anotado',
};

List<int> swlClAffectedSources(List<int?> destinations) => [
  for (final (index, destination) in destinations.indexed)
    if (destination != null && destination != index + 1) index + 1,
];

/// A suggestion is only an option until the scorer confirms it.
bool swlSuggestBatterOut(int batterBase, List<int?> destinations) =>
    batterBase == 1 && destinations.every((dest) => dest == null || dest >= 0);

/// Evidence for the explicit routine-error classification: without the
/// error the batter would be out and runners would remain in their bases.
/// The recorded destinations alone never establish this counterfactual.
/// Complex plays continue to use the configurable evidence path.
Map<String, String>? swlRoutineErrorEvidence(
  int batterBase, List<int?> destinations,
) {
  if (batterBase != 1 || destinations.length != 3) return null;
  for (final (index, dest) in destinations.indexed) {
    final base = index + 1;
    if (dest != null && (dest < base || dest > base + 1 || dest > 3)) {
      return null;
    }
  }
  return {
    '0': 'OUT',
    for (final source in swlClAffectedSources(destinations))
      '$source': const ['FIRST', 'SECOND', 'THIRD'][source - 1],
  };
}

class SwlClEvidenceFields extends StatelessWidget {
  const SwlClEvidenceFields({
    super.key,
    required this.sources,
    required this.values,
    required this.onChanged,
    this.suggestBatterOut = false,
  });

  final bool suggestBatterOut;
  final List<int> sources;
  final Map<String, String> values;
  final void Function(String source, String? value) onChanged;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    title: const Text('Sin el error · opcional'),
    initiallyExpanded: false,
    children: [
      if (suggestBatterOut && !values.containsKey('0'))
        Align(
          alignment: Alignment.centerLeft,
          child: ActionChip(
            label: const Text('Usar out sugerido'),
            tooltip: 'Solo si el error evitó el retiro del bateador',
            onPressed: () => onChanged('0', 'OUT'),
          ),
        ),
      for (final source in [0, ...sources])
        DropdownButtonFormField<String>(
          key: ValueKey(('cl', source, values['$source'])),
          isExpanded: true,
          initialValue: values['$source'] ?? '',
          decoration: InputDecoration(
            labelText: const [
              'Bateador',
              'Corredor en primera',
              'Corredor en segunda',
              'Corredor en tercera',
            ][source],
          ),
          items: [
            const DropdownMenuItem(
              value: '',
              child: Text('No se puede determinar'),
            ),
            for (final entry in swlClDestinations.entries)
              if (entry.key == 'OUT' ||
                  (entry.key == 'SCORED' && source != 0) ||
                  (const ['FIRST', 'SECOND', 'THIRD'].contains(entry.key) &&
                   !values.entries.any((value) =>
                     value.key != '$source' && value.value == entry.key) &&
                   const ['FIRST', 'SECOND', 'THIRD'].indexOf(entry.key) + 1 >= source))
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: (value) =>
              onChanged('$source', value == '' ? null : value),
        ),
    ],
  );
}
