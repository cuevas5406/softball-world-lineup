import 'package:flutter/material.dart';

class SwlFavoriteButton extends StatefulWidget {
  const SwlFavoriteButton({
    super.key, required this.selected, required this.toggle,
  });

  final bool Function() selected;
  final Future<void> Function() toggle;

  @override
  State<SwlFavoriteButton> createState() => _SwlFavoriteButtonState();
}

class _SwlFavoriteButtonState extends State<SwlFavoriteButton> {
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected();
    return IconButton(
      tooltip: selected ? 'Quitar de favoritos' : 'Añadir a favoritos',
      icon: Icon(selected ? Icons.star : Icons.star_border, color: Colors.amber),
      onPressed: _saving ? null : () async {
        setState(() => _saving = true);
        try {
          await widget.toggle();
        } finally {
          if (mounted) setState(() => _saving = false);
        }
      },
    );
  }
}
