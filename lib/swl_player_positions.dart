import 'package:flutter/material.dart';

import 'swl_lineup_draft.dart';

String swlPositionLabel(Object? primary, Object? secondary) => [
  primary?.toString().trim() ?? '',
  secondary?.toString().trim() ?? '',
].where((position) => position.isNotEmpty).join(' / ');

String swlPrimaryPositionForStorage(String value) =>
    value.trim().isEmpty ? 'EP' : value.trim().toUpperCase();

String? swlValidatePlayerPositions(String primary, String secondary) {
  if (secondary.isEmpty) return null;
  if (primary.isEmpty) return 'Indica primero la posición principal.';
  if (!swlDefensivePositions.contains(secondary)) {
    return 'Usa una posición secundaria válida: ${swlDefensivePositions.join(', ')}.';
  }
  if (primary.toUpperCase() == secondary) {
    return 'La posición secundaria debe ser diferente de la principal.';
  }
  return null;
}

class SwlPositionDropdown extends StatelessWidget {
  const SwlPositionDropdown({
    super.key,
    required this.label,
    required this.selected,
    required this.onChanged,
    this.allowDesignatedHitter = false,
  });

  final String label, selected;
  final ValueChanged<String>? onChanged;
  final bool allowDesignatedHitter;

  @override
  Widget build(BuildContext context) {
    final positions = {
      ...swlDefensivePositions,
      if (allowDesignatedHitter) 'DH',
      if (selected.isNotEmpty) selected,
    };
    return DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: selected,
      decoration: InputDecoration(labelText: label),
      items: [
        const DropdownMenuItem(value: '', child: Text('Sin posición')),
        for (final position in positions)
          DropdownMenuItem(value: position, child: Text(
            position == 'DH' ? 'DH · Bateador designado' : position,
            overflow: TextOverflow.ellipsis,
          )),
      ],
      onChanged: onChanged == null ? null : (value) => onChanged!(value ?? ''),
    );
  }
}
