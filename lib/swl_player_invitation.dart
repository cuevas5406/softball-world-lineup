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
    this.runWhatsApp,
    this.teamName,
  });

  final String playerName;
  final String playerCode;
  final SwlInvitationAction run;
  final SwlInvitationAction? runWhatsApp;
  final String? teamName;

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
        if (widget.runWhatsApp case final run?) ...[
          OutlinedButton(
            onPressed: _busy || _state == 'linked' ? null : () => swlShareMessage(
              context,
              subject: 'Activa tu ficha deportiva SWL',
              message: '${widget.playerName} · ${widget.teamName ?? "tu equipo"}\n'
                  'Código deportivo: ${widget.playerCode}\n'
                  'Descarga Softball World Lineup cuando esté disponible. '
                  'Abre Pelotero, verifica tu correo y elige Usar invitación de WhatsApp. '
                  'Escribe tu código deportivo para solicitar el vínculo a tu mánager.',
            ),
            child: const Text('Compartir código deportivo'),
          ),
          TextButton(
            onPressed: _busy || _state == 'linked' ? null : () => showDialog<void>(
              context: context,
              builder: (_) => SwlWhatsAppInvitationDialog(run: run),
            ),
            child: const Text('Revisar solicitudes'),
          ),
        ],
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

Future<Map<String, dynamic>> swlWhatsAppInvitation(
  SupabaseClient client, String action, String? value, {
  String? teamId, String? playerId,
}) async {
  final row = await client.rpc('swl_pf_link_request', params: {
    'p_action': action,
    if (teamId != null) 'p_team': teamId,
    if (playerId != null) 'p_player': playerId,
    if (action == 'request') 'p_code': value,
    if (action == 'approve' || action == 'reject') 'p_request': value,
  }).timeout(const Duration(seconds: 12));
  return Map<String, dynamic>.from(row as Map);
}

class SwlWhatsAppInvitationDialog extends StatefulWidget {
  const SwlWhatsAppInvitationDialog({
    super.key, required this.run, this.recipient = false,
  });

  final SwlInvitationAction run;
  final bool recipient;

  @override
  State<SwlWhatsAppInvitationDialog> createState() => _SwlWhatsAppInvitationDialogState();
}

class _SwlWhatsAppInvitationDialogState extends State<SwlWhatsAppInvitationDialog> {
  String _state = '';
  String _code = '';
  String? _error;
  bool _busy = false;
  bool _allowReview = false;
  List<Map> _requests = [];

  @override
  void initState() {
    super.initState();
    if (!widget.recipient) _perform('status');
  }

  Future<void> _perform(String action, [String? value]) async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      final result = await widget.run(action, value);
      if (!mounted) return;
      setState(() {
        _state = result['state'] as String;
        _requests = (result['requests'] as List? ?? const []).whereType<Map>().toList();
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo confirmar la operación. Revisa la cuenta, el código o la vigencia de la solicitud.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _review(Map request) async {
    final verified = await showDialog<bool>(context: context, builder: (dialog) =>
      AlertDialog(
        title: const Text('Comprobar identidad'),
        content: Text('Confirma con el pelotero, en persona o por un canal conocido, '
            'que el correo verificado ${request['email']} le pertenece y que solicitó el vínculo.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Ya verifiqué su identidad')),
        ],
      ));
    if (mounted && verified == true) await _perform('approve', request['id'] as String);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.recipient ? 'Solicitar vínculo deportivo' : 'Revisar solicitudes'),
    scrollable: true,
    content: Column(mainAxisSize: MainAxisSize.min, children: [
      if (_error case final error?) Text(error),
      if (_state == 'linked') const Text('Ficha vinculada.'),
      if (widget.recipient && _state != 'linked') ...[
        if (_state == 'requested')
          const Text('Si la ficha reúne las condiciones, el mánager podrá revisar tu solicitud.'),
        TextField(
          enabled: !_busy,
          decoration: const InputDecoration(labelText: 'Código SWL'),
          onChanged: (value) => setState(() => _code = value.trim().toUpperCase()),
        ),
        CheckboxListTile(
          title: const Text('Comparto mi correo verificado con el administrador del equipo para que confirme mi identidad.'),
          value: _allowReview,
          onChanged: _busy ? null : (value) => setState(() => _allowReview = value == true),
        ),
        FilledButton(
          onPressed: _busy || !_allowReview || !RegExp(r'^SWL-[A-Z0-9]{2,24}$').hasMatch(_code)
              ? null : () => _perform('request', _code),
          child: const Text('Solicitar vínculo'),
        ),
      ] else if (_state != 'linked') ...[
        if (!_busy && _requests.isEmpty) const Text('No hay solicitudes pendientes.'),
        for (final request in _requests)
          ListTile(title: Text(request['email'] as String),
            trailing: TextButton(onPressed: _busy ? null : () => _review(request),
              child: const Text('Verificar'))),
        TextButton(onPressed: _busy ? null : () => _perform('status'), child: const Text('Actualizar')),
      ],
    ]),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar'))],
  );
}
