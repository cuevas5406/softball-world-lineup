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
  Future<void>? _startup;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _startup = Future<void>.sync(widget.initialize).timeout(widget.deadline);
      });
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _startup,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.done && !snapshot.hasError) {
        return widget.ready;
      }
      return Scaffold(body: SafeArea(child: Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (!snapshot.hasError) const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            snapshot.hasError
                ? 'No se pudo iniciar la conexión con LAB. Comprueba la conexión y vuelve a abrir SWL.'
                : 'Iniciando Softball World Lineup…',
            textAlign: TextAlign.center,
          ),
        ]),
      ))));
    },
  );
}
