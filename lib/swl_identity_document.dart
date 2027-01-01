import 'swl_document_edge.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> swlShowIdentityDocument(BuildContext context, SupabaseClient client) =>
    swlDocumentEdgeEnabled
        ? showDialog<void>(context: context, builder: (_) => _DocumentDialog(client))
        : Future<void>.value();

Future<void> swlShowManagedIdentityDocument(
  BuildContext context, SupabaseClient client, String team, String player,
) => swlDocumentEdgeEnabled
    ? showDialog<void>(context: context,
        builder: (_) => _DocumentDialog(client, team: team, player: player))
    : Future<void>.value();

class _DocumentDialog extends StatefulWidget {
  const _DocumentDialog(this.client, {this.team, this.player});
  final String? team, player;
  final SupabaseClient client;

  @override
  State<_DocumentDialog> createState() => _DocumentDialogState();
}

class _DocumentDialogState extends State<_DocumentDialog> with WidgetsBindingObserver {
  final _number = TextEditingController();
  String _kind = 'cedula';
  String? _account;
  String? _message;
  bool _registered = false;
  bool _available = false;
  bool _busy = false;
  late final StreamSubscription<AuthState> _auth;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _account = widget.client.auth.currentUser?.id;
    WidgetsBinding.instance.addObserver(this);
    _auth = widget.client.auth.onAuthStateChange.listen((change) {
      if (!mounted || _account == null) return;
      if (change.event == AuthChangeEvent.signedOut || change.session?.user.id != _account) {
        setState(() {
          _account = null;
          _generation++;
          _number.clear();
          _available = false;
          _registered = false;
          _busy = false;
          _message = 'La sesión cambió. Cierra esta ventana.';
        });
      }
    });
    if (widget.team == null) {
      _call('status');
    } else {
      _available = true;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if ((state == AppLifecycleState.hidden || state == AppLifecycleState.paused) &&
        _number.text.isNotEmpty) {
      setState(_number.clear);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_auth.cancel());
    _number.dispose();
    super.dispose();
  }

  Future<void> _call(String action) async {
    if (_busy || _account == null || widget.client.auth.currentUser?.id != _account) return;
    final generation = _generation;
    bool current() => mounted && generation == _generation &&
        widget.client.auth.currentUser?.id == _account;
    setState(() { _busy = true; _message = null; });
    try {
      final managed = widget.team != null;
      final response = await swlCallDocumentEdge(widget.client, {
        'p_action': managed ? 'capture' : action,
        if (managed) ...{'p_team': widget.team, 'p_player': widget.player},
        if (action == 'save') ...{'p_kind': _kind, 'p_number': _number.text.trim()},
      }).timeout(const Duration(seconds: 12));
      if (!current()) return;
      setState(() {
        _available = true;
        _registered = response is Map && response['registered'] == true;
        if (response is Map && const ['cedula', 'pasaporte', 'otro'].contains(response['kind'])) {
          _kind = response['kind'] as String;
        }
        _number.clear();
      });
    } on PostgrestException catch (error) {
      if (current()) setState(() => _message = switch ((error.code, error.message)) {
        (_, 'PF_DOCUMENT_STORAGE_UNAVAILABLE' || 'PF_DOCUMENT_KEY_INVALID') =>
          'El almacenamiento seguro todavía no está habilitado en Oficial.',
        ('55000', 'PF_DOCUMENT_RETENTION_PENDING') =>
          'El documento anterior está retirado y sujeto a su plazo de conservación.',

        ('PGRST202', _) => 'Documentos privados todavía no están habilitados.',
        ('42501', _) => widget.team == null
          ? 'Esta opción requiere tu perfil de pelotero vinculado.'
          : 'Se requiere un consentimiento vigente de captura para este pelotero.',
        ('22023', _) => 'Revisa el tipo y el número del documento.',
        _ => 'No se pudo confirmar el cambio.',
      });
    } catch (_) {
      if (current()) setState(() => _message = 'No se pudo consultar el documento.');
    } finally {
      if (current()) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Documento privado'),
    scrollable: true,
    content: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(widget.team == null
        ? 'Este dato es opcional. Se guarda cifrado y queda fuera del perfil público.'
        : 'Registra el documento solo con consentimiento del pelotero verificado por el operador.'),
      if (_available) ...[
        Text(_registered ? 'Documento registrado' : 'Sin documento registrado'),
        DropdownButtonFormField<String>(
          key: ValueKey(_kind), initialValue: _kind,
          items: const [
            DropdownMenuItem(value: 'cedula', child: Text('Cédula')),
            DropdownMenuItem(value: 'pasaporte', child: Text('Pasaporte')),
            DropdownMenuItem(value: 'otro', child: Text('Otro documento')),
          ],
          onChanged: _busy ? null : (value) { if (value != null) setState(() => _kind = value); },
        ),
        TextField(controller: _number, obscureText: true, enableInteractiveSelection: false, enableSuggestions: false,
          autocorrect: false, enabled: !_busy, maxLength: 40,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: _registered ? 'Nuevo número' : 'Número del documento')),
      ],
      if (_message != null) Text(_message!),
    ]),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
      if (_available && _registered && widget.team == null)
        TextButton(onPressed: _busy ? null : () async {
          final confirmed = await showDialog<bool>(context: context, builder: (dialog) =>
            AlertDialog(title: const Text('¿Quitar tu documento privado?'), actions: [
              TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancelar')),
              FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Quitar')),
            ]));
          if (mounted && confirmed == true) await _call('remove');
        }, child: const Text('Quitar')),
      if (_available)
        FilledButton(onPressed: _busy || _number.text.trim().length < 3 ? null : () => _call('save'),
          child: const Text('Guardar')),
    ],
  );
}
