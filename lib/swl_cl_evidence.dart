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

class SwlClEvidenceFields extends StatelessWidget {
  const SwlClEvidenceFields({
    super.key,
    required this.sources,
    required this.values,
    required this.onChanged,
  });

  final List<int> sources;
  final Map<String, String> values;
  final void Function(String source, String? value) onChanged;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    title: const Text('Sin el error · opcional'),
    children: [
      for (final source in [0, ...sources])
        DropdownButtonFormField<String>(
          key: ValueKey(('cl', source)),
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
