import 'swl_share_message.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

typedef SwlInvitationAction =
    Future<Map<String, dynamic>> Function(String action, String? email);

Future<Map<String, dynamic>> swlRosterInvitation(
  String teamId,
  String playerId,
  String action,
  String? email,
) async {
  final result = await Supabase.instance.client.rpc(
    'swl_v58_player_invitation',
    params: {
      'p_team': teamId,
      'p_player': playerId,
      'p_action': action,
      'p_email': email,
    },
  ).timeout(const Duration(seconds: 12));
  return Map<String, dynamic>.from(result as Map);
}

class SwlPlayerInvitationDialog extends StatefulWidget {
  const SwlPlayerInvitationDialog({
    super.key,
    required this.playerName,
    required this.playerCode,
    required this.run,
  });

  final String playerName;
  final String playerCode;
  final SwlInvitationAction run;

  @override
  State<SwlPlayerInvitationDialog> createState() =>
      _SwlPlayerInvitationDialogState();
}

class _SwlPlayerInvitationDialogState extends State<SwlPlayerInvitationDialog> {
  final _email = TextEditingController();
  String? _state;
  String? _error;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _perform('status');
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _perform(String action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.run(action, action == 'issue' ? _email.text.trim() : null);
      if (!mounted) return;
      setState(() {
        _state = result['state'] as String?;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _state = null;
        _error = error is PostgrestException
            ? (error.code == 'PGRST202'
                  ? 'La emisión de invitaciones aún no está habilitada.'
                  : error.message)
            : 'No se confirmó la operación. Consulta el estado antes de reintentar.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share() async {
    final uri = Uri.https('wa.me', '/', {
      'text': 'Invitación de Softball World Lineup para ${widget.playerName}. '
          'Inicia sesión con el correo verificado al que está dirigida. '
          'En Pelotero → Vincular mi ficha introduce el código '
          '${widget.playerCode}. La autorización vence en 24 horas.',
    });
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // El código permanece disponible para volver a intentar el envío.
    }
    if (!opened && mounted) {
      setState(() => _error = 'No se pudo abrir WhatsApp.');
    }
  }

  Future<void> _shareOptions() => swlShareMessage(
    context,
    subject: 'Invitación de Softball World Lineup',
    message: 'Hola ${widget.playerName}. Inicia sesión con tu correo verificado '
        'y vincula tu ficha en Pelotero con el código ${widget.playerCode}. '
        'La autorización vence en 24 horas.',
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Invitar pelotero · ${widget.playerName}'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_busy && _state == null) const Text('Consultando invitación…'),
        if (_state != null)
          Text(switch (_state) {
            'linked' => 'Vinculado',
            'pending' => 'Invitación pendiente',
            _ => 'Sin vincular',
          }),
        if (_error != null) Text(_error!),
        if (_state == 'unlinked' || _state == 'pending') ...[
          const Text('Verifica la identidad del pelotero antes de invitarlo. '
              'Para vincular tu propia ficha, solicita la verificación de un '
              'mánager independiente autorizado.'),
          TextField(
            controller: _email,
            enabled: !_busy,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Correo verificado'),
          ),
          FilledButton(
            onPressed: _busy ? null : () => _perform('issue'),
            child: Text(_state == 'pending' ? 'Renovar invitación' : 'Emitir invitación'),
          ),
        ],
        if (_state == 'pending')
          OutlinedButton(
            onPressed: _busy ? null : _share,
            child: const Text('Compartir por WhatsApp'),
          ),
        if (_state == 'pending')
          TextButton(
            onPressed: _busy ? null : _shareOptions,
            child: const Text('Más opciones para compartir'),
          ),
        if (_state == 'pending')
          TextButton(
            onPressed: _busy ? null : () => _perform('revoke'),
            child: const Text('Revocar invitación'),
          ),
        if (!_busy && _state == null)
          TextButton(
            onPressed: () => _perform('status'),
            child: const Text('Consultar estado'),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cerrar'),
      ),
    ],
  );
}
