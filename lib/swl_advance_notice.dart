import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_agenda_date.dart';
import 'swl_collapsible_section.dart';

class SwlAdvanceNotice extends StatefulWidget {
  const SwlAdvanceNotice({
    super.key,
    required this.game,
    required this.onChanged,
  });
  final String game;
  final VoidCallback onChanged;

  @override
  State<SwlAdvanceNotice> createState() => _SwlAdvanceNoticeState();
}

class _SwlAdvanceNoticeState extends State<SwlAdvanceNotice> {
  Map<String, dynamic>? _state;
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _run('read');
  }

  Future<void> _run(String action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final value = Map<String, dynamic>.from(
        await Supabase.instance.client
                .rpc(
                  'swl_v59_advance',
                  params: {
                    'p_game': widget.game,
                    'p_action': action,
                    'p_revision': _state?['revision'],
                  },
                )
                .timeout(const Duration(seconds: 10))
            as Map,
      );
      if (!mounted) return;
      setState(() {
        _state = value;
        _message = switch (action) {
          'request' => 'Solicitud enviada al rival.',
          'accept' => 'Adelanto confirmado. Ya se permite iniciar con ambas alineaciones.',
          'reject' => 'Adelanto rechazado. Se mantiene el horario previsto.',
          _ => null,
        };
      });
      if (action != 'read') widget.onChanged();
    } catch (_) {
      if (mounted && action != 'read')
        setState(() {
          _message =
              'No se confirmó la decisión. Actualiza antes de reintentar.';
        });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    if (state == null || state.isEmpty) return const SizedBox.shrink();
    final date = DateTime.tryParse('${state['scheduled_at']}');
    final pending = state['pending'] == true;
    // The server repeats this check using its transaction clock at start.
    final needsApproval = date == null ||
        date.isAfter(DateTime.now().add(const Duration(minutes: 30)));
    return SwlCollapsibleSection(
      title: 'Horario e inicio anticipado',
      children: [
        if (date != null) ListTile(title: Text(swlVenueDate(date))),
        if (_message case final String message)
          ListTile(subtitle: Text(message)),
        if (!needsApproval && !pending)
          const ListTile(subtitle: Text('Puedes iniciar cuando ambas alineaciones estén confirmadas.')),
        if (pending)
          const ListTile(subtitle: Text('Pendiente de aprobación del rival.')),
        Wrap(
          spacing: 8,
          children: [
            TextButton(
              onPressed: _busy ? null : () => _run('read'),
              child: const Text('Actualizar'),
            ),
            if (needsApproval && !pending && state['can_request'] == true && _message == null)
              FilledButton(
                onPressed: _busy ? null : () => _run('request'),
                child: const Text('Solicitar adelanto'),
              ),
            if (state['can_respond'] == true) ...[
              FilledButton(
                onPressed: _busy ? null : () => _run('accept'),
                child: const Text('Aceptar adelanto'),
              ),
              TextButton(
                onPressed: _busy ? null : () => _run('reject'),
                child: const Text('Rechazar adelanto'),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
