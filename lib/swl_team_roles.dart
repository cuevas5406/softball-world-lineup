import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SwlTeamRoles extends StatefulWidget {
  const SwlTeamRoles({super.key, this.teamId, this.teamName});

  final String? teamId;
  final String? teamName;

  @override
  State<SwlTeamRoles> createState() => _SwlTeamRolesState();
}

class _SwlTeamRolesState extends State<SwlTeamRoles> {
  final _client = Supabase.instance.client;
  final _email = TextEditingController();
  int _hours = 24;
  bool _busy = false;
  late Future<Map<String, dynamic>> _roles;

  @override
  void initState() {
    super.initState();
    _roles = _load();
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _load() async => Map<String, dynamic>.from(
    await _client.rpc('swl_v58_team_roles', params: {'p_team': widget.teamId})
        .timeout(const Duration(seconds: 12)) as Map,
  );

  Future<void> _change(String action, String label, {
    String? request, String? target,
  }) async {
    if (_busy) return;
    final email = _email.text.trim();
    final hours = _hours;
    final needsEmail = const {'invite', 'temporary', 'transfer'}.contains(action);
    if (needsEmail && !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Introduce el correo confirmado de la cuenta.')),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(label),
        content: Text(needsEmail ? email : 'Confirma el cambio administrativo.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Volver')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Confirmar')),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await _client.rpc('swl_v58_change_team_role', params: {
        'p_action': action, 'p_team': widget.teamId, 'p_request': request,
        'p_target': target, 'p_email': needsEmail ? email : null,
        'p_hours': action == 'temporary' ? hours : null,
      }).timeout(const Duration(seconds: 12));
      if (mounted && needsEmail) _email.clear();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(error is PostgrestException
            ? error.message : 'No se confirmó el cambio. Consulta el estado.'),
      ));
    } finally {
      if (mounted) setState(() {
        _busy = false;
        _roles = _load();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Administración de equipos')),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _roles,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: TextButton(
            onPressed: () => setState(() => _roles = _load()),
            child: const Text('No se pudo consultar la administración · Reintentar'),
          ));
        }
        final data = snapshot.data;
        if (data == null) return const Center(child: CircularProgressIndicator());
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (widget.teamName != null) Text(widget.teamName!,
              style: Theme.of(context).textTheme.titleLarge),
            for (final m in data['members'] as List)
              ListTile(
                title: Text(m['name'].toString()),
                subtitle: Text(m['owner'] == true ? 'Titular' :
                  m['expires'] == null ? 'Permanente' :
                  'Temporal · vence ${DateTime.parse(m['expires'] as String).toLocal().toString().substring(0, 16)}'),
                trailing: m['owner'] == true ? null : m['self'] == true
                  ? TextButton(onPressed: _busy ? null : () => _change('resign', 'Renunciar'),
                      child: const Text('Renunciar'))
                  : data['owner'] == true
                    ? TextButton(onPressed: _busy ? null : () => _change(
                        'revoke', 'Revocar nombramiento', target: m['id'] as String),
                        child: const Text('Revocar'))
                    : null,
              ),
            if (data['owner'] == true) ...[
              OutlinedButton(
                onPressed: _busy ? null : () => _change(
                  'recover_games', 'Recuperar encuentros de mánagers vencidos',
                ),
                child: const Text('Recuperar encuentros de mánagers vencidos'),
              ),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Correo del nuevo mánager'),
              ),
              DropdownButton<int>(
                value: _hours,
                items: const [
                  DropdownMenuItem(value: 24, child: Text('Temporal · 24 horas')),
                  DropdownMenuItem(value: 168, child: Text('Temporal · 7 días')),
                  DropdownMenuItem(value: 720, child: Text('Temporal · 30 días')),
                ],
                onChanged: _busy ? null : (value) => setState(() => _hours = value ?? 24),
              ),
              Wrap(spacing: 8, children: [
                for (final action in const {
                  'invite': 'Invitar permanente',
                  'temporary': 'Nombrar temporal',
                  'transfer': 'Transferir titularidad',
                }.entries)
                  OutlinedButton(onPressed: _busy ? null : () => _change(action.key, action.value),
                    child: Text(action.value)),
              ]),
            ],
            const Divider(),
            Text('Solicitudes pendientes', style: Theme.of(context).textTheme.titleMedium),
            if ((data['requests'] as List).isEmpty) const Text('No hay solicitudes pendientes.'),
            for (final r in data['requests'] as List)
              ListTile(
                title: Text(r['name'].toString()),
                subtitle: Text(r['kind'] == 'transfer' ? 'Transferencia de titularidad' : 'Nombramiento permanente'),
                trailing: Wrap(children: [
                  if (r['incoming'] == true)
                    TextButton(onPressed: _busy ? null : () => _change('accept', 'Aceptar', request: r['id'] as String),
                      child: const Text('Aceptar')),
                  TextButton(
                    onPressed: _busy ? null : () => _change(
                      r['incoming'] == true ? 'reject' : 'cancel',
                      r['incoming'] == true ? 'Rechazar' : 'Cancelar solicitud',
                      request: r['id'] as String),
                    child: Text(r['incoming'] == true ? 'Rechazar' : 'Cancelar')),
                ]),
              ),
          ],
        );
      },
    ),
  );
}
