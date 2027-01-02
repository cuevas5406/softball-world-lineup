import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_agenda_date.dart';
import 'swl_push_notifications.dart';
import 'swl_push_consent.dart';

typedef SwlNoticeCall = Future<Map<String, dynamic>> Function(
  String action,
  Map<String, dynamic> data,
);

Future<Map<String, dynamic>> swlNoticeRpc(
  String action,
  Map<String, dynamic> data,
) async => Map<String, dynamic>.from(
  await Supabase.instance.client
          .rpc(
            'swl_v59_notifications',
            params: {'p_action': action, 'p_data': data},
          )
          .timeout(const Duration(seconds: 10))
      as Map,
);

class SwlNotificationCenter extends StatefulWidget {
  const SwlNotificationCenter({
    super.key,
    required this.onOpen,
    this.call = swlNoticeRpc,
    this.openSoundSettings,
  });
  final ValueChanged<Map<String, dynamic>> onOpen;
  final SwlNoticeCall call;
  final Future<bool> Function()? openSoundSettings;

  @override
  State<SwlNotificationCenter> createState() => _SwlNotificationCenterState();
}

class _SwlNotificationCenterState extends State<SwlNotificationCenter> {
  Map<String, dynamic>? _state;
  var _busy = false;
  var _failed = false;
  final _history = <String, Map<String, dynamic>>{};

  @override
  void initState() {
    super.initState();
    _run('read');
  }

  Future<void> _run(
    String action, [
    Map<String, dynamic> data = const {},
  ]) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final next = await widget.call(action, data);
      if (!mounted) return;
      setState(() {
        _state = next;
        if (!data.containsKey('before')) _history.clear();
        for (final row in (next['items'] as List).whereType<Map>()) {
          final id = row['id'] as String;
          // Reading consumes the notice in the personal inbox, not the audit log.
          if (row['read_at'] == null && row['invalidated_at'] == null) {
            _history[id] = Map<String, dynamic>.from(row);
          } else {
            _history.remove(id);
          }
        }
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _preference(String key, bool enabled) async {
    if (_busy) return;
    if (key != 'push' || !enabled) {
      await _run('preferences', {key: enabled});
      if (key == 'push' && !_failed && mounted) {
        await SwlPushNotifications.instance.unregisterCurrentDevice();
      }
      return;
    }
    // Store account consent only after Android has granted local permission.
    setState(() => _busy = true);
    final push = SwlPushNotifications.instance;
    SwlPushConsentResult outcome;
    try {
      outcome = await push.enableCurrentDevice();
    } catch (_) {
      outcome = SwlPushConsentResult.unavailable;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    await _run('read');
    if (!mounted || outcome == SwlPushConsentResult.registered) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(outcome == SwlPushConsentResult.denied
          ? 'Android no habilitó las notificaciones. El centro sigue disponible.'
          : 'No se confirmó el registro de notificaciones. Inténtalo de nuevo.'),
      action: outcome == SwlPushConsentResult.denied
          ? SnackBarAction(label: 'Ajustes', onPressed: () {
              push.openAndroidNoticeSettings();
            })
          : null,
    ));
  }

  Future<void> _openPreferences() => showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, refresh) {
        final preferences = _state?['preferences'] as Map? ?? const {};
        return ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Preferencias')),
            if (widget.openSoundSettings != null ||
                (!kIsWeb && defaultTargetPlatform == TargetPlatform.android))
              ListTile(
                leading: const Icon(Icons.volume_up_outlined),
                title: const Text('Sonido y vibración'),
                subtitle: const Text('Configurar en Android'),
                onTap: () async {
                  final opened = await (widget.openSoundSettings ??
                      SwlPushNotifications.instance.openAndroidNoticeSettings)();
                  if (!opened && mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Abre los ajustes de Android para configurar los avisos SWL.'),
                    ));
                  }
                },
              ),
            for (final (key, label) in const [
              ('reminders', 'Recordatorios de partidos'),
              ('teams', 'Equipos favoritos'),
              ('players', 'Peloteros favoritos'),
              ('games', 'Inicio y resultados'),
              ('push', 'Notificaciones push en Android'),
            ])
              SwitchListTile(
                title: Text(label),
                value: preferences[key] == true,
                onChanged: _busy ? null : (value) async {
                  final saved = _preference(key, value);
                  refresh(() {});
                  await saved;
                  if (sheet.mounted) refresh(() {});
                },
              ),
          ],
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final unread = _state?['unread'] as int? ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notificaciones'),
        actions: [
          IconButton(
            tooltip: 'Preferencias',
            onPressed: _state?['preferences'] is Map ? _openPreferences : null,
            icon: const Icon(Icons.settings_outlined),
          ),
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _busy ? null : () => _run('read'),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Marcar todas como leídas',
            onPressed: _busy || (_state?['unread'] as int? ?? 0) == 0
                ? null
                : () => _run('read_all'),
            icon: const Icon(Icons.done_all),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator.noSpinner(
          onRefresh: () => _run('read'),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(12),
            children: [
              if (_failed)
                const ListTile(
                  title: Text(
                    'No se pudo actualizar el centro de notificaciones.',
                  ),
                ),
              if (unread > 0)
                ListTile(
                  leading: const Icon(Icons.notifications_active, color: Colors.red),
                  title: Text(unread == 1 ? '1 aviso nuevo' : '$unread avisos nuevos'),
                ),
              if (_state != null && _history.isEmpty && unread == 0)
                const ListTile(title: Text('Aún no tienes notificaciones.')),
              if (_history.isNotEmpty) ...[
                const ListTile(title: Text('Avisos sin leer')),
                    for (final row in _history.values)
                      ListTile(
                        leading: Icon(
                          row['read_at'] == null && row['invalidated_at'] == null
                              ? Icons.notifications_active
                              : Icons.notifications_none,
                          color: row['read_at'] == null && row['invalidated_at'] == null ? Colors.amber : null,
                        ),
                        title: Text(row['title'] as String),
                        subtitle: Text(
                          [
                            if (row['body'] case final String body) body,
                            if (row['invalidated_at'] != null)
                              'Este aviso cambió después de emitirse.',
                            if (DateTime.tryParse('${row['created_at']}')
                                case final date?)
                              swlVenueDate(date),
                          ].join('\n'),
                        ),
                        trailing: row['read_at'] == null && row['invalidated_at'] == null
                            ? IconButton(
                                tooltip: 'Marcar como leída',
                                icon: const Icon(Icons.done),
                                onPressed: _busy
                                    ? null
                                    : () => _run('mark', {'id': row['id']}),
                              )
                            : null,
                        onTap: _busy
                            ? null
                            : () async {
                                if (row['read_at'] == null && row['invalidated_at'] == null)
                                  await _run('mark', {'id': row['id']});
                                if (mounted && !_failed) widget.onOpen(row);
                              },
                      ),
              ],
              if (unread > _history.length && _state?['next'] is String)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => _run('read', {'before': _state!['next']}),
                  child: const Text('Ver anteriores'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
