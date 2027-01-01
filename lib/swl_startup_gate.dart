import 'package:flutter/material.dart';

/// Renders the startup UI before starting platform or session restoration.
class SwlStartupGate extends StatefulWidget {
  const SwlStartupGate({super.key, required this.initialize, required this.ready,
    this.deadline = const Duration(seconds: 15)});

  final Future<void> Function() initialize;
  final Widget ready;
  final Duration deadline;

  @override
  State<SwlStartupGate> createState() => _SwlStartupGateState();
}

class _SwlStartupGateState extends State<SwlStartupGate> {
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Future<void>.sync(widget.initialize).timeout(widget.deadline).then<void>(
        (_) {
          if (mounted) setState(() => _ready = true);
        },
        onError: (Object _, StackTrace _) {
          if (mounted) setState(() => _failed = true);
        },
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return widget.ready;
    return Scaffold(body: SafeArea(child: Center(child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (!_failed) const CircularProgressIndicator(),
        const SizedBox(height: 16),
        Text(
          _failed
              ? 'No se pudo iniciar la conexión con Oficial. Comprueba la conexión y vuelve a abrir SWL.'
              : 'Iniciando Softball World Lineup…',
          textAlign: TextAlign.center,
        ),
      ]),
    ))));
  }
}
