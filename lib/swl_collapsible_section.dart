import 'package:flutter/material.dart';

/// Marks a tab that stays mounted even when the user leaves it.
class SwlSectionVisibility extends InheritedWidget {
  const SwlSectionVisibility({super.key, required this.visible, required super.child});

  final bool visible;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SwlSectionVisibility>()?.visible ?? true;

  @override
  bool updateShouldNotify(SwlSectionVisibility oldWidget) => visible != oldWidget.visible;
}

class SwlCollapsibleSection extends StatelessWidget {
  const SwlCollapsibleSection({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.storageId,
    this.onExpansionChanged,
  });

  final String title;
  final List<Widget> children;
  final Widget? subtitle;
  final String? storageId;
  final ValueChanged<bool>? onExpansionChanged;

  @override
  Widget build(BuildContext context) => _SwlSection(
    key: ValueKey(storageId ?? title),
    section: this,
  );
}

class _SwlSection extends StatefulWidget {
  const _SwlSection({required super.key, required this.section});
  final SwlCollapsibleSection section;

  @override
  State<_SwlSection> createState() => _SwlSectionState();
}

class _SwlSectionState extends State<_SwlSection> {
  final _controller = ExpansibleController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!SwlSectionVisibility.of(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.collapse();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Card(
    child: ExpansionTile(
      key: PageStorageKey(widget.section.storageId ?? widget.section.title),
      controller: _controller,
      onExpansionChanged: widget.section.onExpansionChanged,
      subtitle: widget.section.subtitle,
      title: Text(widget.section.title, style: const TextStyle(fontWeight: FontWeight.w800)),
      textColor: Colors.amber,
      iconColor: Colors.amber,
      maintainState: true,
      children: widget.section.children,
    ),
  );
}
