import 'package:flutter/material.dart';

/// A bounded, deliberate horizontal gesture for hubs without a PageView.
/// Keyboard input must retain its own gestures.
int? swlAdjacentTab({
  required int index, required int count, required double velocity,
  required bool keyboardVisible,
}) {
  if (keyboardVisible || count < 2 || index < 0 || index >= count ||
      !velocity.isFinite || velocity.abs() < 300) return null;
  final next = index + (velocity < 0 ? 1 : -1);
  return next >= 0 && next < count ? next : null;
}

/// Local to a role's hub. Detail routes and modal controls own their gestures.
class SwlTabPages extends StatefulWidget {
  const SwlTabPages({super.key, required this.index, required this.count,
    required this.buildPage, required this.onChanged, this.canSwipe = true});

  final int index, count;
  final IndexedWidgetBuilder buildPage;
  final ValueChanged<int> onChanged;
  final bool canSwipe;

  @override
  State<SwlTabPages> createState() => _SwlTabPagesState();
}

class _SwlTabPagesState extends State<SwlTabPages> {
  late final PageController _controller = PageController(
    initialPage: widget.index, keepPage: false,
  );

  @override
  void didUpdateWidget(covariant SwlTabPages oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index == oldWidget.index || !_controller.hasClients) return;
    final index = widget.index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients || widget.index != index) return;
      if (_controller.page?.round() != index) _controller.jumpToPage(index);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageView.builder(
    controller: _controller,
    physics: widget.canSwipe && MediaQuery.viewInsetsOf(context).bottom == 0
        ? null : const NeverScrollableScrollPhysics(),
    itemCount: widget.count,
    onPageChanged: (index) {
      if (index != widget.index) widget.onChanged(index);
    },
    itemBuilder: (context, index) => _KeptPage(child: widget.buildPage(context, index)),
  );
}

class _KeptPage extends StatefulWidget {
  const _KeptPage({required this.child});
  final Widget child;

  @override
  State<_KeptPage> createState() => _KeptPageState();
}

class _KeptPageState extends State<_KeptPage> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
