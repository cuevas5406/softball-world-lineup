import 'dart:math' as math;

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
  bool requireSelectedError = false,
  bool allowAssistWithoutOut = true,
  bool forceDoublePlayFromFirst = false,
  bool allowFlyDoublePlay = false,
  bool initialFlyDoublePlay = false,
  bool catchOnly = false,
  ValueChanged<List<String>>? onRoute,
}) => showDialog<List<Map<String, dynamic>>>(
  context: context,
  builder: (dialog) => _FieldingCapture(
    fielders: fielders,
    outs: outs,
    canChargeError: canChargeError,
    errorFielderId: errorFielderId,
    requireSelectedError: requireSelectedError,
    allowAssistWithoutOut: allowAssistWithoutOut,
    forceDoublePlayFromFirst: forceDoublePlayFromFirst,
    allowFlyDoublePlay: allowFlyDoublePlay,
    initialFlyDoublePlay: initialFlyDoublePlay,
    catchOnly: catchOnly,
    onRoute: onRoute,
  ),
);

class _FieldingCapture extends StatefulWidget {
  const _FieldingCapture({
    required this.fielders,
    required this.outs,
    required this.canChargeError,
    this.errorFielderId,
    required this.requireSelectedError,
    required this.allowAssistWithoutOut,
    required this.forceDoublePlayFromFirst,
    required this.allowFlyDoublePlay,
    required this.initialFlyDoublePlay,
    required this.catchOnly,
    this.onRoute,
  });

  final List<SwlActiveFielder> fielders;
  final int outs;
  final bool canChargeError;
  final String? errorFielderId;
  final bool requireSelectedError, allowAssistWithoutOut;
  final bool forceDoublePlayFromFirst;
  final bool allowFlyDoublePlay;
  final bool initialFlyDoublePlay;
  final bool catchOnly;
  final ValueChanged<List<String>>? onRoute;

  @override
  State<_FieldingCapture> createState() => _FieldingCaptureState();
}

enum _Credit { putout, assist, error }

class _FieldingCaptureState extends State<_FieldingCapture> {
  final _selection = <(SwlActiveFielder, _Credit)>[];
  late _Credit? _mode = widget.catchOnly ? _Credit.putout : null;
  late bool _flyDoublePlay = widget.initialFlyDoublePlay && widget.allowFlyDoublePlay;
  bool get _routeMode => widget.outs > 0 && _mode == null;

  // Infer a force double play only when the scorer selected the runner
  // from first and the route has a conventional middle-infield pivot.
  // A fielder may receive the ball again (e.g. 3-4-3 or 3-6-3).
  bool get _automaticPivot {
    if (!_routeMode || _flyDoublePlay || !widget.forceDoublePlayFromFirst || widget.outs != 2 ||
        _selection.length != 3 ||
        _selection.any((entry) => entry.$2 != _Credit.assist)) return false;
    final positions = _selection.map((entry) => entry.$1.position).toList();
    return positions[0] != positions[1] && positions[1] != positions[2] &&
        const {'1B', 'P'}.contains(positions.last) &&
        const {'P', 'C', '1B', '3B', 'SS', '2B'}.contains(positions.first) &&
        const {'SS', '2B'}.contains(positions[1]);
  }

  List<(SwlActiveFielder, _Credit)> get _creditsInOrder {
    if (!_routeMode || _selection.isEmpty) return _selection;
    if (_flyDoublePlay && widget.allowFlyDoublePlay && widget.outs == 2 &&
        _selection.every((entry) => entry.$2 == _Credit.assist)) {
      // The caught ball is the first PO, then the throw or relay retires
      // the runner. One touch alone cannot establish the second out.
      return [
        (_selection.first.$1, _Credit.putout),
        if (_selection.length > 1) ...[
          for (final entry in _selection.take(_selection.length - 1))
            (entry.$1, _Credit.assist),
          (_selection.last.$1, _Credit.putout),
        ],
      ];
    }
    if (_automaticPivot) return [
      (_selection[0].$1, _Credit.assist),
      (_selection[1].$1, _Credit.putout),
      (_selection[1].$1, _Credit.assist),
      (_selection[2].$1, _Credit.putout),
    ];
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
    'P': Offset(.50, .65), 'C': Offset(.50, .88),
    '1B': Offset(.84, .65), '2B': Offset(.67, .47),
    'SS': Offset(.33, .47), '3B': Offset(.16, .65),
    'LF': Offset(.16, .25), 'CF': Offset(.50, .12),
    'RF': Offset(.84, .25), 'SF': Offset(.50, .30),
  };
  static const _numbers = {
    'P': 1, 'C': 2, '1B': 3, '2B': 4, '3B': 5, 'SS': 6,
    'LF': 7, 'CF': 8, 'RF': 9, 'SF': 10,
  };

  int get _outs => _creditsInOrder.where((e) => e.$2 == _Credit.putout).length;

  void _select(SwlActiveFielder player, _Credit mode) {
    if (mode == _Credit.putout && _outs == widget.outs) return;
    if (mode == _Credit.assist) {
      // In route mode the sequence is chronological, not a set of players.
      // Avoid duplicate consecutive taps, but keep return throws; canonical
      // credits already aggregate assists once per player.
      if (_routeMode) {
        if (_selection.isNotEmpty && _selection.last.$1.id == player.id) return;
      } else if (_selection.contains((player, mode))) {
        return;
      }
    }
    if (mode == _Credit.error && _selection.any((e) => e.$2 == mode)) return;
    setState(() => _selection.add((player, mode)));
  }

  @override
  Widget build(BuildContext context) {
    final modes = widget.catchOnly ? <_Credit>[_Credit.putout] : [
      if (widget.outs > 0) _Credit.putout,
      if (widget.outs > 0 || (widget.allowAssistWithoutOut && (widget.errorFielderId != null ||
          (widget.canChargeError && _selection.any((entry) => entry.$2 == _Credit.error))))) _Credit.assist,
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
    final missingError = widget.requireSelectedError && !credits.any((row) => row['errors'] == 1);
    final missingOuts = widget.outs - _outs;
    final needsPartialConfirmation = missingOuts > 0;
    final markedOuts = _selection.where((entry) => entry.$2 == _Credit.putout).length;
    final canMarkIntermediateOut = _routeMode && widget.outs > 1 &&
        _selection.isNotEmpty && !_automaticPivot && !_flyDoublePlay &&
        _selection.last.$2 != _Credit.putout && markedOuts < widget.outs - 1;
    final routeTooLong = _routeMode && _selection.length > 10;
    String label(_Credit mode) => switch (mode) {
      _Credit.putout => 'Out (PO)',
      _Credit.assist => 'Asistencia',
      _Credit.error => 'Error',
    };
    final viewport = MediaQuery.sizeOf(context);
    final contentWidth = (viewport.width - 56).clamp(0.0, 510.0).toDouble();
    final cardHeight = math.max(48.0, MediaQuery.textScalerOf(context).scale(10) * 3.5 + 8);
    // AlertDialog measures intrinsic dimensions. Give LayoutBuilder a tight
    // box in both axes before its actual layout to avoid intrinsic queries.
    final fieldHeight = math.max(cardHeight * 6,
        math.min(contentWidth / 1.04, viewport.height * .48));
    return AlertDialog(
      title: const Text('Créditos de defensa'),
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      content: SizedBox(
        width: contentWidth,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(widget.catchOnly ? 'Toca al defensor que atrapó el elevado.' : widget.outs == 1
              ? 'Toca a los defensores en el orden de la pelota. El último registra el out.'
              : widget.outs > 1
                  ? 'Toca a los defensores en el orden de la pelota. En una doble matanza convencional se asignan los créditos automáticamente. Para jugadas especiales puedes indicar los outs.'
                  : 'Elige el crédito y toca al defensor en el terreno.'),
          if (widget.outs == 0 && widget.allowAssistWithoutOut && (widget.errorFielderId != null || widget.canChargeError))
            const Text('Acredita una asistencia solo si la acción habría producido un out '
              'sin el error de un compañero.'),
          if (modes.length > 1 && !widget.initialFlyDoublePlay)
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
          if (widget.allowFlyDoublePlay && !widget.initialFlyDoublePlay && widget.outs == 2 && _routeMode)
            ChoiceChip(
              label: const Text('Fly atrapado + tiro'),
              selected: _flyDoublePlay,
              onSelected: markedOuts > 0 ? null : (value) =>
                  setState(() => _flyDoublePlay = value),
            ),
          SizedBox(
            width: contentWidth,
            height: fieldHeight,
            child: LayoutBuilder(builder: (context, constraints) {
            final fieldWidth = math.min(constraints.maxWidth, constraints.maxHeight * 1.15);
            return Center(child: SizedBox(
            key: const ValueKey('fielding-diamond'),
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
                  top: fieldHeight * _positions[player.position]!.dy - cardHeight / 2,
                  width: fieldWidth * .24,
                  height: cardHeight,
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
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            color: picked.isEmpty ? const Color(0xee142f25) : Colors.amber,
                            border: Border.all(color: Colors.white70),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Text('${player.position} · #${player.jersey}',
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10, height: 1.1, color: picked.isEmpty ? Colors.white : Colors.black)),
                            Text(player.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10, height: 1.1, color: picked.isEmpty ? Colors.white : Colors.black)),
                            if (picked.isNotEmpty)
                              Text(picked.join('·'), maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 9, height: 1.1, color: Colors.black)),
                          ]),
                        ),
                      ),
                    );
                  }),
                ),
            ]),
          ));
          })),
          if (canMarkIntermediateOut)
            TextButton(
              onPressed: () => setState(() => _selection[_selection.length - 1] =
                  (_selection.last.$1, _Credit.putout)),
              child: Text(markedOuts == 0 ? 'Marcar el primer out aquí' :
                  'Marcar el siguiente out aquí'),
            ),
          if (routeTooLong)
            const Text('Se guardarán los créditos; el recorrido supera el límite de 10 toques del servidor.'),
          if (_selection.isNotEmpty)
            Text(observed.map((entry) =>
              '${_numbers[entry.$1.position]} ${label(entry.$2)}').join(' → ')),
          if (widget.outs > 0) ...[
            Text('Outs acreditados: $_outs/${widget.outs}'),
            const Text('Al registrar créditos confirmas que incluiste todas las asistencias observadas.'),
          ],
          if (missingError) const Text('Selecciona el defensor responsable del error.'),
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
          onPressed: conflict || missingError ? null : () async {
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
            if (_routeMode && !needsPartialConfirmation && _selection.isNotEmpty && !routeTooLong) {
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
