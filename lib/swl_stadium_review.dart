import 'swl_backoffice_mfa.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'dart:convert';
import 'dart:typed_data';

class SwlStadiumReview extends StatelessWidget {
  const SwlStadiumReview({super.key});

  @override
  Widget build(BuildContext context) => const SwlBackofficeGate(
    scope: 'stadiums', child: _StadiumQueue(),
  );
}

class _StadiumQueue extends StatefulWidget {
  const _StadiumQueue();

  @override
  State<_StadiumQueue> createState() => _SwlStadiumReviewState();
}

class _SwlStadiumReviewState extends State<_StadiumQueue> {
  final _client = Supabase.instance.client;
  late Future<List<dynamic>> _queue = _load();
  bool _busy = false;

  Future<List<dynamic>> _load() async {
    final account = _client.auth.currentUser?.id;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || account != _client.auth.currentUser?.id) {
      throw StateError('Sesión modificada');
    }
    final rows = await _client.rpc('swl_pf_backoffice_stadiums').timeout(const Duration(seconds: 12));
    if (!mounted || account != _client.auth.currentUser?.id) throw StateError('Sesión modificada');
    return rows as List<dynamic>;
  }

  Future<Uint8List?> _privatePicture(String stadium) async {
    final result = await _client.rpc('swl_pf_backoffice_stadium_picture',
      params: {'p_stadium': stadium}).timeout(const Duration(seconds: 5));
    if (result is! String || result.length > 336000) return null;
    final bytes = base64Decode(result);
    return bytes.length >= 33 && bytes.length <= 245760 &&
      bytes[0] == 137 && bytes[1] == 80 && bytes[2] == 78 && bytes[3] == 71 ? bytes : null;
  }

  Future<void> _review(Map row) async {
    if (_busy) return;
    final account = _client.auth.currentUser?.id;
    setState(() => _busy = true);
    try {
      final picture = row['has_photo'] == true
        ? await _privatePicture(row['id'] as String) : null;
      if (!mounted || account == null || _client.auth.currentUser?.id != account) return;
      final decision = await showDialog<bool>(context: context, builder: (dialog) => SwlBackofficeGate(
        scope: 'stadiums', requestMfa: false,
        child: AlertDialog(
        title: Text('${row['name']}'),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${row['municipality']} · ${row['address']}'),
          if (picture != null) Image.memory(picture, height: 180, fit: BoxFit.contain),
          if (row['has_photo'] == true && picture == null)
            const Text('Foto sin verificar. Actualiza antes de aprobar.'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Volver')),
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Mantener privado')),
          FilledButton(onPressed: row['has_photo'] == true && picture == null
              ? null : () => Navigator.pop(dialog, true), child: const Text('Aprobar')),
        ],
      )));
      if (!mounted || decision == null || _client.auth.currentUser?.id != account) return;
      await _client.rpc('swl_pf_backoffice_stadium_decision',
        params: {'p_stadium': row['id'], 'p_approved': decision}).timeout(const Duration(seconds: 12));
      if (mounted) setState(() => _queue = _load());
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se confirmó la revisión.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Revisión de estadios'), actions: [
      IconButton(onPressed: _busy ? null : () => setState(() => _queue = _load()),
        icon: const Icon(Icons.refresh), tooltip: 'Actualizar'),
    ]),
    body: FutureBuilder<List<dynamic>>(future: _queue, builder: (context, snapshot) {
      if (snapshot.hasError) return const Center(child: Text('Revisión no disponible. Verifica los permisos y MFA en el Backoffice web.'));
      final rows = snapshot.data;
      if (rows == null) return const SizedBox.shrink();
      if (rows.isEmpty) return const Center(child: Text('No hay estadios para revisar.'));
      return ListView(children: [
        for (final row in rows.whereType<Map>())
          ListTile(title: Text('${row['name']}'),
            subtitle: Text(row['approved'] == true ? 'Aprobado' : 'Privado'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _busy ? null : () => _review(row)),
      ]);
    }),
  );
}
