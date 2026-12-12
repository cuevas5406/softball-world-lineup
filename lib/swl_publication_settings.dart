import 'dart:math';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Internal audit reference, never derived from names or documents.
String swlPublicationReference([String? requestId]) {
  if (requestId != null) {
    return 'AUT-${requestId.replaceAll('-', '').toUpperCase().replaceAll('0', 'G').replaceAll('1', 'H').substring(0, 24)}';
  }
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ23456789';
  final random = Random.secure();
  return 'AUT-${List.generate(24, (_) => alphabet[random.nextInt(alphabet.length)]).join()}';
}

class SwlPublicationSettings extends StatefulWidget {
  const SwlPublicationSettings({
    super.key, required this.client, required this.team, required this.player,
  });

  final SupabaseClient client;
  final String team;
  final String player;

  @override
  State<SwlPublicationSettings> createState() => _SwlPublicationSettingsState();
}

class _SwlPublicationSettingsState extends State<SwlPublicationSettings> {
  late final _reference = swlPublicationReference();
  String? _status;
  String? _error;
  bool _busy = false;
  bool _adult = false;
  bool _consent = false;

  @override
  void initState() {
    super.initState();
    _send('status');
  }

  Future<void> _send(String action) async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      final status = await widget.client.rpc('swl_pf_publication', params: {
        'p_action': action,
        'p_team': widget.team,
        'p_player': widget.player,
        if (action == 'authorize') ...{
          'p_adult_verified': _adult,
          'p_consent_verified': _consent,
          'p_reference': _reference,
        },
      }).timeout(const Duration(seconds: 12));
      if (mounted) setState(() => _status = status as String);
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _error = switch (error.code) {
        'PGRST202' => 'La gestión de visibilidad todavía no está disponible.',
        '42501' => 'No tienes permiso o la publicación ya fue retirada.',
        _ => 'No se confirmó el cambio. Revisa la autorización e inténtalo de nuevo.',
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo consultar la visibilidad.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Visibilidad deportiva'),
    scrollable: true,
    content: Column(mainAxisSize: MainAxisSize.min, children: [
      if (_status case final status?)
        Text(switch (status) {
          'public' => 'Ficha deportiva pública.',
          'withdrawn' => 'La publicación fue retirada.',
          'hidden' => 'La persona ocultó su ficha.',
          _ => 'La ficha se mantiene reservada hasta comprobar la autorización.',
        }),
      if (_status == 'pending') ...[
        CheckboxListTile(
          title: const Text('Verifiqué que es una persona mayor de edad'),
          value: _adult,
          onChanged: _busy ? null : (value) => setState(() => _adult = value == true),
        ),
        CheckboxListTile(
          title: const Text('Tengo su autorización expresa para publicar la ficha deportiva'),
          value: _consent,
          onChanged: _busy ? null : (value) => setState(() => _consent = value == true),
        ),
      ],
      if (_error case final error?) Text(error),
    ]),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
      if (_status == 'public' || _status == 'hidden')
        TextButton(onPressed: _busy ? null : () => _send('withdraw'),
          child: const Text('Retirar publicación')),
      if (_status == 'pending')
        FilledButton(
          onPressed: _busy || !_adult || !_consent
              ? null : () => _send('authorize'),
          child: const Text('Registrar autorización'),
        ),
    ],
  );
}
