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
  });

  final String playerName;
  final String playerCode;
  final SwlInvitationAction run;
  final SwlInvitationAction? runWhatsApp;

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
        if (widget.runWhatsApp case final run?)
          OutlinedButton(
            onPressed: _busy || _state == 'linked' ? null : () => showDialog<void>(
              context: context,
              builder: (_) => SwlWhatsAppInvitationDialog(run: run),
            ),
            child: const Text('Invitar por WhatsApp sin correo'),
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

Future<Map<String, dynamic>> swlWhatsAppInvitation(
  SupabaseClient client,
  String action,
  String? secret, {
  String? teamId,
  String? playerId,
}) async {
  final row = await client.rpc('swl_v59_whatsapp_invitation', params: {
    'p_action': action,
    if (teamId != null) 'p_team': teamId,
    if (playerId != null) 'p_player': playerId,
    if (secret != null) 'p_secret': secret,
  }).timeout(const Duration(seconds: 12));
  return Map<String, dynamic>.from(row as Map);
}

bool swlIsInvitationSecret(String value) => RegExp(r'^[a-f0-9]{64}$').hasMatch(value);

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
  String _state = 'unlinked';
  String _input = '';
  String? _secret;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (!widget.recipient) _perform('status');
  }

  Future<void> _perform(String action, [String? secret]) async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      final result = await widget.run(action, secret);
      if (!mounted) return;
      setState(() {
        _state = result['state'] as String;
        _secret = (result['token'] ?? result['challenge']) as String?;
        _input = '';
      });
    } catch (error) {
      if (mounted) setState(() => _error = error is PostgrestException &&
          (error.code == 'PGRST202' || error.code == '42883')
          ? 'Las invitaciones sin correo todavía no están disponibles.'
          : switch (action) {
              'request' => 'No se aceptó la invitación. Confirma el correo de tu cuenta y verifica con tu mánager que la invitación siga vigente.',
              'approve' => 'No se confirmó el vínculo. Revisa el código, su vigencia y si ya hay una invitación por correo.',
              _ => 'No se pudo confirmar la operación. Revisa tus permisos y actualiza el estado.',
            });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share(String secret) async {
    final message = 'Invitación de Softball World Lineup, válida por 24 horas. '
        'Crea una cuenta si aún no tienes una, confirma tu correo e inicia sesión. '
        'En Pelotero, elige «Usar invitación de WhatsApp» y pega este código:\n$secret';
    try {
      if (await launchUrl(Uri.https('wa.me', '/', {'text': message}),
          mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // El código también se puede copiar directamente.
    }
    if (mounted) setState(() => _error = 'No se pudo abrir WhatsApp. Puedes copiar el código.');
  }

  @override
  Widget build(BuildContext context) {
    final recipient = widget.recipient;
    final reviewing = _state == 'review';
    final linked = _state == 'linked';
    final showInput = recipient ? !reviewing : reviewing;
    return AlertDialog(
      title: Text(recipient ? 'Usar invitación de WhatsApp' : 'Invitar por WhatsApp sin correo'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (recipient && !reviewing)
            const Text('Pega el código que te envió tu mánager. Tu cuenta debe tener el correo verificado.'),
          if (recipient && reviewing)
            const Text('Envía este código de confirmación a tu mánager en la conversación de WhatsApp donde recibiste la invitación. La ficha aparecerá al confirmar el vínculo y actualizar el perfil.'),
          if (!recipient && reviewing)
            const Text('Confirma la identidad del pelotero en la conversación de WhatsApp donde lo invitaste. Pídele que te envíe su código de confirmación por ese chat.'),
          if (!recipient && _state == 'pending')
            const Text('Invitación pendiente. Vence en 24 horas desde su emisión.'),
          if (linked) const Text('Ficha vinculada.'),
          if (_error != null) Text(_error!),
          if (_busy) const LinearProgressIndicator(),
          if (showInput)
            TextField(
              key: ValueKey(_state),
              enabled: !_busy,
              autocorrect: false,
              enableSuggestions: false,
              maxLength: 64,
              decoration: InputDecoration(labelText: recipient ? 'Código de invitación' : 'Código de confirmación'),
              onChanged: (value) => setState(() => _input = value.trim().toLowerCase()),
            ),
          if (showInput)
            FilledButton(
              onPressed: _busy || !swlIsInvitationSecret(_input) ? null
                  : () => _perform(recipient ? 'request' : 'approve', _input),
              child: Text(recipient ? 'Solicitar vínculo' : 'Confirmar identidad y vincular'),
            ),
          if (_secret case final String secret) ...[
            SelectableText(secret),
            if (!recipient)
              FilledButton(onPressed: _busy ? null : () => _share(secret),
                child: const Text('Abrir WhatsApp')),
          ],
          if (!recipient && !linked) ...[
            FilledButton(
              onPressed: _busy ? null : () => _perform('issue'),
              child: Text(_state == 'unlinked' ? 'Emitir invitación' : 'Renovar invitación'),
            ),
            if (_state != 'unlinked')
              TextButton(onPressed: _busy ? null : () => _perform('revoke'),
                child: const Text('Revocar invitación')),
            TextButton(onPressed: _busy ? null : () => _perform('status'),
              child: const Text('Actualizar estado')),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cerrar')),
      ],
    );
  }
}
