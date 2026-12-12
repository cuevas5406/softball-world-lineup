import 'package:flutter/material.dart';

typedef SwlActiveFielder = ({String id, String name, String position, String jersey});

const swlFieldingCaptureEnabled = bool.fromEnvironment('SWL_V59_FIELDING_ENABLED');
String swlFielderLabel(SwlActiveFielder player) =>
    '${player.position} · ${player.name} · #${player.jersey}';

const swlFieldingPayloadKey = 'swl_fielding_credits';
const swlFieldingRouteKey = 'swl_fielding_route';

bool swlFieldingReviewed(List<Map<String, dynamic>> credits, int outs,
    {bool requiresError = false}) =>
    credits.isNotEmpty &&
    credits.fold<int>(0, (sum, credit) => sum + (credit['putouts'] as int)) == outs &&
    (!requiresError || credits.any((credit) => credit['errors'] == 1));

Future<List<Map<String, dynamic>>?> swlChooseFieldingCredits(
  BuildContext context, {
  required List<SwlActiveFielder> fielders,
  required int outs,
  required bool canChargeError,
  String? errorFielderId,
  ValueChanged<List<String>>? onRoute,
}) => showDialog<List<Map<String, dynamic>>>(
  context: context,
  builder: (dialog) => _FieldingCapture(
    fielders: fielders,
    outs: outs,
    canChargeError: canChargeError,
    errorFielderId: errorFielderId,
    onRoute: onRoute,
  ),
);

class _FieldingCapture extends StatefulWidget {
  const _FieldingCapture({
    required this.fielders,
    required this.outs,
    required this.canChargeError,
    this.errorFielderId,
    this.onRoute,
  });

  final List<SwlActiveFielder> fielders;
  final int outs;
  final bool canChargeError;
  final String? errorFielderId;
  final ValueChanged<List<String>>? onRoute;

  @override
  State<_FieldingCapture> createState() => _FieldingCaptureState();
}

enum _Credit { putout, assist, error }

class _FieldingCaptureState extends State<_FieldingCapture> {
  final _selection = <(SwlActiveFielder, _Credit)>[];
  _Credit? _mode;
  bool get _routeMode => widget.outs > 0 && _mode == null;

  List<(SwlActiveFielder, _Credit)> get _creditsInOrder {
    if (!_routeMode || _selection.isEmpty) return _selection;
    final terminal = _selection.length - 1;
    final intermediateOuts =
        _selection.take(terminal).where((entry) => entry.$2 == _Credit.putout).length;
    final hasFinalOut = intermediateOuts == widget.outs - 1;
    return [
      for (final (index, entry) in _selection.indexed)
        if (index == terminal && hasFinalOut)
          (entry.$1, _Credit.putout)
        else ...[
          entry,
          if (index < terminal && entry.$2 == _Credit.putout)
            (entry.$1, _Credit.assist),
        ],
    ];
  }

  static const _positions = <String, Offset>{
    'P': Offset(.50, .59), 'C': Offset(.50, .89),
    '1B': Offset(.78, .64), '2B': Offset(.64, .47),
    'SS': Offset(.36, .47), '3B': Offset(.22, .64),
    'LF': Offset(.20, .27), 'CF': Offset(.50, .16),
    'RF': Offset(.80, .27), 'SF': Offset(.50, .33),
  };
  static const _numbers = {
    'P': 1, 'C': 2, '1B': 3, '2B': 4, '3B': 5, 'SS': 6,
    'LF': 7, 'CF': 8, 'RF': 9, 'SF': 10,
  };

  int get _outs => _creditsInOrder.where((e) => e.$2 == _Credit.putout).length;

  void _select(SwlActiveFielder player, _Credit mode) {
    if (mode == _Credit.putout && _outs == widget.outs) return;
    if (mode == _Credit.assist && _selection.contains((player, mode))) return;
    if (mode == _Credit.error && _selection.any((e) => e.$2 == mode)) return;
    setState(() => _selection.add((player, mode)));
  }

  @override
  Widget build(BuildContext context) {
    final modes = [
      if (widget.outs > 0) _Credit.putout,
      if (widget.outs > 0 || widget.errorFielderId != null ||
          (widget.canChargeError && _selection.any((entry) => entry.$2 == _Credit.error))) _Credit.assist,
      if (widget.canChargeError) _Credit.error,
    ];
    final mode = _mode ?? (widget.outs > 0 ? _Credit.assist :
        widget.canChargeError ? _Credit.error : modes.firstOrNull);
    final observed = _creditsInOrder;
    final fielders = widget.fielders.where((p) => _positions.containsKey(p.position));
    final credits = [
      for (final player in widget.fielders)
        if (observed.any((e) => e.$1.id == player.id))
          <String, dynamic>{
            'player_id': player.id,
            'position': player.position,
            'putouts': observed.where((e) => e.$1.id == player.id && e.$2 == _Credit.putout).length,
            'assist': observed.contains((player, _Credit.assist)),
            'errors': observed.contains((player, _Credit.error)) ? 1 : 0,
          },
    ];
    final conflict = credits.any((row) =>
        (row['player_id'] == widget.errorFielderId || row['errors'] == 1) &&
        row['assist'] == true && row['putouts'] == 0);
    final missingOuts = widget.outs - _outs;
    final needsPartialConfirmation = missingOuts > 0;
    String label(_Credit mode) => switch (mode) {
      _Credit.putout => 'Out (PO)',
      _Credit.assist => 'Asistencia',
      _Credit.error => 'Error',
    };
    final viewport = MediaQuery.sizeOf(context);
    final fieldWidth = (viewport.width - 88).clamp(0.0, 510.0).toDouble();
    final fieldHeight = (fieldWidth / 1.04)
        .clamp(0.0, viewport.height * .48).toDouble();
    return AlertDialog(
      title: const Text('Créditos de defensa'),
      scrollable: true,
      content: SizedBox(
        width: fieldWidth,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(widget.outs == 1
              ? 'Toca a los defensores en el orden de la pelota. El último registra el out.'
              : widget.outs > 1
                  ? 'Toca a los defensores en el orden de la pelota. Marca el primer out y sigue el tiro hasta el último defensor. Para outs separados usa Out (PO).'
                  : 'Elige el crédito y toca al defensor en el terreno.'),
          if (widget.outs == 0 && (widget.errorFielderId != null || widget.canChargeError))
            const Text('Acredita una asistencia solo si la acción habría producido un out '
              'sin el error de un compañero.'),
          if (modes.length > 1)
            Wrap(spacing: 6, children: [
              for (final option in modes)
                ChoiceChip(label: Text(label(option)), selected: _mode == option || (widget.outs == 0 && mode == option),
                  onSelected: (_) => setState(() {
                    if (_routeMode && _selection.isNotEmpty) {
                      final confirmed = _creditsInOrder;
                      _selection..clear()..addAll(confirmed);
                    }
                    _mode = option;
                  })),
            ]),
          SizedBox(
            width: fieldWidth,
            height: fieldHeight,
            child: Stack(children: [
              Positioned.fill(child: CustomPaint(painter: _DiamondPainter([
                for (final (player, _) in _selection)
                  if (_positions[player.position] case final point?) point,
              ]))),
              for (final player in fielders)
                Positioned(
                  left: fieldWidth * (_positions[player.position]!.dx - .12),
                  top: fieldHeight * _positions[player.position]!.dy - 22,
                  width: fieldWidth * .24,
                  child: Builder(builder: (context) {
                    final picked = [
                      for (final (index, entry) in _selection.indexed)
                        if (entry.$1.id == player.id) index + 1,
                    ];
                    return Semantics(
                      button: true,
                      label: swlFielderLabel(player),
                      child: InkWell(
                        key: ValueKey('diamond-${player.id}'),
                        borderRadius: BorderRadius.circular(18),
                        onTap: mode == null ? null : () => _select(player, mode),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 44),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            color: picked.isEmpty ? const Color(0xee142f25) : Colors.amber,
                            border: Border.all(color: Colors.white70),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Text('${player.position} · #${player.jersey}',
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10, color: picked.isEmpty ? Colors.white : Colors.black)),
                            Text(player.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10, color: picked.isEmpty ? Colors.white : Colors.black)),
                            if (picked.isNotEmpty)
                              Text(picked.join('·'), style: const TextStyle(fontSize: 9, color: Colors.black)),
                          ]),
                        ),
                      ),
                    );
                  }),
                ),
            ]),
          ),
          if (_routeMode && widget.outs > 1 && _selection.isNotEmpty &&
              !_selection.any((entry) => entry.$2 == _Credit.putout))
            TextButton(
              onPressed: () => setState(() => _selection[_selection.length - 1] =
                  (_selection.last.$1, _Credit.putout)),
              child: const Text('Marcar el primer out aquí'),
            ),
          if (_selection.isNotEmpty)
            Text(observed.map((entry) =>
              '${_numbers[entry.$1.position]} ${label(entry.$2)}').join(' → ')),
          if (widget.outs > 0) ...[
            Text('Outs acreditados: $_outs/${widget.outs}'),
            const Text('Al registrar créditos confirmas que incluiste todas las asistencias observadas.'),
          ],
          if (conflict)
            const Text('El responsable del error requiere un PO para acreditar también una asistencia.'),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Volver')),
        IconButton(
          tooltip: 'Deshacer última selección',
          onPressed: _selection.isEmpty ? null : () => setState(_selection.removeLast),
          icon: const Icon(Icons.undo),
        ),
        FilledButton(
          onPressed: conflict ? null : () async {
            if (needsPartialConfirmation) {
              final accepted = await showDialog<bool>(
                context: context,
                builder: (dialog) => AlertDialog(
                  title: const Text('Créditos defensivos incompletos'),
                  content: Text('Faltan $missingOuts outs por atribuir. '
                    'Los outs del marcador se registrarán y la atribución individual quedará parcial.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('Completar créditos')),
                    FilledButton(onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('Confirmar registro parcial')),
                  ],
                ),
              );
              if (!context.mounted || accepted != true) return;
            }
            if (_routeMode && !needsPartialConfirmation && _selection.isNotEmpty) {
              widget.onRoute?.call(_selection.map((entry) => entry.$1.position).toList());
            }
            Navigator.pop(context, credits);
          },
          child: Text(needsPartialConfirmation ? 'Continuar con créditos parciales'
              : credits.isNotEmpty ? 'Registrar créditos'
              : widget.errorFielderId != null ? 'Registrar solo el error' : 'Solo jugada'),
        ),
      ],
    );
  }
}

class _DiamondPainter extends CustomPainter {
  const _DiamondPainter(this.sequence);
  final List<Offset> sequence;

  @override
  void paint(Canvas canvas, Size size) {
    Offset point(double x, double y) => Offset(x * size.width, y * size.height);
    final surface = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14));
    canvas.save();
    canvas.clipRRect(surface);
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xff174630));
    for (var i = 0; i < 8; i += 2) {
      canvas.drawRect(Rect.fromLTWH(0, size.height * i / 8, size.width, size.height / 8),
        Paint()..color = const Color(0xff1d5538));
    }
    final home = point(.50, .80);
    final first = point(.73, .58);
    final second = point(.50, .38);
    final third = point(.27, .58);
    final dirt = Path()..moveTo(home.dx, home.dy)
      ..lineTo(first.dx, first.dy)..lineTo(second.dx, second.dy)
      ..lineTo(third.dx, third.dy)..close();
    canvas.drawPath(dirt, Paint()..color = const Color(0xffb7774e));
    canvas.drawCircle(point(.50, .59), size.width * .048, Paint()..color = const Color(0xffd29861));
    final chalk = Paint()..color = Colors.white70..strokeWidth = 1.5;
    canvas.drawLine(home, point(.97, .34), chalk);
    canvas.drawLine(home, point(.03, .34), chalk);
    for (final base in [home, first, second, third]) {
      canvas.save();
      canvas.translate(base.dx, base.dy);
      canvas.rotate(.785398);
      canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: 10, height: 10),
        Paint()..color = Colors.white);
      canvas.restore();
    }
    final passes = Paint()..color = Colors.amberAccent..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 1; i < sequence.length; i++) {
      canvas.drawLine(point(sequence[i-1].dx, sequence[i-1].dy),
        point(sequence[i].dx, sequence[i].dy), passes);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DiamondPainter oldDelegate) =>
      oldDelegate.sequence.length != sequence.length ||
      sequence.indexed.any((entry) => entry.$2 != oldDelegate.sequence[entry.$1]);
}
