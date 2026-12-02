import 'package:flutter/material.dart';

class SwlCollapsibleSection extends StatelessWidget {
  const SwlCollapsibleSection({
    super.key,
    required this.title,
    required this.children,
    this.initiallyExpanded = false,
  });

  final String title;
  final List<Widget> children;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) => Card(
    child: ExpansionTile(
      key: PageStorageKey(title),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      textColor: Colors.amber,
      iconColor: Colors.amber,
      initiallyExpanded: initiallyExpanded,
      maintainState: true,
      children: children,
    ),
  );
}
