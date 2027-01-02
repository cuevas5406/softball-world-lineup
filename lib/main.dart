import 'swl_document_edge.dart';
import 'swl_identity_document.dart';
import 'swl_stadium_directory.dart';
import 'swl_ad_banner.dart' show SwlAdBanner, SwlSponsorCarousel;
import 'swl_share_message.dart';
import 'swl_agenda_date.dart';
import 'swl_double_jornada.dart';
import 'swl_scoreboard_game_status.dart';
import 'swl_collapsible_section.dart';
import 'swl_player_ranking.dart';
import 'swl_dominican_provinces.dart';
import 'swl_startup_gate.dart';
import 'swl_tab_pages.dart';
import 'swl_stats_profiles.dart';
import 'swl_game_detail_page.dart' show SwlGameDetailPage;
import 'swl_code_input.dart';
import 'swl_role_screens.dart';
import 'swl_push_notifications.dart';
import 'swl_push_consent.dart';
import 'swl_notification_center.dart';
import 'swl_player_positions.dart';
import 'swl_publication_settings.dart';
import 'swl_player_invitation.dart';
import 'swl_roster_export.dart';
import 'swl_roster_repository.dart';
import 'swl_team_settings.dart';
import 'swl_team_roles.dart';
import 'swl_team_lookup.dart';
import 'swl_live_lobby.dart';
import 'swl_lineup_draft.dart';
import 'swl_lineup_editor.dart';
import 'swl_lineup_templates.dart';
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

// URL y Claves de tu servidor Supabase
const String kSupabaseUrl = String.fromEnvironment('SUPABASE_URL');
const String kSupabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
const String kSwlBrandAsset = 'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png';
const String kLabUrl = 'https://wgeziptdoabyicufnrfk.supabase.co';
// Debe coincidir con AndroidManifest.xml y la allowlist de Supabase LAB.
const String kAuthRedirectUrl = 'com.softballworld.lineup://login-callback';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Fail closed: nunca permitir que una compilación de pruebas escriba en producción.
  if (kSupabaseUrl != kLabUrl || kSupabaseAnonKey.isEmpty) {
    runApp(const MaterialApp(home: Scaffold(body: Center(child: Padding(
      padding: EdgeInsets.all(24),
      child: Text('Configuración de LAB ausente o incorrecta. Esta versión no se conectará a producción.', textAlign: TextAlign.center),
    )))));
    return;
  }

  runApp(SoftballWorldApp(home: SwlStartupGate(
    initialize: () async {
      debugPrint('SWL_BOOT: restaurando sesión');
      await Supabase.initialize(url: kSupabaseUrl, publishableKey: kSupabaseAnonKey);
      debugPrint('SWL_BOOT: sesión disponible');
    },
    ready: const AuthTestGate(),
  )));
}

class SoftballWorldApp extends StatelessWidget {
  const SoftballWorldApp({super.key, this.home = const AuthTestGate()});

  final Widget home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Softball World Lineup',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF080D14),
        primaryColor: Colors.amber,
        colorScheme: const ColorScheme.dark(
          primary: Colors.amber,
          secondary: Colors.amber,
          secondaryContainer: Color(0xff5c4800),
          onSecondaryContainer: Color(0xffffe394),
          surface: Color(0xFF16202C),
        ),
      ),
      home: home,
    );
  }
}

// FASE 1 - PRUEBA AISLADA DE AUTENTICACIÓN.
// No otorga permisos ni consulta una tabla profiles inexistente.
class AuthTestGate extends StatefulWidget {
  const AuthTestGate({super.key});
  @override
  State<AuthTestGate> createState() => _AuthTestGateState();
}

class _AuthTestGateState extends State<AuthTestGate> {
  StreamSubscription<AuthState>? _subscription;
  Session? _session;
  bool _showLogin = false;
  bool _available = true;
  Future<Map<String, dynamic>?>? _profileLookup;
  String? _profileUserId;
  Future<List<Map<String, dynamic>>>? _authorizedTeamsLookup;
  String? _authorizedTeamsUserId;

  @override
  void initState() {
    super.initState();
    try {
      final auth = Supabase.instance.client.auth;
      _session = auth.currentSession;
      _prepareProfileLookup(_session);
      _subscription = auth.onAuthStateChange.listen((event) {
        if (!mounted) return;
        setState(() {
          _session = event.session;
          _prepareProfileLookup(_session);
        });
      }, onError: (Object error) {
        debugPrint('Error de escucha de sesión: $error');
      });
    } catch (error) {
      _available = false;
      debugPrint('Supabase no inicializado: $error');
    }
  }

  // Lectura únicamente. Nunca se asignan roles ni se insertan perfiles desde esta pantalla.
  void _prepareProfileLookup(Session? session, {bool force = false}) {
    final id = session?.user.id;
    if (id == null) {
      _profileUserId = null;
      _profileLookup = null;
      _authorizedTeamsLookup = null;
      _authorizedTeamsUserId = null;
      return;
    }
    if (force || _profileUserId != id || _profileLookup == null) {
      _profileUserId = id;
      _profileLookup = Supabase.instance.client
          .from('profiles')
          .select('id, full_name, email, player_id, role')
          .eq('id', id)
          .maybeSingle()
          .timeout(const Duration(seconds: 12));
    }
  }

  Future<List<Map<String, dynamic>>> _teamsForUser(String userId) {
    if (_authorizedTeamsUserId != userId || _authorizedTeamsLookup == null) {
      _authorizedTeamsUserId = userId;
      _authorizedTeamsLookup = swlAuthorizedTeams().timeout(const Duration(seconds: 12));
    }
    return _authorizedTeamsLookup!;
  }

  void _refreshProfile() {
    setState(() {
      _prepareProfileLookup(_session, force: true);
      _authorizedTeamsLookup = null;
      _authorizedTeamsUserId = null;
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_available) {
      return const Scaffold(body: Center(child: Padding(
        padding: EdgeInsets.all(24),
        child: Text('No se pudo iniciar Supabase. Comprueba la conexión y reinicia la aplicación.', textAlign: TextAlign.center),
      )));
    }
    final user = _session?.user;
    if (user != null) {
      return Scaffold(
       appBar: null,
        body: SafeArea(child: FutureBuilder<Map<String, dynamic>?>(
          future: _profileLookup,
          builder: (context, snapshot) {
            // V4.3: con sesion y perfil validos, entrar directamente al Hub.
            // El rol fan es visual; los permisos de escritura siguen en Supabase.
            if (snapshot.connectionState == ConnectionState.done &&
                !snapshot.hasError && snapshot.data != null) {
              final profile = snapshot.data!;
              final fullName = profile['full_name']?.toString().trim() ?? '';
              return FutureBuilder<List<Map<String, dynamic>>>(
                future: _teamsForUser(user.id),
                builder: (context, teamsSnapshot) {
                  if (teamsSnapshot.hasError) {
                    return Center(child: SingleChildScrollView(child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 48),
                        const SizedBox(height: 12),
                        const Text('No se pudieron verificar tus equipos autorizados.', textAlign: TextAlign.center),
                        const SizedBox(height: 10),
                        const SizedBox(height: 16),
                        ElevatedButton(onPressed: _refreshProfile, child: const Text('REINTENTAR')),
                      ]),
                    )));
                  }
                  if (!teamsSnapshot.hasData) {
                    return const Center(child: CircularProgressIndicator(color: Colors.amber));
                  }
                  final authorized = teamsSnapshot.data!;
                  return MainAppMasterHub(
                    userRole: authorized.isNotEmpty ? 'manager' : ((profile['role'] == 'player' || profile['role'] == 'manager') ? profile['role'].toString() : 'fan'),
                    userName: fullName.isNotEmpty ? fullName : 'Usuario',
                    teamName: authorized.isNotEmpty ? (authorized.first['name']?.toString() ?? 'Mi equipo') : 'Mi perfil',
                    teamProvince: authorized.isNotEmpty ? (authorized.first['province']?.toString() ?? '') : '',
                    authorizedTeams: authorized,
                  );
                },
              );
            }
            Widget message;
            if (snapshot.connectionState != ConnectionState.done) {
              message = const Column(mainAxisSize: MainAxisSize.min, children: [
                CircularProgressIndicator(color: Colors.amber),
                SizedBox(height: 18),
                Text('Consultando tu perfil en Supabase LAB...'),
              ]);
            } else if (snapshot.hasError) {
              message = Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.warning_amber, color: Colors.amber, size: 54),
                const SizedBox(height: 12),
                const Text('No se pudo consultar tu perfil.', textAlign: TextAlign.center),
                const SizedBox(height: 8),
                const Text('Revisa la conexión, los permisos SELECT de profiles y que el usuario esté autenticado.', textAlign: TextAlign.center),
                const SizedBox(height: 12),
              ]);
            } else if (snapshot.data == null) {
              message = const Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.person_off_outlined, color: Colors.amber, size: 54),
                SizedBox(height: 12),
                Text('Tu sesión está activa, pero aún no existe un perfil vinculado.', textAlign: TextAlign.center),
                SizedBox(height: 8),
                Text('No se ha creado un perfil ni asignado permisos automáticamente. La recuperación segura queda pendiente.', textAlign: TextAlign.center),
              ]);
            } else {
              message = const Text('No fue posible resolver el perfil. Intenta de nuevo.');
            }
            return Center(child: SingleChildScrollView(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                message,
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: _refreshProfile,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Volver a consultar perfil'),
                ),
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: () async {
                    try {
                      await SwlPushNotifications.instance.unregisterCurrentDevice();
                      await Supabase.instance.client.auth.signOut();
                    } catch (error) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('No se pudo cerrar sesión.')),
                      );
                    }
                  },
                  icon: const Icon(Icons.logout),
                  label: const Text('Cerrar sesión'),
                ),
              ]),
            )));
          },
        )),
      );
    }
    if (!_showLogin) {
      return SplashScreen(
        onContinue: () => setState(() => _showLogin = true),
        onWatch: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => const SwlLiveLobby(authorizedTeams: [], readOnly: true),
        )),
      );
    }
    return AuthLoginScreen(onClose: () => setState(() => _showLogin = false));
  }
}

// FASE 1: creación y lectura de equipos exclusivamente mediante Supabase LAB.
// No concede permisos por el rol solicitado durante el registro.
class SwlTeamLabPanel extends StatefulWidget {
  const SwlTeamLabPanel({super.key});

  @override
  State<SwlTeamLabPanel> createState() => _SwlTeamLabPanelState();
}

class _SwlTeamLabPanelState extends State<SwlTeamLabPanel> {
  final _nameController = TextEditingController();
  static const _municipalitiesEnabled = bool.fromEnvironment('SWL_TEAM_MUNICIPALITY_ENABLED');
  String? _province;
  String? _municipality;
  Future<List<String>>? _municipalities;

  Future<List<String>> _readMunicipalities(String province) async {
    final result = await Supabase.instance.client
        .rpc('swl_v59_team_municipalities', params: {'p_province': province})
        .timeout(const Duration(seconds: 10));
    return [for (final row in result as List) row['municipality'] as String];
  }

  void _selectProvince(String? province) {
    setState(() {
      _province = province;
      _municipality = null;
      _municipalities = _municipalitiesEnabled && province != null
          ? _readMunicipalities(province) : null;
    });
  }
  Future<List<Map<String, dynamic>>>? _teamsFuture;
  bool _creating = false;
  String? _notice;
  String? _createdTeamId;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _teamsFuture = Supabase.instance.client
          .from('teams')
          .select(_municipalitiesEnabled
              ? 'id, name, province, municipality, created_by'
              : 'id, name, province, created_by')
          .order('name');
    });
  }

  Future<void> _createTeam() async {
    if (_creating) return;
    final name = _nameController.text.trim();
    final province = _province;
    final municipality = _municipality;
    if (name.isEmpty || province == null) {
      setState(() => _notice = 'Completa el nombre y la provincia.');
      return;
    }
    if (_municipalitiesEnabled && municipality == null) {
      setState(() => _notice = 'Selecciona el municipio del equipo.');
      return;
    }
    final location = municipality == null ? province : '$province · $municipality';
    final auth = Supabase.instance.client.auth;
    if (auth.currentUser == null) {
      setState(() => _notice = 'Debes iniciar sesión para crear un equipo.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmar creación de equipo'),
        content: Text('¿Crear el equipo "$name" en $location en Supabase LAB? Esta operación guardará datos reales.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Crear equipo')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() { _creating = true; _notice = null; });
    try {
      // La RPC comprueba autorización y crea los registros que su lógica defina.
      // Nunca insertar directamente en teams o team_admins desde Flutter.
      final result = await Supabase.instance.client.rpc(
        _municipalitiesEnabled ? 'swl_v59_create_team_with_municipality' : 'swl_create_team',
        params: {
          'p_name': name,
          'p_province': province,
          if (_municipalitiesEnabled) 'p_municipality': municipality,
        },
      );
      if (result == null || result.toString().isEmpty) {
        throw StateError('La función no devolvió un identificador de equipo.');
      }
      if (!mounted) return;
      setState(() {
        _createdTeamId = result.toString();
        _notice = 'Equipo creado. Los permisos deportivos se verifican por separado.';
      });
      _reload();
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() => _notice = switch (e.code) {
        '42501' => 'Esta cuenta no tiene permiso para crear un equipo.',
        '22023' when e.message == 'SWL_TEAM_LOCATION_INVALID' =>
          'Selecciona un municipio válido para la provincia.',
        '23505' => 'Ya existe un equipo con estos datos.',
        _ => 'No se pudo crear el equipo. Inténtalo de nuevo.',
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _notice = 'No se pudo confirmar la creación. Consulta tus equipos antes de volver a intentarlo.');
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFF16202C),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Equipos', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.amber)),
            const SizedBox(height: 8),
            const Text('Los permisos de mánager se administran por separado.'),
            const SizedBox(height: 12),
            TextField(controller: _nameController, maxLength: 100, decoration: const InputDecoration(labelText: 'Nombre del equipo')),
            DropdownButtonFormField<String>(
              initialValue: _province,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Provincia'),
              items: [
                for (final province in swlDominicanProvinces)
                  DropdownMenuItem(value: province, child: Text(province)),
              ],
              onChanged: _creating ? null : _selectProvince,
            ),
            const SizedBox(height: 8),
            if (_municipalitiesEnabled && _province != null)
              FutureBuilder<List<String>>(
                key: ValueKey(_province),
                future: _municipalities,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return TextButton(
                      onPressed: _creating ? null : () => _selectProvince(_province),
                      child: const Text('Reintentar cargar municipios'),
                    );
                  }
                  if (!snapshot.hasData) return const LinearProgressIndicator();
                  final municipalities = snapshot.requireData;
                  if (municipalities.isEmpty) {
                    return const Text('No hay municipios disponibles para esta provincia.');
                  }
                  return DropdownButtonFormField<String>(
                    initialValue: _municipality,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Municipio'),
                    items: [
                      for (final name in municipalities)
                        DropdownMenuItem(value: name, child: Text(name)),
                    ],
                    onChanged: _creating ? null : (name) {
                      setState(() => _municipality = name);
                    },
                  );
                },
              ),
            FilledButton.icon(
              onPressed: _creating ? null : _createTeam,
              icon: _creating ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add_circle_outline),
              label: Text(_creating ? 'Creando equipo...' : 'Crear equipo'),
            ),
            if (_notice != null) ...[
              const SizedBox(height: 10),
              SelectableText(_notice!),
            ],
            const SizedBox(height: 16),
            const Divider(height: 28),
            Row(children: [
              const Expanded(child: Text('Equipos visibles', style: TextStyle(fontWeight: FontWeight.bold))),
              IconButton(onPressed: _reload, tooltip: 'Actualizar equipos', icon: const Icon(Icons.refresh)),
            ]),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _teamsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
                  return const Text('Consultando equipos…');
                }
                if (snapshot.hasError) {
                  return const Text('No se pudo consultar la lista de equipos.');
                }
                final teams = snapshot.data ?? <Map<String, dynamic>>[];
                if (teams.isEmpty) return const Text('No hay equipos visibles para esta sesión.');
                return Column(
                  children: teams.map((team) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${team['name'] ?? 'Sin nombre'}'),
                    subtitle: Text([
                      team['province'] ?? 'Provincia no indicada',
                      if (team['municipality'] case final String municipality) municipality,
                    ].join(' · ')),
                    trailing: team['id']?.toString() == _createdTeamId
                        ? const Icon(Icons.check_circle, color: Colors.amber)
                        : null,
                  )).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// FASE 1 — registro y fichaje independientes; toda escritura exige confirmación.
// Los permisos efectivos los determina Supabase, no el rol solicitado en Flutter.
// V4.2: los equipos visibles no implican permisos de administración.
Future<List<Map<String, dynamic>>> swlAuthorizedTeams() async {
  final client = Supabase.instance.client;
  if (client.auth.currentUser == null) return [];
  const pageSize = 100;
  const permissionBatchSize = 8;
  final allowed = <Map<String, dynamic>>[];
  String? lastId;
  while (true) {
    final page = await swlQueryTeams((columns) async {
      final query = client.from('teams').select(columns);
      return await (lastId == null ? query : query.gt('id', lastId))
          .order('id').limit(pageSize).timeout(const Duration(seconds: 12));
    });
    if (page.isEmpty) break;
    for (var start = 0; start < page.length; start += permissionBatchSize) {
      final batch = page.skip(start).take(permissionBatchSize);
      final checks = await Future.wait(batch.map((team) async {
        final allowed = await client.rpc('swl_can_manage_roster',
            params: {'p_team_id': team['id']}).timeout(const Duration(seconds: 8));
        return allowed == true ? team : null;
      }));
      allowed.addAll(checks.whereType<Map<String, dynamic>>());
    }
    lastId = page.last['id'].toString();
    if (page.length < pageSize) break;
  }
  allowed.sort((a, b) => a['name'].toString().compareTo(b['name'].toString()));
  return allowed;
}

class SwlPlayersLabPanel extends StatefulWidget {
  final bool registerMode;
  final String? initialTeamId;
  final ValueChanged<String>? onRegistered;
  const SwlPlayersLabPanel({super.key, required this.registerMode, this.initialTeamId, this.onRegistered});
  @override
  State<SwlPlayersLabPanel> createState() => _SwlPlayersLabPanelState();
}

class _SwlPlayersLabPanelState extends State<SwlPlayersLabPanel> {
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _jersey = TextEditingController();
  final _position = TextEditingController();
  final _secondaryPosition = TextEditingController();
  bool _publicationConsent = false;
  final _searchCode = TextEditingController();
  Map<String, dynamic>? _selectedPlayer;
  bool _searching = false;
  String? _teamId;
  bool _refuerzo = false;
  bool _busy = false;
  String? _notice;
  Future<List<Map<String, dynamic>>>? _teams;
  Future<List<Map<String, dynamic>>>? _roster;

  @override
  void initState() {
    super.initState();
    _teamId = widget.initialTeamId;
    // Reutilizar una sola consulta de permisos para selector y equipo inicial.
    _teams = swlAuthorizedTeams();
    _resolveTeam(_teams!);
  }

  Future<void> _resolveTeam(Future<List<Map<String, dynamic>>> teamsFuture) async {
    try {
      final teams = await teamsFuture;
      if (!mounted) return;
      final currentAllowed = teams.any((t) => t['id']?.toString() == _teamId);
      setState(() {
        if (!currentAllowed) _teamId = teams.length == 1 ? teams.first['id'].toString() : null;
      });
      _loadRoster();
    } catch (e) {
      if (mounted) setState(() => _notice = 'No se pudieron verificar los permisos. Vuelve a intentarlo.');
    }
  }

  void _loadRoster() {
    final id = _teamId;
    setState(() {
      _roster = id == null ? null : _fetchRoster(id);
    });
  }

  Future<List<Map<String, dynamic>>> _fetchRoster(String teamId) async {
    final data = await Supabase.instance.client.rpc(
      'swl_get_team_roster', params: {'p_team_id': teamId},
    );
    if (data is! List) throw StateError('El roster no devolvió una lista.');
    return data.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  // Consulta fresca al servidor antes de repetir una operación potencialmente aplicada.
  // Si el RPC no devuelve identificadores verificables, no se reintenta a ciegas.
  Future<bool> _alreadyInRoster(String teamId, String playerId) async {
    final roster = await _fetchRoster(teamId);
    if (roster.isNotEmpty && !roster.any((row) =>
        row.containsKey('player_id') || row.containsKey('id_player'))) {
      throw StateError('El roster no expone player_id; no es seguro repetir el fichaje automáticamente.');
    }
    return roster.any((row) =>
        (row['player_id'] ?? row['id_player'])?.toString().toLowerCase() == playerId.toLowerCase());
  }

  Future<bool> _confirm(String title, String description) async {
    return await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmar')),
        ],
      ),
    ) ?? false;
  }

  Future<void> _register({bool self = false}) async {
    if (_busy) return;
    final first = _first.text.trim();
    final last = _last.text.trim();
    if (first.isEmpty || last.isEmpty || first.length > 100 || last.length > 100) {
      setState(() => _notice = 'Nombre y apellido obligatorios (máximo 100 caracteres).');
      return;
    }
    final primary = swlPrimaryPositionForStorage(_position.text);
    final secondary = _secondaryPosition.text.trim().toUpperCase();
    final jersey = _jersey.text.trim();
    const photo = '';
    final publish = !self && _publicationConsent;
    final positionError = swlValidatePlayerPositions(primary, secondary);
    if (positionError != null) {
      setState(() => _notice = positionError);
      return;
    }
    final team = _teamId;
    if (team == null) {
      setState(() => _notice = 'Selecciona un equipo autorizado antes de registrar y fichar.');
      return;
    }
    if (self && !await _confirm('Registrar mi propia ficha',
        '¿Crear una ficha nueva para ti y vincularla a esta cuenta? Si ya tienes código SWL, pulsa Cancelar y usa Vincular mi ficha.')) return;
    if (!mounted || _busy || _teamId != team) return;
    setState(() { _busy = true; _notice = null; });
    final client = Supabase.instance.client;
    final account = client.auth.currentUser?.id;
    try {
      if (account == null) return;
      final permitted = await client.rpc(
        'swl_can_manage_roster', params: {'p_team_id': team});
      if (permitted != true) {
        if (mounted) setState(() => _notice = 'Esta cuenta no tiene permiso para registrar en ese equipo.');
        return;
      }
      if (!mounted || _teamId != team || client.auth.currentUser?.id != account) return;
      if (self) {
        final result = await client.rpc(
          'swl_v58_register_my_player',
          params: {
            'p_team': team, 'p_first': first, 'p_last': last,
            'p_jersey': jersey, 'p_primary': primary,
            'p_secondary': secondary, 'p_photo': photo,
          },
        );
        if (!mounted) return;
        final notice = 'Ficha vinculada a tu cuenta. Código: ${result['universal_id']}.';
        if (widget.onRegistered case final callback?) {
          callback(notice);
          return;
        }
        setState(() => _notice = notice);
        _loadRoster();
        return;
      }
      final preferences = SharedPreferencesAsync();
      final key = 'swl.registration.$account.$team';
      var requestId = await preferences.getString(key);
      if (requestId == null) {
        final random = Random.secure();
        final bytes = List.generate(16, (_) => random.nextInt(256));
        bytes[6] = (bytes[6] & 15) | 64;
        bytes[8] = (bytes[8] & 63) | 128;
        final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
        requestId = '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
            '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
        await preferences.setString(key, requestId);
      }
      if (!mounted || _teamId != team || client.auth.currentUser?.id != account) return;
      final result = await client.rpc(
        publish ? 'swl_pf_register_public_player' : 'swl_pf_register_and_sign',
        params: {
        'p_team_id': team,
        'p_request_id': requestId,
        'p_first_name': first,
        'p_last_name': last,
        'p_jersey_number': jersey,
        'p_primary_position': primary,
        'p_secondary_position': secondary,
        'p_photo_url': photo,
        if (publish) ...{
          'p_adult_verified': true,
          'p_consent_verified': true,
          'p_reference': swlPublicationReference(requestId),
        },
      });
      final code = result is Map ? result['universal_id'] : null;
      if (code is! String || code.isEmpty) throw StateError('Registro sin confirmar');
      // A stored token is safe to reuse even if a device fails to discard it.
      try {
        await preferences.remove(key);
      } catch (_) {
        // Keep the receipt so the same request can still be recovered.
      }
      if (!mounted || client.auth.currentUser?.id != account) return;
      final notice = 'Pelotero registrado y fichado. Código: $code.';
      setState(() => _notice = notice);
      if (widget.onRegistered case final callback?) {
        callback(notice);
        return;
      }
      _loadRoster();
    } on PostgrestException catch (error) {
      if (!mounted) return;
      setState(() => _notice = switch (error.code) {
        '42501' => 'Esta cuenta no tiene permiso para registrar en ese equipo.',
        'PGRST202' => 'El registro de peloteros aún no está disponible en este entorno.',
        '23505' => 'Ya existe un registro con esos datos o código. Revisa el roster.',
        '22023' when error.message == 'PF_REGISTRATION_REPLAY_MISMATCH' =>
          'Hay un registro anterior en este equipo. Vuelve a enviar los mismos datos para confirmarlo.',
        '22023' => 'Revisa el nombre, el apellido y las posiciones.',
        _ => 'No se pudo confirmar el registro. Reintenta con los mismos datos.',
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _notice = 'No se pudo confirmar el registro. Reintenta con los mismos datos.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }


  Future<void> _findPlayerByCode() async {
    if (_busy || _searching) return;
    final code = swlCode(_searchCode.text);
    setState(() { _selectedPlayer = null; _notice = null; });
    if (_teamId != null) _loadRoster();
    if (!RegExp(r'^SWL-[A-Z0-9]+$').hasMatch(code)) {
      setState(() => _notice = 'Escribe el código SWL del pelotero. Ejemplo: SWL-0002.');
      return;
    }
    setState(() => _searching = true);
    try {
      final data = await Supabase.instance.client.rpc(
        'swl_find_player', params: {'p_universal_id': code},
      );
      if (!mounted) return;
      final row = data is List ? (data.isEmpty ? null : data.first) : data;
      if (row is! Map) {
        setState(() => _notice = 'No se encontró un pelotero con ese código.');
        return;
      }
      final player = Map<String, dynamic>.from(row);
      final id = player['player_id'] ?? player['id'];
      if (id == null || !RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(id.toString())) {
        throw StateError('La búsqueda no devolvió un identificador válido.');
      }
      setState(() => _selectedPlayer = player);
    } catch (e) {
      if (mounted) setState(() => _notice = 'No se pudo buscar el pelotero. Inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _sign() async {
    if (_busy) return;
    final team = _teamId;
    final selected = _selectedPlayer;
    final player = (selected?['player_id'] ?? selected?['id'])?.toString() ?? '';
    if (team == null || selected == null || !RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(player)) {
      setState(() => _notice = 'Selecciona equipo y busca un pelotero por su código SWL.');
      return;
    }
    setState(() { _busy = true; _notice = null; });
    try {
      final permission = await Supabase.instance.client.rpc('swl_can_manage_roster', params: {'p_team_id': team});
      if (permission != true) throw StateError('No tienes autorización activa para fichar en ese equipo.');
      if (!mounted) return;
      if (!await _confirm('Confirmar fichaje',
          '¿Fichar a ${selected['first_name'] ?? ''} ${selected['last_name'] ?? ''} (${selected['universal_id'] ?? ''}) en el equipo seleccionado? '
          'Supabase verificará tus permisos. Refuerzo: ${_refuerzo ? "sí" : "no"}.')) return;
      if (!mounted) return;
      if (await _alreadyInRoster(team, player)) {
        if (mounted) setState(() => _notice = 'Este pelotero ya aparece en el roster. No se repitió el fichaje.');
        _loadRoster();
        return;
      }
      await Supabase.instance.client.rpc('swl_sign_player', params: {
        'p_team_id': team,
        'p_player_id': player,
        'p_is_refuerzo': _refuerzo,
      });
      if (!mounted) return;
      setState(() => _notice = 'Fichaje confirmado.');
      _loadRoster();
    } catch (e) {
      if (mounted) setState(() => _notice = 'No se pudo confirmar el fichaje. '
          'Comprueba el roster antes de reintentar.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _teamSelector() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _teams,
    builder: (context, snapshot) {
      if (snapshot.hasError) return const Text('No se pudieron verificar tus equipos autorizados.');
      if (!snapshot.hasData) return const Text("Consultando equipos autorizados…");
      final teams = snapshot.data!;
      if (teams.isEmpty) return const Text('No tienes equipos con autorización activa para fichar.');
      if (teams.length == 1) return Text('Equipo autorizado: ${teams.first['name']} (selección automática)');
      return DropdownButtonFormField<String>(
        value: teams.any((t) => t['id']?.toString() == _teamId) ? _teamId : null,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Elige el equipo que administras'),
        items: teams.map((t) => DropdownMenuItem<String>(
          value: t['id'].toString(),
          child: Text('${t['name']} — ${t['province'] ?? ''}', overflow: TextOverflow.ellipsis),
        )).toList(),
        onChanged: (id) {
          setState(() {
            _teamId = id;
            _selectedPlayer = null;
            _notice = null;
          });
          _loadRoster();
        },
      );
    },
  );

  @override
  void dispose() {
    for (final c in [_first, _last, _jersey, _position, _secondaryPosition, _searchCode]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _positionSelector(TextEditingController controller, String label) =>
      SwlPositionDropdown(
        label: label,
        selected: controller.text,
        allowDesignatedHitter: controller == _position,
        onChanged: _busy ? null : (value) => controller.text = value,
      );

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFF16202C),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.registerMode ? 'REGISTRAR NUEVO PELOTERO' : 'BUSCAR Y FICHAR PELOTERO',
              style: const TextStyle(color: Colors.amber, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (widget.registerMode) ...[
            const Text('Registra y ficha al pelotero en un equipo que administras. '
              'Las fichas deportivas elegibles son públicas por defecto. '
              'Los menores y las fichas sin autorización verificada quedan reservados.'),
            _teamSelector(),
            const SizedBox(height: 12),
            TextField(controller: _first, maxLength: 100, decoration: const InputDecoration(labelText: 'Nombre *')),
            TextField(controller: _last, maxLength: 100, decoration: const InputDecoration(labelText: 'Apellido *')),
            TextField(controller: _jersey, decoration: const InputDecoration(labelText: 'Número de camiseta (opcional)')),
            _positionSelector(_position, 'Posición principal (opcional)'),
            _positionSelector(_secondaryPosition, 'Posición secundaria (opcional)'),
            const Text('La fotografía se gestiona desde la ficha vinculada del Pelotero.'),
            CheckboxListTile(
              title: const Text('Verifiqué la mayoría de edad y la autorización de publicación'),
              subtitle: const Text('La ficha deportiva se publica automáticamente al registrar.'),
              value: _publicationConsent,
              onChanged: _busy ? null : (value) =>
                  setState(() => _publicationConsent = value ?? false),
            ),
            FilledButton.icon(onPressed: _busy ? null : () => _register(),
                icon: const Icon(Icons.person_add_alt_1), label: const Text('Registrar pelotero')),
            OutlinedButton(
              onPressed: _busy
                  ? null : () => _register(self: true),
              child: const Text('Registrar y vincular mi propia ficha'),
            ),
          ] else ...[
            const Text('Busca un pelotero registrado mediante su código SWL. Ejemplo: SWL-0002.'),
            _teamSelector(),
            TextField(
              controller: _searchCode,
              keyboardType: TextInputType.number,
              inputFormatters: const [SwlCodeInputFormatter(allowLegacyLetters: true)],
              onChanged: (_) => setState(() { _selectedPlayer = null; _notice = null; }),
              decoration: const InputDecoration(
                labelText: 'Código SWL del pelotero',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                prefixText: swlCodePrefix,
                hintText: '0002',
              ),
            ),
            OutlinedButton.icon(
              onPressed: (_busy || _searching) ? null : _findPlayerByCode,
              icon: const Icon(Icons.search),
              label: Text(_searching ? 'Buscando...' : 'Buscar pelotero'),
            ),
            if (_selectedPlayer != null) Card(child: ListTile(
              leading: const Icon(Icons.person, color: Colors.amber),
              title: Text('${_selectedPlayer!['first_name'] ?? ''} ${_selectedPlayer!['last_name'] ?? ''}'),
              subtitle: Text('${_selectedPlayer!['universal_id'] ?? ''} · #${_selectedPlayer!['jersey_number'] ?? ''} · ${_selectedPlayer!['primary_position'] ?? ''}'),
            )),
            CheckboxListTile(contentPadding: EdgeInsets.zero, title: const Text('Es refuerzo'),
                value: _refuerzo, onChanged: _busy ? null : (v) => setState(() => _refuerzo = v ?? false)),
            // La comprobación se limita al equipo seleccionado: un pelotero
            // puede estar fichado en otros equipos al mismo tiempo.
            if (_selectedPlayer != null && _teamId != null && _roster != null)
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _roster,
                builder: (context, snapshot) {
                  final selectedId = (_selectedPlayer!['player_id'] ??
                      _selectedPlayer!['id'])?.toString().toLowerCase();
                  final rosterReady = snapshot.hasData && selectedId != null;
                  final rosterHasIds = rosterReady && (snapshot.data!.isEmpty ||
                      snapshot.data!.every((row) =>
                          row.containsKey('player_id') || row.containsKey('id_player')));
                  final alreadySigned = rosterHasIds && snapshot.data!.any((row) =>
                      (row['player_id'] ?? row['id_player'])?.toString().toLowerCase() == selectedId);
                  if (snapshot.hasError || (rosterReady && !rosterHasIds)) {
                    return const Text(
                      'No se pudo verificar el roster de este equipo. '
                      'Por seguridad, el fichaje está deshabilitado hasta actualizar la consulta.',
                      style: TextStyle(color: Colors.amber),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (alreadySigned)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('Este pelotero ya está fichado en este equipo.',
                              style: TextStyle(color: Colors.amber)),
                        ),
                      FilledButton.icon(
                        onPressed: (_busy || _searching || !rosterHasIds || alreadySigned)
                            ? null : _sign,
                        icon: Icon(alreadySigned ? Icons.check_circle : Icons.group_add),
                        label: Text(alreadySigned ? 'Ya está fichado en este equipo' : 'Confirmar fichaje'),
                      ),
                    ],
                  );
                },
              )
            else
              FilledButton.icon(
                onPressed: null,
                icon: const Icon(Icons.group_add),
                label: const Text('Confirmar fichaje'),
              ),
          ],
          if (_notice != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12),
              child: SelectableText(_notice!)),
          if (!widget.registerMode && _roster != null) FutureBuilder<List<Map<String, dynamic>>>(
            future: _roster,
            builder: (context, snapshot) {
              if (snapshot.hasError) return const Text('No se pudo consultar el roster.');
              if (!snapshot.hasData) return const Text("Consultando roster…");
              if (snapshot.data!.isEmpty) return const Text('Este equipo no tiene peloteros visibles.');
              return Column(children: snapshot.data!.map((p) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${p['first_name'] ?? ''} ${p['last_name'] ?? ''}'),
                subtitle: SelectableText('#${p['jersey_number'] ?? ''} · ${p['primary_position'] ?? ''}\n${p['universal_id'] ?? ''}'),
                trailing: p['is_refuerzo'] == true ? const Icon(Icons.star, color: Colors.amber) : null,
              )).toList());
            },
          ),
        ]),
      ),
    );
  }
}

// =========================================================================
// 1. APERTURA (SPLASH CON LOGO RECORTADO TRANSPARENTE)
// =========================================================================
class SplashScreen extends StatelessWidget {
  final VoidCallback onContinue;
  final VoidCallback? onWatch;
  const SplashScreen({super.key, required this.onContinue, this.onWatch});


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: Image.network(
              "https://images.unsplash.com/photo-1540747913346-19e32dc3e97e?auto=format&fit=crop&w=1200&q=80",
              fit: BoxFit.cover,
              errorBuilder: (ctx, err, stack) => Container(color: const Color(0xFF0B1118)),
            ),
          ),
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black.withAlpha(245), Colors.black.withAlpha(120)],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Center(
                    child: Container(
                      decoration: BoxDecoration(
                        boxShadow: [
                          BoxShadow(color: Colors.amber.withAlpha(150), blurRadius: 45, spreadRadius: 2),
                        ],
                      ),
                      child: Image.asset(
                        kSwlBrandAsset,
                        height: 220,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text("SOFTBALL WORLD LINEUP", style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: 2), textAlign: TextAlign.center),
                  const SizedBox(height: 4),
                  const Text("La Plataforma Oficial del Sóftbol", style: TextStyle(color: Colors.amberAccent, fontSize: 13, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.amber, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                      icon: const Icon(Icons.arrow_forward, color: Colors.black),
                      label: const Text("ENTRAR AL TERRENO", style: TextStyle(color: Colors.black, fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 1)),
                      onPressed: onContinue,
                    ),
                  ),
                  if (onWatch != null)
                    TextButton(onPressed: onWatch, child: const Text('VER PARTIDO POR PIN')),
                  const SizedBox(height: 10),
                  const Text("República Dominicana · Internacional", style: TextStyle(color: Colors.white38, fontSize: 10)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =========================================================================
// 2. INICIO DE SESIÓN CON REGISTRO COMPLETO DEL EQUIPO
// =========================================================================
class AuthLoginScreen extends StatefulWidget {
  const AuthLoginScreen({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  State<AuthLoginScreen> createState() => _AuthLoginScreenState();
}

class _AuthLoginScreenState extends State<AuthLoginScreen> {

  void _showProviderPending(String provider) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$provider todavía no está configurado. Usa correo electrónico.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF080D14),
      appBar: AppBar(title: const Text('Softball World Lineup'),
          backgroundColor: const Color(0xFF0F1722)),
      body: SafeArea(child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Column(children: [
          Image.asset(kSwlBrandAsset, height: 76, fit: BoxFit.contain),
          FullTeamRegistrationSheet(onClose: widget.onClose),
          const SizedBox(height: 12),
          const Text('Otras opciones (pendientes de configurar)',
              style: TextStyle(color: Colors.white54, fontSize: 12)),
          const SizedBox(height: 8),
          _btn(Icons.g_mobiledata, Colors.redAccent, 'Continuar con Google',
              () => _showProviderPending('Google')),
          const SizedBox(height: 8),
          _btn(Icons.apple, Colors.white, 'Continuar con Apple',
              () => _showProviderPending('Apple')),
        ]),
      )),
    );
  }

  Widget _btn(IconData ic, Color col, String txt, VoidCallback tap) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF16202C),
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 14),
        minimumSize: const Size(double.infinity, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: const BorderSide(color: Colors.white12),
      ),
      onPressed: tap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(ic, color: col, size: 24),
          const SizedBox(width: 10),
          Text(txt, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
    );
  }
}

// Registro e inicio de sesión con correo electrónico.
// La creación del perfil y del equipo queda pendiente de una estructura
// profiles/relaciones confirmada; nunca se asignan permisos desde el cliente.
class FullTeamRegistrationSheet extends StatefulWidget {
  const FullTeamRegistrationSheet({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  State<FullTeamRegistrationSheet> createState() => _FullTeamRegistrationSheetState();
}

class _FullTeamRegistrationSheetState extends State<FullTeamRegistrationSheet> {
  bool isRegistering = false;
  bool isSubmitting = false;
  bool obscurePassword = true;
  String? feedbackMessage;
  bool feedbackIsError = false;
  String selectedRole = "fan";

  final nameCtrl = TextEditingController();
  final emailCtrl = TextEditingController();
  final passwordCtrl = TextEditingController();

  @override
  void dispose() {
    nameCtrl.dispose();
    emailCtrl.dispose();
    passwordCtrl.dispose();
    super.dispose();
  }

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      feedbackMessage = message;
      feedbackIsError = error;
    });
  }

  Future<void> _submit() async {
    final email = emailCtrl.text.trim();
    final password = passwordCtrl.text;

    if (email.isEmpty || !email.contains('@')) {
      _showMessage('Escribe un correo electrónico válido.', error: true);
      return;
    }
    if (password.length < 6) {
      _showMessage('La contraseña debe tener al menos 6 caracteres.', error: true);
      return;
    }
    if (isRegistering && nameCtrl.text.trim().isEmpty) {
      _showMessage('Escribe tu nombre completo.', error: true);
      return;
    }

    setState(() {
      isSubmitting = true;
      feedbackMessage = null;
    });
    try {
      final auth = Supabase.instance.client.auth;
      if (isRegistering) {
        final response = await auth.signUp(
          email: email,
          password: password,
          emailRedirectTo: kAuthRedirectUrl,
          data: {
            'full_name': nameCtrl.text.trim(),
            // Es una solicitud de rol, NO un permiso autorizado.
            'requested_role': selectedRole,
          },
        );

        if (!mounted) return;
        if (response.session == null) {
          _showMessage('Cuenta creada. Confirma el correo desde este teléfono para regresar a la aplicación. Si el enlace no abre la aplicación, vuelve a SWL después de confirmar el correo.');
        } else {
          _showMessage('Cuenta creada y autenticada. El perfil de la aplicación aún debe configurarse.');
        }
      } else {
        await auth.signInWithPassword(email: email, password: password);
        if (!mounted) return;
        // AuthTestGate ya escucha onAuthStateChange y sustituye el formulario
        // por la verificación de perfil. NO hacer Navigator.pop(): este
        // formulario forma parte de la ruta raíz y cerrarla deja pantalla negra.
        // Si el evento tarda en llegar, el gate sincroniza la sesión al volver
        // a construir el árbol por el propio listener de autenticación.
      }
    } on AuthException catch (e) {
      _showMessage(switch (e.code) {
        'invalid_credentials' => 'Revisa el correo y la contraseña.',
        'email_not_confirmed' => 'Confirma tu correo para iniciar sesión.',
        'weak_password' => 'Elige una contraseña más segura.',
        'over_request_rate_limit' || 'over_email_send_rate_limit' =>
          'Espera un momento antes de volver a intentarlo.',
        _ => 'No se pudo completar el acceso. Inténtalo de nuevo.',
      }, error: true);
    } on PostgrestException {
      _showMessage('No se pudieron consultar los datos de la cuenta.', error: true);
    } catch (e) {
      _showMessage('No se pudo completar la operación. Comprueba tu conexión e inténtalo de nuevo.', error: true);
      debugPrint('Error de autenticación: $e');
    } finally {
      if (mounted) setState(() => isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.only(
          left: 22,
          right: 22,
          top: 22,
          bottom: MediaQuery.of(context).viewInsets.bottom + 22,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (feedbackMessage != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: feedbackIsError ? const Color(0xFF5A2020) : const Color(0xFF203C31),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(feedbackMessage!, style: const TextStyle(color: Colors.white)),
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      isRegistering ? 'CREAR TU CUENTA' : 'INICIAR SESIÓN',
                      style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.w900, fontSize: 15),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white60),
                    onPressed: isSubmitting ? null : widget.onClose,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (isRegistering) ...[
                _field(nameCtrl, 'Tu nombre completo', textCapitalization: TextCapitalization.words),
                const SizedBox(height: 10),
              ],
              _field(emailCtrl, 'Correo electrónico', keyboardType: TextInputType.emailAddress),
              const SizedBox(height: 10),
              TextField(
                controller: passwordCtrl,
                obscureText: obscurePassword,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                decoration: InputDecoration(
                  labelText: 'Contraseña (mínimo 6 caracteres)',
                  labelStyle: const TextStyle(color: Colors.white70),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => obscurePassword = !obscurePassword),
                    icon: Icon(obscurePassword ? Icons.visibility : Icons.visibility_off, color: Colors.white60),
                  ),
                ),
              ),
              if (isRegistering) ...[
                const SizedBox(height: 16),
                const Text('¿CÓMO PARTICIPARÁS?', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  value: selectedRole,
                  dropdownColor: const Color(0xFF162131),
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Tipo de cuenta', labelStyle: TextStyle(color: Colors.white70)),
                  items: const [
                    DropdownMenuItem(value: 'fan', child: Text('Fanático')),
                    DropdownMenuItem(value: 'player', child: Text('Pelotero')),
                    DropdownMenuItem(value: 'manager', child: Text('Mánager')),
                  ],
                  onChanged: isSubmitting ? null : (value) { if (value != null) setState(() => selectedRole = value); },
                ),
                const SizedBox(height: 10),
                const Text('Elegir Mánager no concede acceso a otros equipos. La administración requiere autorización del equipo.',
                    style: TextStyle(color: Colors.white70, fontSize: 12)),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.amber,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: isSubmitting ? null : _submit,
                  child: isSubmitting
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                      : Text(
                          isRegistering ? 'CREAR CUENTA' : 'INICIAR SESIÓN',
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: isSubmitting ? null : () => setState(() => isRegistering = !isRegistering),
                  child: Text(
                    isRegistering ? '¿Ya tienes cuenta? Inicia sesión' : '¿No tienes cuenta? Regístrate',
                    style: const TextStyle(color: Colors.amber),
                  ),
                ),
              ),
              if (!isRegistering)
                Center(
                  child: TextButton(
                    onPressed: isSubmitting ? null : () async {
                      final email = emailCtrl.text.trim();
                      if (email.isEmpty || !email.contains('@')) {
                        _showMessage('Escribe tu correo para enviarte el enlace de recuperación.', error: true);
                        return;
                      }
                      try {
                        await Supabase.instance.client.auth.resetPasswordForEmail(email);
                        _showMessage('Si el correo está registrado, recibirás instrucciones para recuperar tu contraseña.');
                      } on AuthException catch (e) {
                        _showMessage(e.message, error: true);
                      } catch (e) {
                        _showMessage('No se pudo enviar la solicitud. Inténtalo más tarde.', error: true);
                      }
                    },
                    child: const Text('Olvidé mi contraseña', style: TextStyle(color: Colors.white70)),
                  ),
                ),
              const SizedBox(height: 8),
              const Text(
                'El equipo y los permisos se vincularán después de configurar y verificar tu perfil.',
                style: TextStyle(color: Colors.white38, fontSize: 10),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70),
      ),
    );
  }
}

// =========================================================================
// 3. HUB PRINCIPAL DE LA APLICACIÓN
// =========================================================================
class MainAppMasterHub extends StatefulWidget {
  final String userRole;
  final String userName;
  final String teamName;
  final String teamProvince;
  final List<Map<String, dynamic>> authorizedTeams;

  const MainAppMasterHub({
    super.key,
    required this.userRole,
    required this.userName,
    required this.teamName,
    required this.teamProvince,
    this.authorizedTeams = const [],
  });

  @override
  State<MainAppMasterHub> createState() => _MainAppMasterHubState();
}

class _MainAppMasterHubState extends State<MainAppMasterHub> {
  StreamSubscription<dynamic>? _pushSubscription;
  int _currentIndex = 0;
  Map<String, dynamic>? _activeTeam;
  late List<Map<String, dynamic>> _authorizedTeams;
  String? _chosenRole;
  String? _rolePreferenceKey;
  bool _restoringRole = true;
  int _roleSelectionRevision = 0;

  Future<void> _restoreRole() async {
    final revision = _roleSelectionRevision;
    try {
      final key = _rolePreferenceKey;
      final saved = key == null ? null : (await SharedPreferences.getInstance().timeout(const Duration(seconds: 5))).getString(key);
      if (!mounted || revision != _roleSelectionRevision) return;
      setState(() {
        // La experiencia elegida no concede permisos de administración.
        if (const ['manager', 'player', 'fan'].contains(saved)) {
          _chosenRole = saved;
        }
        _restoringRole = false;
      });
    } catch (_) {
      if (mounted && revision == _roleSelectionRevision) {
        setState(() => _restoringRole = false);
      }
    }
  }

  Future<void> _selectExperience(String role) async {
    if (!mounted || !const ['manager', 'player', 'fan'].contains(role)) return;
    _roleSelectionRevision++;
    setState(() { _chosenRole = role; _restoringRole = false; });
    final key = _rolePreferenceKey;
    if (key == null) return;
    try {
      final preferences = await SharedPreferences.getInstance();
      if (!await preferences.setString(key, role)) {
        throw StateError('No se pudo guardar la preferencia');
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo guardar el rol seleccionado.')),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _authorizedTeams = List<Map<String, dynamic>>.from(widget.authorizedTeams);
    if (_authorizedTeams.isNotEmpty) _activeTeam = _authorizedTeams.first;
    final accountId = Supabase.instance.client.auth.currentUser?.id;
    _rolePreferenceKey = accountId == null ? null : 'swl.last_role.$accountId';
    unawaited(_restoreRole());
    _pushSubscription = SwlPushNotifications.instance.messages.listen((_) {
      if (mounted) unawaited(_refreshNotices());
    });
    _trayOpenSubscription = SwlPushNotifications.instance.trayOpens.listen((_) {
      if (mounted) unawaited(_openNotices());
    });
    _pushOpenSubscription = SwlPushNotifications.instance.opens.listen((message) {
      if (mounted && message.data['screen'] == 'notifications') unawaited(_openNotices());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      unawaited(_refreshNotices());
      final push = SwlPushNotifications.instance;
      try {
        await push.initialize().timeout(const Duration(seconds: 10));
        final initial = await push.initialMessage().timeout(const Duration(seconds: 5));
        final fromTray = await push.takeTrayOpen();
        if (mounted && (fromTray || initial?.data['screen'] == 'notifications')) {
          await _openNotices();
        }
        if (!mounted) return;
        final consent = await push.offerInitialConsent(() async {
          if (!mounted) return null;
          return showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (dialog) => AlertDialog(
              title: const Text('Activa las notificaciones'),
              content: const Text(
                'Recibe avisos de partidos, retos, cancelaciones y resultados. '
                'Puedes cambiar esta opción desde la campana de SWL.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog, false),
                  child: const Text('Ahora no'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialog, true),
                  child: const Text('Activar'),
                ),
              ],
            ),
          );
        });
        if (!mounted) return;
        if (consent == null) {
          unawaited(push.registerCurrentDevice());
        } else if (consent == SwlPushConsentResult.denied ||
            consent == SwlPushConsentResult.pending) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(consent == SwlPushConsentResult.denied
                ? 'El permiso de Android no está activo. Puedes habilitarlo en Ajustes.'
                : 'El registro de notificaciones aún no se confirmó. Revisa la campana.'),
            action: consent == SwlPushConsentResult.denied
                ? SnackBarAction(label: 'Ajustes', onPressed: () {
                    unawaited(push.openAndroidNoticeSettings());
                  })
                : null,
          ));
        }
      } catch (_) {
        debugPrint('SWL_BOOT: notificaciones no disponibles');
      }
    });
  }

  int _unreadNotices = 0;
  Timer? _noticeTimer;
  StreamSubscription<dynamic>? _pushOpenSubscription;
  StreamSubscription<void>? _trayOpenSubscription;
  bool _noticesOpen = false;

  Future<void> _refreshNotices() async {
    try {
      final data = await swlNoticeRpc('count', const {});
      if (mounted) setState(() => _unreadNotices = data['unread'] as int? ?? 0);
    } catch (_) {
      // El Hub permanece disponible sin la RPC de notificaciones.
    } finally {
      if (mounted) {
        _noticeTimer?.cancel();
        _noticeTimer = Timer(const Duration(seconds: 30), _refreshNotices);
      }
    }
  }

  Widget _noticeButton() => IconButton(
    tooltip: 'Notificaciones',
    icon: Badge(backgroundColor: Colors.red, textColor: Colors.white,
      isLabelVisible: _unreadNotices > 0,
      label: Text(_unreadNotices > 99 ? '99+' : '$_unreadNotices'),
      child: const Icon(Icons.notifications_none)),
    onPressed: _openNotices,
  );

  Future<void> _openNotices() async {
    if (_noticesOpen) return;
    _noticesOpen = true;
    try {
      await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) =>
        SwlNotificationCenter(onOpen: _openNoticeTarget)));
    } finally {
      _noticesOpen = false;
      if (mounted) unawaited(_refreshNotices());
    }
  }

  void _openNoticeTarget(Map<String, dynamic> row) {
    if (row['game_id'] case final String game) {
      if (_authorizedTeams.isNotEmpty && {'ADVANCE','CANCEL_REQUEST'}.contains(row['kind'])) {
        _openGameLobby(gameId: game);
        return;
      }
      Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) =>
        swlFanGameFromNotice(game)));
    } else if (row['challenge_id'] != null && _authorizedTeams.isNotEmpty) {
      Navigator.of(context).pop();
      setState(() => _currentIndex = 2);
      unawaited(_selectExperience('manager'));
    }
  }

  @override
  void dispose() {
    _pushSubscription?.cancel();
    _pushOpenSubscription?.cancel();
    _trayOpenSubscription?.cancel();
    _noticeTimer?.cancel();
    super.dispose();
  }

  void _changeActiveTeam(Map<String, dynamic> team) {
    if (!_authorizedTeams.any((t) => t['id']?.toString() == team['id']?.toString())) return;
    setState(() => _activeTeam = team);
  }

  void _applyAuthorizedTeams(List<Map<String, dynamic>> teams) {
    if (!mounted) return;
    final previousId = _activeTeam?['id']?.toString();
    final valid = teams.where((team) => team['id']?.toString() == previousId);
    setState(() {
      _authorizedTeams = List<Map<String, dynamic>>.from(teams);
      _activeTeam = valid.isNotEmpty ? valid.first :
          (teams.length == 1 ? teams.first : null);
    });
  }

  String get _experience => _chosenRole ?? (_authorizedTeams.isNotEmpty
      ? 'manager' : switch (widget.userRole) {
          'manager' || 'super_admin' => 'manager',
          'player' => 'player',
          _ => 'fan',
        });

  Future<void> _openTeamRoles() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SwlTeamRoles(
        teamId: _activeTeam?['id']?.toString(),
        teamName: _activeTeam?['name']?.toString(),
      ),
    ));
    if (!mounted) return;
    try {
      _applyAuthorizedTeams(await swlAuthorizedTeams());
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudieron actualizar los equipos autorizados.')),
      );
    }
  }

  Widget _experienceMenu() => PopupMenuButton<String>(
    icon: const Icon(Icons.manage_accounts, color: Colors.amber),
    tooltip: 'Cambiar experiencia',
    initialValue: _experience,
    onSelected: (role) {
      if (role == 'team_roles') {
        _openTeamRoles();
      } else {
        unawaited(_selectExperience(role));
      }
    },
    itemBuilder: (_) => const [
      PopupMenuItem(value: 'manager', child: Text('Mánager')),
      PopupMenuItem(value: 'player', child: Text('Pelotero')),
      PopupMenuItem(value: 'fan', child: Text('Fanático')),
      PopupMenuItem(value: 'team_roles', child: Text('Administración de equipos')),
    ],
  );

  String? pendingJoinPin;
  String? scheduledOpponent;
  String? scheduledHomeId;
  int lobbyRequest = 0;

  void _openGameLobby({String? pin, String? opponent, String? opponentId, String? homeId, String? gameId}) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SwlLiveLobby(
        authorizedTeams: _authorizedTeams,
        initialOpponent: opponent,
        initialOpponentId: opponentId,
        initialJoinPin: pin,
        openGameId: gameId,
        preferredHomeId: homeId ?? _activeTeam?['id']?.toString(),
      ),
    ));
  }

  void _activateMatch(String opponent, String homeId, String opponentId) =>
      _openGameLobby(opponent: opponent, homeId: homeId, opponentId: opponentId);

  Future<void> _logout() async {
    try {
      await SwlPushNotifications.instance.unregisterCurrentDevice();
      await Supabase.instance.client.auth.signOut();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo cerrar la sesión.')),
      );
    }
  }

  Widget _inviteUser() => IconButton(
    icon: const Icon(Icons.person_add_alt_1),
    tooltip: 'Invitar a SWL',
    onPressed: () => swlShareMessage(
      context,
      subject: 'Invitación a Softball World Lineup',
      message: 'Te invito a Softball World Lineup. Crea tu cuenta para seguir los partidos y perfiles deportivos en SWL.',
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_restoringRole) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final experience = _experience;
    if (experience != 'manager') {
      return Scaffold(
        backgroundColor: const Color(0xFF080D14),
        appBar: AppBar(
          title: Text(experience == 'player' ? 'Pelotero' : 'Fanático'),
          actions: [
            const SwlNationalRankingAction(),
            _inviteUser(),
            _experienceMenu(),
            _noticeButton(),
            IconButton(icon: const Icon(Icons.logout, color: Colors.redAccent),
              tooltip: 'Cerrar sesión', onPressed: _logout),
          ],
        ),
        body: experience == 'player' ? const SwlPlayerScreen() : const SwlFanScreen(),
      );
    }
    final activeName = _activeTeam?['name']?.toString() ?? widget.teamName;
    final activeProvince = _activeTeam?['province']?.toString() ?? widget.teamProvince;
    final List<Widget> screens = [
      MasterHomeTab(
        onPlayNowTap: () => _openGameLobby(),
        onGameJoined: (pin) => _openGameLobby(pin: pin),
      ),
      MasterScoreboardTab(
        teamId: _activeTeam?['id']?.toString(),
        authorizedTeams: _authorizedTeams,
      ),
      MasterScheduleTab(
        myTeamName: activeName,
        teamId: _activeTeam?['id']?.toString(),
        onActivateMatch: _activateMatch,
        onOpenLinkedGame: (pin) => _openGameLobby(pin: pin),
      ),
      MasterTeamTab(
        userRole: widget.userRole,
        userName: widget.userName,
        teamName: activeName,
        teamProvince: activeProvince,
        authorizedTeams: _authorizedTeams,
        activeTeam: _activeTeam,
        onTeamChanged: _changeActiveTeam,
        onAuthorizedTeamsChanged: _applyAuthorizedTeams,
      ),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFF080D14),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F1722),
        elevation: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: Colors.amber, borderRadius: BorderRadius.circular(4)),
              child: const Text('MÁNAGER', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 9)),
            ),
            const SizedBox(width: 8),
            Expanded(child: _authorizedTeams.length > 1
              ? DropdownButtonHideUnderline(child: DropdownButton<String>(
                  value: _activeTeam?['id']?.toString(),
                  isExpanded: true,
                  dropdownColor: const Color(0xFF16202C),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                  items: _authorizedTeams.map((team) => DropdownMenuItem<String>(
                    value: team['id']?.toString(),
                    child: Text('${team['name']} · ${team['province'] ?? ''}', overflow: TextOverflow.ellipsis),
                  )).toList(),
                  onChanged: (id) {
                    for (final team in _authorizedTeams) {
                      if (team['id']?.toString() == id) { _changeActiveTeam(team); break; }
                    }
                  },
                ))
              : Text(_activeTeam != null ? '$activeName · $activeProvince' : widget.userName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white))),
          ],
        ),
        actions: [
          const SwlNationalRankingAction(),
          _inviteUser(),
          _experienceMenu(),
          _noticeButton(),
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.redAccent, size: 20),
            tooltip: "Cerrar Sesión",
            onPressed: _logout,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(children: [
        Expanded(child: SwlTabPages(
          index: _currentIndex,
          count: screens.length,
          buildPage: (_, index) => SwlSectionVisibility(
            visible: index == _currentIndex, child: screens[index],
          ),
          onChanged: (index) => setState(() => _currentIndex = index),
        )),
        SwlAdBanner(
          key: const ValueKey('manager-fixed-ad'),
          readOnly: true,
          publicCampaigns: true,
          scopes: {'team': {
            if (_activeTeam?['id']?.toString() case final String id when id.isNotEmpty) id,
          }},
        ),
      ]),
      bottomNavigationBar: NavigationBar(
        backgroundColor: const Color(0xFF0F1722),
        indicatorColor: Colors.amber,
        selectedIndex: _currentIndex,
        onDestinationSelected: (i) => setState(() => _currentIndex = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home, color: Colors.black), label: "Inicio"),
          NavigationDestination(icon: Icon(Icons.sports_baseball_outlined), selectedIcon: Icon(Icons.sports_baseball, color: Colors.black), label: "Pizarra"),
          NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month, color: Colors.black), label: "Agenda"),
          NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups, color: Colors.black), label: "Mi Equipo"),
        ],
      ),
    );
  }
}

// =========================================================================
// PESTAÑA 1: INICIO (PATROCINADORES CON CLIC DIRECTO A WHATSAPP/WEB)
// =========================================================================
class MasterHomeTab extends StatefulWidget {
  final VoidCallback onPlayNowTap;
  final Function(String) onGameJoined;
  const MasterHomeTab({super.key, required this.onPlayNowTap, required this.onGameJoined});

  @override
  State<MasterHomeTab> createState() => _MasterHomeTabState();
}

class _MasterHomeTabState extends State<MasterHomeTab> {
  // DIÁLOGO PARA GENERAR PIN O ENLAZAR CON PIN (Punto 3)
  void _openPlayDialog() {
    final pinCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16202C),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(20),
        height: 280,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("⚾ SALTAR AL TERRENO", style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),

            // Crear nuevo con PIN aleatorio real
            ListTile(
              tileColor: const Color(0xFF0F172A),
              leading: const Icon(Icons.add_circle, color: Colors.amber),
              title: const Text("Crear Partido Nuevo (Generar PIN Dinámico)", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
              subtitle: const Text("Abre la creación real del partido", style: TextStyle(color: Colors.white54, fontSize: 10)),
              onTap: () {
                Navigator.pop(ctx);
                // Nunca anunciar un PIN sin crear realmente el partido.
                widget.onPlayNowTap();
              },
            ),

            const SizedBox(height: 8),

            // Unirse con PIN escrito
            ListTile(
              tileColor: const Color(0xFF0F172A),
              leading: const Icon(Icons.key, color: Colors.amber),
              title: const Text("Unirse con PIN de Juego (Teléfono 2)", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
              subtitle: const Text("Escribe el PIN que generó el otro celular para enlazarse", style: TextStyle(color: Colors.white54, fontSize: 10)),
              onTap: () {
                Navigator.pop(ctx);
                showDialog(
                  context: context,
                  builder: (dCtx) => AlertDialog(
                    backgroundColor: const Color(0xFF16202C),
                    title: const Text("Ingresar PIN de Juego", style: TextStyle(color: Colors.amber, fontSize: 15)),
                    content: TextField(
                      controller: pinCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: const [SwlCodeInputFormatter(maxDigits: 6)],
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 2),
                      decoration: const InputDecoration(
                        labelText: 'PIN del partido (6 números)',
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                        prefixText: swlCodePrefix,
                      ),
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text("CANCELAR")),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.amber),
                        onPressed: () {
                          if (pinCtrl.text.isNotEmpty) {
                            Navigator.pop(dCtx);
                            widget.onGameJoined(swlCode(pinCtrl.text));
                          }
                        },
                        child: const Text("ENLAZAR", style: TextStyle(color: Colors.black)),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        children: [
          const SizedBox(height: 10),
          const SwlSponsorCarousel(),

          const SizedBox(height: 16),

          // BOTÓN ¡A JUGAR AHORA!
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: InkWell(
              onTap: _openPlayDialog,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFF59E0B), Color(0xFFD97706)]),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [BoxShadow(color: Colors.amber.withAlpha(90), blurRadius: 15, offset: const Offset(0, 6))],
                ),
                child: Row(
                  children: const [
                    Icon(Icons.sports_baseball, color: Colors.black, size: 34),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text("¡A JUGAR AHORA!", style: TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 19)),
                          Text("Crear partido con PIN o enlazar dos teléfonos", style: TextStyle(color: Colors.black87, fontSize: 10, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                    Icon(Icons.arrow_forward_ios, color: Colors.black, size: 18),
                  ],
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: SwlPlayerRanking(),
          ),
        ],
      ),
    );
  }



}

// =========================================================================
// PESTAÑA 2: PARTIDOS DE MI EQUIPO (SIN FORMULARIO DE CREACIÓN)
// =========================================================================
class MasterScoreboardTab extends StatefulWidget {
  final String? teamId;
  final List<Map<String, dynamic>> authorizedTeams;
  const MasterScoreboardTab({super.key, required this.teamId,
    required this.authorizedTeams});

  @override
  State<MasterScoreboardTab> createState() => _MasterScoreboardTabState();
}

class _MasterScoreboardTabState extends State<MasterScoreboardTab> {
  late Future<List<Map<String, dynamic>>> _games;
  RealtimeChannel? _cancellations;
  Set<Object?> _pendingCancellationIds = {};

  @override
  void initState() {
    super.initState();
    _reload();
    _watchCancellations();
  }

  @override
  void didUpdateWidget(covariant MasterScoreboardTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.teamId != widget.teamId) {
      _pendingCancellationIds = {};
      _reload();
      _watchCancellations();
    }
  }

  void _reload() {
    final id = widget.teamId;
    _games = id == null ? Future.value(<Map<String, dynamic>>[]) :
        _fetchGames(id);
  }

  void _watchCancellations() {
    final client = Supabase.instance.client;
    if (_cancellations case final channel?) unawaited(client.removeChannel(channel));
    _cancellations = null;
    final team = widget.teamId;
    if (team == null) return;
    final channel = client.channel('swl-team-cancellations-$team-${identityHashCode(this)}');
    for (final side in ['home', 'away']) {
      channel.onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'swl_live_games',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq, column: '${side}_team_id', value: team,
        ),
        callback: (payload) {
          if (!mounted || widget.teamId != team) return;
          final row = payload.newRecord;
          if (row['swl_cancel_requested_by'] != null ||
              _pendingCancellationIds.contains(row['id']) ||
              row['status'] == 'CANCELLED') _refresh();
        },
      );
    }
    _cancellations = channel.subscribe();
  }

  @override
  void dispose() {
    if (_cancellations case final channel?) {
      unawaited(Supabase.instance.client.removeChannel(channel));
    }
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _fetchGames(String id) async {
    const columns = 'id,game_pin,home_team_id,away_team_id,status,inning,is_top,'
        'home_runs,away_runs,created_at,home_manager_id,away_manager_id';
    final client = Supabase.instance.client;
    Future<List<Map<String, dynamic>>> read(String projection) async {
      const pageSize = 60;
      final rows = <Map<String, dynamic>>[];
      for (var offset = 0;; offset += pageSize) {
        final page = await client.from('swl_live_games')
            .select(projection)
            .or('home_team_id.eq.$id,away_team_id.eq.$id')
            .order('created_at', ascending: false).order('id')
            .range(offset, offset + pageSize - 1)
            .timeout(const Duration(seconds: 15));
        rows.addAll(page);
        if (page.length < pageSize) return rows;
      }
    }
    final games = await (() async {
      try {
        return await read('$columns,swl_cancel_requested_by');
      } on PostgrestException catch (error) {
        if (error.code != '42703' && error.code != 'PGRST204') rethrow;
        return read(columns);
      }
    })();
    if (games.isEmpty) return games;
    final gameIds = [for (final game in games) game['id']];
    final teamIds = {
      for (final game in games)
        for (final side in ['home', 'away'])
          if (game['${side}_team_id'] case final String team) team,
    }.toList();
    final challenges = <Map<String, dynamic>>[];
    for (var first = 0; first < gameIds.length; first += 60) {
      challenges.addAll(await client.from('swl_v56_challenges')
          .select('id,game_id,scheduled_at')
          .inFilter('status', ['ACCEPTED', 'CANCELLED', 'CANCELED'])
          .inFilter('game_id', gameIds.skip(first).take(60).toList())
          .order('scheduled_at', ascending: false, nullsFirst: false)
          .order('id').timeout(const Duration(seconds: 12)));
    }
    final teams = <Map<String, dynamic>>[];
    for (var first = 0; first < teamIds.length; first += 60) {
      teams.addAll(await client.from('teams').select('id,name')
          .inFilter('id', teamIds.skip(first).take(60).toList())
          .timeout(const Duration(seconds: 12)));
    }
    final dates = <Object?, Object?>{};
    for (final row in challenges) {
      dates.putIfAbsent(row['game_id'], () => row['scheduled_at']);
    }
    final names = {for (final team in teams) team['id']: team['name']};
    return [
      for (final game in games) {
        ...game,
        'scheduled_at': dates[game['id']],
        'home_name': names[game['home_team_id']],
        'away_name': names[game['away_team_id']],
      },
    ];
  }

  void _refresh() => setState(_reload);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF080D14),
    appBar: AppBar(title: const Text('⚾ PARTIDOS DE MI EQUIPO'),
      actions: [IconButton(onPressed: _refresh,
        tooltip: 'Actualizar partidos', icon: const Icon(Icons.refresh))]),
    body: widget.teamId == null
      ? const Center(child: Padding(padding: EdgeInsets.all(24),
          child: Text('No tienes un equipo autorizado seleccionado.',
            textAlign: TextAlign.center)))
      : FutureBuilder<List<Map<String, dynamic>>>(
          key: ValueKey(widget.teamId),
          future: _games,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
              return const Center(child: Text('Consultando partidos…'));
            }
            if (snapshot.hasError) {
              return Center(child: Column(mainAxisSize: MainAxisSize.min,
                children: [const Text('No se pudieron cargar los partidos.'),
                  TextButton(onPressed: _refresh, child: const Text('REINTENTAR'))]));
            }
            final games = snapshot.data ?? [];
            _pendingCancellationIds = {
              for (final game in games)
                if (game['swl_cancel_requested_by'] != null) game['id'],
            };
            final manager = Supabase.instance.client.auth.currentUser?.id;
            if (games.isEmpty) {
              return const Center(child: Padding(padding: EdgeInsets.all(24),
                child: Text('Tu equipo todavía no tiene partidos registrados. '
                  'Para crear uno, ve a Inicio → ¡A JUGAR AHORA!',
                  textAlign: TextAlign.center)));
            }
            final groups = <SwlScoreboardGameStatus, List<Map<String, dynamic>>>{};
            for (final game in games) {
              final status = SwlScoreboardGameStatus.fromValue(game['status']);
              (groups[status] ??= []).add(game);
            }
            Widget gameCard(Map<String, dynamic> game) {
              final status = SwlScoreboardGameStatus.fromValue(game['status']);
              final pin = game['game_pin']?.toString() ?? '';
              final requester = game['swl_cancel_requested_by'];
              final needsResponse = manager != null && requester != null &&
                  requester != manager &&
                  (manager == game['home_manager_id'] || manager == game['away_manager_id']) &&
                  (status == SwlScoreboardGameStatus.scheduled ||
                   status == SwlScoreboardGameStatus.active);
              return Card(color: const Color(0xFF172334),
                child: ListTile(
                  leading: const Icon(Icons.sports_baseball, color: Colors.amber),
                  title: Text('${game['away_name'] ?? 'Visitante'} vs ${game['home_name'] ?? 'Local'}'),
                  isThreeLine: true,
                  subtitle: Text([
                    if (pin.isNotEmpty) pin.startsWith('SWL-') ? pin : 'SWL-$pin',
                    swlGameDateLabel(game),
                    if (needsResponse)
                      'Solicitud de cancelación pendiente · Toca para responder'
                    else status.label,
                    if (status == SwlScoreboardGameStatus.active)
                      'Entrada ${game['inning'] ?? 1}',
                    if (game['away_runs'] is num && game['home_runs'] is num)
                      '${game['away_runs']}–${game['home_runs']}',
                  ].join(' · ')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: pin.isEmpty ? null : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => SwlLiveLobby(
                      authorizedTeams: widget.authorizedTeams,
                      openGameId: game['id']?.toString(),
                      preferredHomeId: widget.teamId,
                    ))).then((_) { if (mounted) _refresh(); }),
                ));
            }
            return RefreshIndicator.noSpinner(onRefresh: () async {
              _refresh();
              try {
                await _games;
              } catch (_) {
                // The list displays the read error and the retry action.
              }
            }, child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (groups[SwlScoreboardGameStatus.active] case final active?) ...[
                  const ListTile(title: Text('Partidos en vivo')),
                  ...(active..sort(swlCompareRecentGames)).map(gameCard),
                ],
                for (final status in SwlScoreboardGameStatus.values.skip(1))
                  if (groups[status] case final rows?)
                    SwlCollapsibleSection(
                      title: status.section,
                      storageId: 'pizarra-${widget.teamId}-${status.name}',
                      children: (rows..sort(status.compareGames)).map(gameCard).toList(),
                    ),
              ],
            ));
          },
        ),
  );
}

// =========================================================================
// PESTAÑA 3: AGENDA & RETOS (CONECTADA CON EQUIPOS REALES DE SUPABASE)
// =========================================================================
class MasterScheduleTab extends StatefulWidget {
  final String myTeamName;
  final String? teamId;
  final void Function(String opponent, String homeId, String opponentId) onActivateMatch;
  final ValueChanged<String> onOpenLinkedGame;

  const MasterScheduleTab({
    super.key,
    required this.myTeamName,
    required this.teamId,
    required this.onActivateMatch,
    required this.onOpenLinkedGame,
  });

  @override
  State<MasterScheduleTab> createState() => _MasterScheduleTabState();
}

class _MasterScheduleTabState extends State<MasterScheduleTab> {
  final List<Map<String, String>> matches = [];

  final _client = Supabase.instance.client;
  List<Map<String, dynamic>> _inbox = [];
  List<Map<String, dynamic>> _doubleFirstRows = [];
  List<Map<String, dynamic>> _directGames = [];
  Map<String, Map<String, dynamic>> _agendaTeams = {};
  bool _loadingAgenda = false;
  bool _agendaRefreshPending = false;
  bool _changingChallenge = false;
  bool _agendaAvailable = true;
  Set<String>? _observedIncoming;
  String? _agendaError;
  int _agendaRequest = 0;
  Timer? _agendaTimer;

  @override
  void initState() {
    super.initState();
    _refreshAgenda();
    _agendaTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      _refreshAgenda(); // Reintentar también cuando LAB se habilite posteriormente.
    });
  }

  @override
  void didUpdateWidget(covariant MasterScheduleTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.teamId != widget.teamId) {
      // Los borradores pertenecen al equipo que los creó: no mostrarlos al cambiar.
      matches.clear();
      _loadingAgenda = false;
      _agendaRefreshPending = false;
      _inbox = [];
      _directGames = [];
      _agendaTeams = {};
      _observedIncoming = null;
      _agendaAvailable = true;
      _agendaError = null;
      _agendaRequest++; // Invalidar respuestas del equipo anterior.
      _refreshAgenda();
    }
  }

  @override
  void dispose() {
    _agendaTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshAgenda() async {
    final team = widget.teamId;
    if (team == null) return;
    if (_loadingAgenda) {
      _agendaRefreshPending = true;
      return;
    }
    final request = ++_agendaRequest;
    setState(() { _loadingAgenda = true; _agendaError = null; });
    try {
      final allFirstRows = <Map<String, dynamic>>[];
      Future<List<Map<String, dynamic>>> readChallenges() async {
        final rows = <Map<String, dynamic>>[];
        const pageSize = 60;
        for (var offset = 0;; offset += pageSize) {
          final page = await _client.from('swl_v56_challenges').select()
              .or('home_team_id.eq.$team,away_team_id.eq.$team')
              .order('scheduled_at', nullsFirst: false).order('id')
              .range(offset, offset + pageSize - 1).timeout(const Duration(seconds: 12));
          var archived = const <String>{};
          if (page.isNotEmpty) {
            try {
              final hidden = await _client.rpc('swl_pf_archived_agenda_ids', params: {
                'p_team': team,
                'p_ids': [for (final row in page) row['id']],
              }).timeout(const Duration(seconds: 5));
              if (hidden is List) archived = hidden.whereType<String>().toSet();
            } on PostgrestException catch (error) {
              if (error.code != 'PGRST202' && error.code != '42883') rethrow;
            }
          }
          allFirstRows.addAll(page.where((row) => row['swl_double_number'] == 1));
          rows.addAll(page.where((row) => !archived.contains(row['id'])));
          if (page.length < pageSize) break;
        }
        return rows;
      }

      Future<List<Map<String, dynamic>>> readGames() async {
        final games = <Map<String, dynamic>>[];
        for (var offset = 0;; offset += 60) {
          final page = await _client.from('swl_live_games')
              .select('id,game_pin,status,home_team_id,away_team_id,created_at,home_runs,away_runs')
              .or('home_team_id.eq.$team,away_team_id.eq.$team')
              .order('created_at', ascending: false).order('id')
              .range(offset, offset + 59).timeout(const Duration(seconds: 12));
          games.addAll(page);
          if (page.length < 60) break;
        }
        return games;
      }

      final snapshots = await Future.wait([readChallenges(), readGames()]);
      final rows = snapshots.first;
      final games = snapshots.last;
      final linkedIds = {for (final row in rows) if (row['game_id'] != null) row['game_id'].toString()};
      final directGames = games.where((game) => !linkedIds.contains(game['id'])).toList();
      final linkedGames = {
        for (final game in games)
          if (linkedIds.contains(game['id'])) game['id'].toString(): game,
      };
      final firstGameIds = {for (final row in allFirstRows) if (row['game_id'] is String) row['game_id'] as String};
      final gameStatuses = {for (final game in games) game['id'].toString(): game['status']};
      final missing = {...linkedIds.where((id) => !linkedGames.containsKey(id)),
        ...firstGameIds.where((id) => !gameStatuses.containsKey(id))}.toList();
      for (var i = 0; i < missing.length; i += 60) {
        final linked = await _client.from('swl_live_games').select('id,status,created_at,game_pin,home_runs,away_runs')
            .inFilter('id', missing.skip(i).take(60).toList())
            .timeout(const Duration(seconds: 12));
        for (final game in linked) {
          linkedGames[game['id'].toString()] = game;
          gameStatuses[game['id'].toString()] = game['status'];
        }
      }
      final ids = {
        for (final row in [...rows, ...directGames])
          for (final key in ['home_team_id', 'away_team_id'])
            if (row[key] != null) row[key].toString(),
      };
      final teams = ids.isEmpty ? <Map<String, dynamic>>[] :
          await swlQueryTeams((columns) async =>
            await _client.from('teams').select(columns).inFilter('id', ids.toList())
              .timeout(const Duration(seconds: 12)));
      if (!mounted || request != _agendaRequest || widget.teamId != team) return;
      final incoming = {
        for (final row in rows)
          if (row['away_team_id'] == team && row['status'] == 'SENT') row['id'].toString(),
      };
      final previous = _observedIncoming;
      _observedIncoming = incoming;
      if (previous != null && incoming.difference(previous).isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Recibiste un reto. Puedes responder desde Agenda.')),
        );
      }
      setState(() {
        _agendaAvailable = true;
        _doubleFirstRows = [for (final row in allFirstRows)
          {...row, 'linked_game_status': gameStatuses[row['game_id']?.toString()]}];
        _directGames = directGames..sort(swlCompareRecentGames);
        _inbox = [
          for (final row in rows)
            {...row,
              if (linkedGames[row['game_id']?.toString()] case final game?)
                ...{
                  'linked_game_status': game['status'], 'created_at': game['created_at'],
                  'game_pin': game['game_pin'], 'home_runs': game['home_runs'], 'away_runs': game['away_runs'],
                },
            },
        ];
        _agendaTeams = {for (final item in teams) item['id'].toString(): item};
      });
    } on PostgrestException catch (error) {
      if (!mounted || request != _agendaRequest || widget.teamId != team) return;
      setState(() {
        _agendaAvailable = error.code != 'PGRST205' && error.code != '42P01';
        _agendaError = _agendaAvailable ? 'No se pudo leer la Agenda compartida.' :
            'Agenda compartida pendiente de habilitación en LAB.';
      });
    } catch (_) {
      if (mounted && request == _agendaRequest && widget.teamId == team) {
        setState(() => _agendaError = 'No se pudo leer la Agenda compartida.');
      }
    } finally {
      if (mounted && request == _agendaRequest) {
        setState(() => _loadingAgenda = false);
        if (_agendaRefreshPending) {
          _agendaRefreshPending = false;
          await _refreshAgenda();
        }
      }
    }
  }

  Future<void> _removeUnsentDraft(Map<String, String> draft) async {
    final teamId = widget.teamId;
    final account = _client.auth.currentUser?.id;
    if (_changingChallenge || teamId == null || account == null || draft['homeId'] != teamId) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('¿Eliminar borrador?'),
        content: const Text('Este borrador todavía no se envió ni está registrado en la Agenda compartida.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Eliminar borrador')),
        ],
      ),
    );
    if (confirmed != true || !mounted || _changingChallenge || widget.teamId != teamId ||
        _client.auth.currentUser?.id != account || !matches.contains(draft)) return;
    setState(() => matches.remove(draft));
  }

  Future<void> _sendChallenge(Map<String, String> draft) async {
    if (_changingChallenge || widget.teamId != draft['homeId']) return;
    final teamAtStart = widget.teamId;
    setState(() => _changingChallenge = true);
    try {
      final stadiumId = draft['stadiumId'];
      if (swlDoubleAgendaEnabled && draft['awayId'] != null) {
        final result = await _client.rpc('swl_v59_send_double_challenge',
          params: swlDoubleChallengeParams(draft)).timeout(const Duration(seconds: 12));
        if (!swlDoubleResponseComplete(result)) {
          throw StateError('La doble jornada no devolvió ambos retos.');
        }
      } else {
        await _client.rpc(stadiumId == null
            ? 'swl_v56_send_challenge' : 'swl_pf_send_challenge_at_stadium', params: {
          'p_home_team_id': draft['homeId'],
          'p_away_team_id': draft['awayId'],
          'p_external_team_name': draft['awayId'] == null ? draft['away'] : null,
          'p_scheduled_at': draft['scheduledAt'],
          if (stadiumId == null) 'p_stadium': draft['play'] else 'p_stadium_id': stadiumId,
        }).timeout(const Duration(seconds: 12));
      }
      if (!mounted || widget.teamId != teamAtStart) return;
      setState(() => matches.remove(draft));
      await _refreshAgenda();
    } catch (error) {
      if (mounted && widget.teamId == teamAtStart) _showAgendaActionError(error);
      if (mounted && widget.teamId == teamAtStart) await _refreshAgenda();
    } finally {
      if (mounted) setState(() => _changingChallenge = false);
    }
  }

  void _showAgendaActionError(Object error) {
    if (!mounted) return;
    final message = error is SwlDoubleFirstPending ? swlDoubleFirstPendingMessage : error is PostgrestException
        ? (error.code == 'PGRST202' ? 'La Agenda compartida aún no está habilitada en LAB.' : error.message)
        : 'No se confirmó la operación. Actualiza la Agenda antes de reintentar.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _changeChallenge(Map<String, dynamic> challenge, String action) async {
    if (_changingChallenge) return;
    if (action == 'CANCEL' && challenge['status'] == 'ACCEPTED') {
      if (challenge['game_id'] == null) await _jointChallengeCancellation(challenge);
      return;
    }
    final team = widget.teamId;
    final account = _client.auth.currentUser?.id;
    if (team == null || account == null) return;
    setState(() => _changingChallenge = true);
    if (action == 'CANCEL') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Cancelar encuentro'),
          content: const Text('¿Confirmas que deseas cancelar este encuentro?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Volver')),
            FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Confirmar cancelación')),
          ],
        ),
      );
      if (!mounted) return;
      if (confirmed != true || widget.teamId != team || _client.auth.currentUser?.id != account) {
        setState(() => _changingChallenge = false);
        return;
      }
    }
    // A successful PREPARE creates the game server-side. If fetching its PIN
    // fails, never resend PREPARE automatically: refresh the challenge instead.
    var preparedOnServer = false;
    try {
      if (action == 'OPEN' || action == 'PREPARE') {
        await swlAssertDoubleChallengeReady(_client, challenge);
        if (!mounted || widget.teamId != team || _client.auth.currentUser?.id != account) return;
      }
      final result = action == 'OPEN' ? challenge :
          await _client.rpc('swl_v56_act_challenge', params: {
            'p_id': challenge['id'], 'p_action': action,
          }).timeout(const Duration(seconds: 12));
      if (!mounted || widget.teamId != team || _client.auth.currentUser?.id != account) return;
      final row = result is List ? (result.length == 1 ? result.first : null) : result;
      if (row is! Map) throw StateError('Respuesta de Agenda incompleta.');
      final gameId = row['game_id']?.toString();
      preparedOnServer = action == 'PREPARE' && gameId != null && gameId.isNotEmpty;
      if (action == 'OPEN' || action == 'PREPARE') {
        if (gameId == null || gameId.isEmpty) {
          throw StateError('El reto aún no tiene un partido vinculado.');
        }
        final game = await _client.from('swl_live_games').select('game_pin')
            .eq('id', gameId).single().timeout(const Duration(seconds: 12));
        if (!mounted || widget.teamId != team || _client.auth.currentUser?.id != account) return;
        final pin = game['game_pin']?.toString().trim();
        if (pin == null || pin.isEmpty) {
          throw StateError('El partido vinculado todavía no tiene un PIN disponible.');
        }
        widget.onOpenLinkedGame(pin);
      }
      if (mounted && widget.teamId == team && _client.auth.currentUser?.id == account) await _refreshAgenda();
    } catch (error) {
      if (mounted && widget.teamId == team && _client.auth.currentUser?.id == account) {
        if (preparedOnServer) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(
            'El partido se preparó, pero no se pudo abrir. Actualiza la Agenda y usa ABRIR PARTIDO; no lo prepares otra vez.',
          )));
          await _refreshAgenda();
        } else {
          _showAgendaActionError(error);
          // A timed-out RPC may have committed. Reload server state before
          // allowing a manager to decide whether to repeat the action.
          await _refreshAgenda();
        }
      }
    } finally {
      if (mounted) setState(() => _changingChallenge = false);
    }
  }

  Future<void> _prepareExternalLineup(Map<String, dynamic> challenge) async {
    final team = widget.teamId;
    final account = _client.auth.currentUser?.id;
    if (team == null || account == null || _changingChallenge) return;
    setState(() => _changingChallenge = true);
    try {
      final players = await SwlRosterRepository(_client).activePlayers(team);
      final roster = {for (final player in players) player.playerId: player};
      final args = <String, dynamic>{'p_team': team, 'p_challenge': challenge['id']};
      final data = await _client.rpc('swl_pf_external_lineup', params: args)
          .timeout(const Duration(seconds: 12));
      if (!mounted || widget.teamId != team || _client.auth.currentUser?.id != account) return;
      final draft = data is Map
        ? SwlLineupDraft.fromLocalJson(Map<String, dynamic>.from(data), roster.keys.toSet())
        : SwlLineupDraft([], {});
      final saved = await showSwlLineupEditor(
        context, teamName: widget.myTeamName, roster: roster, draft: draft,
        templates: swlLineupTemplates(_client, team, null),
      );
      if (!mounted || widget.teamId != team || _client.auth.currentUser?.id != account || saved != true) return;
      await _client.rpc('swl_pf_external_lineup', params: {...args, 'p_draft': draft.toLocalJson()})
          .timeout(const Duration(seconds: 12));
      if (mounted && widget.teamId == team) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Alineación guardada para este encuentro.')));
    } catch (error) {
      if (mounted && widget.teamId == team) _showAgendaActionError(error);
    } finally {
      if (mounted) setState(() => _changingChallenge = false);
    }
  }

  Future<void> _externalInvite(Map<String, dynamic> challenge) async {
    final team = widget.teamId;
    final account = _client.auth.currentUser?.id;
    if (team == null || account == null || _changingChallenge) return;
    setState(() => _changingChallenge = true);
    try {
      final data = await _client.rpc('swl_pf_external_challenge', params: {
        'p_action': 'invite', 'p_team': team, 'p_challenge': challenge['id'],
      }).timeout(const Duration(seconds: 12));
      if (!mounted || widget.teamId != team || _client.auth.currentUser?.id != account || data is! Map) return;
      final code = data['code'] as String;
      final rival = data['rival'] as String?;
      final action = await showDialog<String>(context: context, builder: (dialog) => AlertDialog(
        title: const Text('Invitar rival externo'),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          SelectableText(code),
          if (rival != null) Text('Solicitud de $rival'),
          const Text('El equipo invitado debe solicitar la incorporación y luego aceptar el reto.'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cerrar')),
          TextButton(onPressed: () => Navigator.pop(dialog, 'share'), child: const Text('Compartir')),
          if (rival != null) ...[
            TextButton(onPressed: () => Navigator.pop(dialog, 'reject'), child: const Text('Rechazar')),
            FilledButton(onPressed: () => Navigator.pop(dialog, 'approve'), child: const Text('Aprobar rival')),
          ],
        ],
      ));
      if (!mounted || widget.teamId != team || _client.auth.currentUser?.id != account) return;
      if (action == 'share') {
        final when = DateTime.tryParse('${challenge['scheduled_at']}');
        final stadium = challenge['stadium']?.toString().trim();
        final message = [
          'Te invita ${widget.myTeamName}.',
          if (when != null) swlAgendaDate(when),
          if (stadium != null && stadium.isNotEmpty) 'Estadio: $stadium.',
          'Código: $code.',
          'En Agenda, elige «Usar código de rival» y solicita la incorporación. '
              'Tras la aprobación del organizador, acepta el reto.',
        ].join('\n');
        await swlShareMessage(context, subject: 'Invitación a un partido SWL', message: message);
      } else if (action != null) {
        await _client.rpc('swl_pf_external_challenge', params: {
          'p_action': action, 'p_team': team, 'p_challenge': challenge['id'],
          'p_code': code,
        }).timeout(const Duration(seconds: 12));
        if (mounted && widget.teamId == team && _client.auth.currentUser?.id == account) await _refreshAgenda();
      }
    } catch (error) {
      if (mounted && widget.teamId == team && _client.auth.currentUser?.id == account) _showAgendaActionError(error);
    } finally {
      if (mounted) setState(() => _changingChallenge = false);
    }
  }

  Future<void> _requestExternalMatch() async {
    final team = widget.teamId;
    final account = _client.auth.currentUser?.id;
    if (team == null || account == null || _changingChallenge) return;
    var code = '';
    final confirmed = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: const Text('Usar código de rival'),
      content: TextField(onChanged: (value) => code = value.trim().toUpperCase(),
        maxLength: 36, textCapitalization: TextCapitalization.characters,
        decoration: const InputDecoration(labelText: 'Código SWL')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Volver')),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Solicitar')),
      ],
    ));
    if (!mounted || widget.teamId != team || _client.auth.currentUser?.id != account || confirmed != true || _changingChallenge) return;
    if (!RegExp(r'^SWL-(?:[0-9]{6}|[A-F0-9]{32})$').hasMatch(code)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Revisa el código SWL.')));
      return;
    }
    setState(() => _changingChallenge = true);
    try {
      final response = await _client.rpc('swl_pf_external_challenge', params: {
        'p_action': 'request', 'p_team': team, 'p_code': code,
      }).timeout(const Duration(seconds: 12));
      if (mounted && widget.teamId == team && _client.auth.currentUser?.id == account) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(response is Map && response['submitted'] == true
            ? 'Solicitud enviada. Espera la aprobación del organizador.'
            : 'No se pudo enviar la solicitud. Revisa el código o inténtalo más tarde.')));
    } catch (error) {
      if (mounted && widget.teamId == team && _client.auth.currentUser?.id == account) _showAgendaActionError(error);
    } finally {
      if (mounted) setState(() => _changingChallenge = false);
    }
  }

  Future<void> _jointChallengeCancellation(Map<String, dynamic> challenge) async {
    final team = widget.teamId;
    final account = _client.auth.currentUser?.id;
    if (team == null || account == null || _changingChallenge ||
        challenge['status'] != 'ACCEPTED' || challenge['game_id'] != null) return;
    bool current() => mounted && widget.teamId == team &&
        _client.auth.currentUser?.id == account;
    setState(() => _changingChallenge = true);
    try {
      final args = <String, dynamic>{
        'p_challenge': challenge['id'], 'p_team': team,
      };
      final pending = await _client.rpc('swl_pf_challenge_cancel',
        params: {...args, 'p_action': 'read'}).timeout(const Duration(seconds: 12));
      if (!current()) return;
      if (pending is! Map || pending['available'] != true ||
          ![null, 'PENDING', 'REJECTED'].contains(pending['state'])) {
        throw StateError('El encuentro ya no admite esta operación.');
      }
      final revision = pending['revision'] ?? 0;
      if (revision is! int || revision < 0 ||
          (pending['state'] == 'PENDING' &&
            (revision == 0 || pending['requester_team'] is! String))) {
        throw StateError('Respuesta de cancelación incompleta.');
      }
      final request = pending['state'] == 'PENDING' ? pending : null;
      final own = request != null && request['requester_team'] == team;
      final action = await showDialog<String>(context: context, builder: (dialog) =>
        AlertDialog(
          title: const Text('Cancelación conjunta'),
          content: Text(request == null
            ? 'El encuentro seguirá confirmado hasta que el rival acepte la solicitud.'
            : own ? 'Tu equipo ya solicitó cancelar. Espera la respuesta del rival.'
            : 'El rival solicita cancelar este encuentro. ¿Aceptas o rechazas?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Volver')),
            if (request == null)
              FilledButton(onPressed: () => Navigator.pop(dialog, 'request'),
                child: const Text('Solicitar cancelación')),
            if (request != null && !own) ...[
              TextButton(onPressed: () => Navigator.pop(dialog, 'reject'),
                child: const Text('Rechazar')),
              FilledButton(onPressed: () => Navigator.pop(dialog, 'accept'),
                child: const Text('Aceptar cancelación')),
            ],
          ],
        ));
      if (!current() || action == null) return;
      final result = await _client.rpc('swl_pf_challenge_cancel', params: {
        ...args, 'p_action': action,
        'p_revision': revision,
      }).timeout(const Duration(seconds: 12));
      if (!current()) return;
      final expected = switch (action) {
        'request' => 'PENDING', 'accept' => 'ACCEPTED', 'reject' => 'REJECTED',
        _ => '',
      };
      if (result is! Map || result['state'] != expected) {
        throw StateError('No se confirmó la decisión.');
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        switch (action) {
          'request' => 'Solicitud enviada. Espera la respuesta del rival.',
          'accept' => 'Encuentro cancelado de común acuerdo.',
          _ => 'Solicitud rechazada. El encuentro sigue confirmado.',
        })));
      await _refreshAgenda();
    } catch (error) {
      if (current()) {
        _showAgendaActionError(error);
        await _refreshAgenda();
      }
    } finally {
      if (mounted) setState(() => _changingChallenge = false);
    }
  }

  Widget _challengeCard(Map<String, dynamic> challenge, DateTime now) {
    final isHome = challenge['home_team_id'] == widget.teamId;
    final status = challenge['status'];
    final homeTeam = _agendaTeams[challenge['home_team_id']];
    final home = homeTeam?['name'] ?? 'Local';
    final awayTeam = _agendaTeams[challenge['away_team_id']];
    final away = awayTeam?['name'] ?? challenge['external_team_name'] ?? 'Visitante';
    final date = swlGameDateLabel(challenge);
    final gameStatus = challenge['linked_game_status'];
    final externalSchedule = swlExternalSchedule(challenge, now);
    final secondBlocked = swlDoubleAgendaEnabled &&
        !swlDoubleFirstFinished(challenge, _doubleFirstRows);
    final label = switch (gameStatus) {
      'CANCELLED' || 'CANCELED' => 'PARTIDO CANCELADO · RETO ACEPTADO',
      'IN_PROGRESS' => 'EN VIVO',
      'FINAL' => 'FINALIZADO',
      'OFFICIAL' => 'RESULTADO OFICIAL',
      _ => switch (status) {
      'SENT' => isHome ? 'ENVIADO' : 'RETO RECIBIDO',
      'ACCEPTED' => 'ACEPTADO',
      'REJECTED' => 'RECHAZADO',
      'CANCELLED' => 'CANCELADO',
      'EXTERNAL' => switch (externalSchedule) {
        SwlExternalSchedule.upcoming => 'PROGRAMADO · RIVAL EXTERNO',
        SwlExternalSchedule.elapsed => 'HORARIO VENCIDO · RIVAL EXTERNO',
        SwlExternalSchedule.unknown => 'SIN HORARIO CONFIRMADO · RIVAL EXTERNO',
      },
      _ => 'ESTADO PENDIENTE',
      },
    };
    Widget action(String label, String code) => TextButton(
      onPressed: _changingChallenge ? null : () => _changeChallenge(challenge, code),
      child: Text(label),
    );
    return Card(child: Column(children: [
      ListTile(leading: SwlTeamBadge(url: swlTeamLogo(awayTeam)), title: Text('$home vs $away'),
        subtitle: Text([label,
          if (challenge['swl_double_number'] case final int slot when slot == 1 || slot == 2) 'Partido $slot de 2',
          if (date.isNotEmpty) date,
          if (challenge['game_pin'] case final String pin) pin.startsWith('SWL-') ? pin : 'SWL-$pin',
          if (challenge['home_runs'] is num && challenge['away_runs'] is num)
            '${challenge['home_runs']}–${challenge['away_runs']}',
          if (challenge['stadium'] case final String stadium when stadium.isNotEmpty) stadium,
        ].join(' · '))),
      Wrap(children: [
        if (status == 'EXTERNAL' && isHome && externalSchedule == SwlExternalSchedule.upcoming) ...[
          TextButton(onPressed: _changingChallenge ? null : () => _externalInvite(challenge),
            child: const Text('INVITAR RIVAL')),
          TextButton(onPressed: _changingChallenge ? null : () => _prepareExternalLineup(challenge),
            child: const Text('PREPARAR ALINEACIÓN')),
        ],
        if (status == 'SENT' && !isHome) ...[
          action('ACEPTAR', 'ACCEPT'), action('RECHAZAR', 'REJECT'),
        ],
        if (status == 'ACCEPTED' && secondBlocked) ...[
          const Padding(padding: EdgeInsets.all(12), child: Text(
            swlDoubleFirstPendingMessage, textAlign: TextAlign.center)),
          if (challenge['game_id'] == null)
            TextButton(onPressed: _changingChallenge ? null : () => _jointChallengeCancellation(challenge),
              child: const Text('CANCELACIÓN CONJUNTA')),
        ] else if (status == 'ACCEPTED' && challenge['game_id'] != null)
          action('ABRIR PARTIDO', 'OPEN')
        else ...[
          if (isHome && status == 'ACCEPTED') action('PREPARAR PARTIDO EN VIVO', 'PREPARE'),
          if (status == 'ACCEPTED' && challenge['game_id'] == null)
            TextButton(onPressed: _changingChallenge ? null : () => _jointChallengeCancellation(challenge),
              child: const Text('CANCELACIÓN CONJUNTA')),
          if (isHome && ['SENT', 'EXTERNAL'].contains(status))
            action('RETIRAR ENCUENTRO', 'CANCEL'),
        ],
      ]),
    ]));
  }

  Future<void> _scheduleChallenge() async {
    final homeId = widget.teamId;
    if (homeId == null) return;
    var rival = '';
    Map<String, dynamic>? rivalTeam;
    var stadium = '';
    SwlStadiumSelection? stadiumFromDirectory;
    final today = DateUtils.dateOnly(swlVenueClock(DateTime.now()));
    var date = today;
    var time = TimeOfDay.fromDateTime(swlVenueClock(DateTime.now()));
    final draft = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, update) {
        final localization = MaterialLocalizations.of(ctx);
        return AlertDialog(
          backgroundColor: const Color(0xFF16202C),
          title: const Text('Retar a un Equipo', style: TextStyle(color: Colors.amber)),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            SwlTeamLookup(excludeId: homeId, onSelection: (name, team) => update(() {
              rival = name;
              rivalTeam = team;
            })),
            TextFormField(
              key: ValueKey(stadiumFromDirectory),
              initialValue: stadiumFromDirectory?.name,
              onChanged: (value) => stadium = value.trim(),
              decoration: const InputDecoration(labelText: 'Estadio'),
            ),
            TextButton.icon(onPressed: () async {
              final selected = await swlChooseStadium(ctx, _client, homeId);
              if (selected != null && ctx.mounted) update(() {
                stadiumFromDirectory = selected;
                stadium = selected.name;
              });
            }, icon: const Icon(Icons.place_outlined), label: const Text('Buscar estadio')),
            TextButton(
              onPressed: () async {
                final value = await showDatePicker(context: ctx, initialDate: date,
                    firstDate: today, lastDate: DateTime(today.year + 2));
                if (value != null && ctx.mounted) update(() => date = value);
              },
              child: Text(swlVenueDate(swlVenueInstant(date, hour: 12, minute: 0), withTime: false)),
            ),
            TextButton(
              onPressed: () async {
                final value = await showTimePicker(context: ctx, initialTime: time);
                if (value != null && ctx.mounted) update(() => time = value);
              },
              child: Text('${localization.formatTimeOfDay(time)} · Hora del estadio'),
            ),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCELAR')),
            FilledButton(
              onPressed: rival.trim().isEmpty ? null : () {
                final selectedAt = swlVenueInstant(date, hour: time.hour, minute: time.minute);
                if (!selectedAt.isAfter(DateTime.now())) {
                  ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                    content: Text('Selecciona una fecha y hora futuras para el reto.'),
                  ));
                  return;
                }
                Navigator.pop(ctx, {
                'scheduledAt': selectedAt.toIso8601String(),
                'date': swlVenueDate(selectedAt),
                'away': rival,
                if (rivalTeam != null) 'awayId': rivalTeam!['id'].toString(),
                if (swlDoubleAgendaEnabled && rivalTeam != null) 'doubleRequestId': swlDoubleRequestId(),
                if (swlTeamLogo(rivalTeam) case final String url) 'awayLogo': url,
                'home': widget.myTeamName,
                'homeId': homeId,
                'play': stadium,
                if (stadiumFromDirectory case final selection? when selection.name == stadium)
                  'stadiumId': selection.id,
                });
              },
              child: const Text('GUARDAR BORRADOR'),
            ),
          ],
        );
      }),
    );
    if (mounted && draft != null && widget.teamId == homeId) {
      final duplicate = matches.any((other) => other['homeId'] == homeId &&
          other['scheduledAt'] == draft['scheduledAt'] &&
          (draft['awayId'] != null ? other['awayId'] == draft['awayId'] :
            other['awayId'] == null && other['away']?.toLowerCase() == draft['away']?.toLowerCase()));
      if (duplicate) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ya existe un borrador para este rival y horario.')),
        );
      } else {
        setState(() => matches.add(draft));
      }
    }
  }

  final _sections = PageStorageBucket();
  String _resultSearch = '';
  String _resultPeriod = 'Todos';
  DateTimeRange? _resultDates;
  int _resultLimit = 20;

  DateTimeRange? _periodDates(DateTime now) {
    final clock = swlVenueClock(now);
    final day = DateTime(clock.year, clock.month, clock.day);
    return switch (_resultPeriod) {
      'Día' => DateTimeRange(start: day, end: day),
      'Semana' => DateTimeRange(start: DateTime(day.year, day.month, day.day - day.weekday + 1),
        end: DateTime(day.year, day.month, day.day - day.weekday + 7)),
      'Mes' => DateTimeRange(start: DateTime(day.year, day.month), end: DateTime(day.year, day.month + 1, 0)),
      'Año' => DateTimeRange(start: DateTime(day.year), end: DateTime(day.year, 12, 31)),
      'Fecha específica' || 'Intervalo' => _resultDates,
      _ => null,
    };
  }

  Future<void> _chooseResultPeriod(String? value) async {
    if (value == null) return;
    DateTimeRange? selected;
    final clock = swlVenueClock(DateTime.now());
    final today = DateTime(clock.year, clock.month, clock.day);
    if (value == 'Fecha específica') {
      final day = await showDatePicker(context: context, firstDate: DateTime(1900),
        lastDate: DateTime(2100), initialDate: _resultDates?.start ?? today);
      if (day == null) return;
      selected = DateTimeRange(start: day, end: day);
    } else if (value == 'Intervalo') {
      selected = await showDateRangePicker(context: context, firstDate: DateTime(1900),
        lastDate: DateTime(2100), initialDateRange: _resultDates);
      if (selected == null) return;
    }
    if (!mounted) return;
    setState(() { _resultPeriod = value; _resultDates = selected; _resultLimit = 20; });
  }

  void _openResultBox(String gameId) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SwlGameDetailPage(
      gameId: gameId, boxScore: true, spectator: true,
      teamName: (id) => _agendaTeams[id]?['name']?.toString() ?? 'Equipo',
      teamLogo: (id) => swlTeamLogo(_agendaTeams[id]),
    )));
  }

  @override
  Widget build(BuildContext context) {
    final teamMatches = matches.where((row) => row['homeId'] == widget.teamId).toList()
      ..sort((a, b) => swlCompareScheduled(
        {'id': a['away'], 'scheduled_at': a['scheduledAt']},
        {'id': b['away'], 'scheduled_at': b['scheduledAt']},
      ));
    final upcoming = <Map<String, dynamic>>[];
    final challenges = <Map<String, dynamic>>[];
    final results = <Map<String, dynamic>>[];
    final now = DateTime.now();
    final external = <Map<String, dynamic>>[];
    final elapsedExternal = <Map<String, dynamic>>[];
    final undatedExternal = <Map<String, dynamic>>[];
    final active = <Map<String, dynamic>>[];
    final cancelled = <Map<String, dynamic>>[];
    final finished = <Map<String, dynamic>>[];
    for (final item in _inbox) {
      final linked = item['linked_game_status'];
      if (linked == 'IN_PROGRESS') {
        active.add(item);
      } else if (linked == 'CANCELLED' || linked == 'CANCELED' ||
          item['status'] == 'CANCELLED' || item['status'] == 'REJECTED') {
        cancelled.add(item);
      } else if (linked == 'OFFICIAL') {
        results.add(item);
      } else if (linked == 'FINAL') {
        finished.add(item);
      } else if (item['status'] == 'EXTERNAL') {
        switch (swlExternalSchedule(item, now)) {
          case SwlExternalSchedule.upcoming: external.add(item);
          case SwlExternalSchedule.elapsed: elapsedExternal.add(item);
          case SwlExternalSchedule.unknown: undatedExternal.add(item);
        }
      } else if (item['status'] == 'ACCEPTED' &&
          (linked == null || linked == 'SCHEDULED')) {
        upcoming.add(item);
      } else {
        challenges.add(item);
      }
    }
    upcoming.sort(swlCompareScheduled);
    external.sort(swlCompareScheduled);
    elapsedExternal.sort(swlCompareRecentGames);
    undatedExternal.sort(swlCompareScheduled);
    results.sort(swlCompareRecentGames);
    challenges.sort(swlCompareRecentGames);
    active.sort(swlCompareRecentGames);
    cancelled.sort(swlCompareRecentGames);
    finished.sort(swlCompareRecentGames);
    final directActive = _directGames.where((game) => game['status'] == 'IN_PROGRESS');
    final official = <String, Map<String, dynamic>>{
      for (final game in _directGames)
        if (game['status'] == 'OFFICIAL') '${game['id']}': game,
      for (final game in results)
        if (game['game_id'] != null) '${game['game_id']}': {...game, 'status': 'OFFICIAL'},
    }.values.toList()..sort(swlCompareRecentGames);
    final dates = _periodDates(now);
    final from = dates == null ? null : swlVenueInstant(dates.start, hour: 0, minute: 0);
    final until = dates == null ? null : swlVenueInstant(
      DateTime(dates.end.year, dates.end.month, dates.end.day + 1), hour: 0, minute: 0);
    final query = _resultSearch.trim().toLowerCase();
    final visibleResults = official.where((game) {
      final time = swlGameDate(game);
      if (from != null && (time == null || time.isBefore(from) || !time.isBefore(until!))) return false;
      final search = [
        'SWL-${game['game_pin'] ?? ''}', game['game_pin'], game['external_team_name'], game['stadium'],
        _agendaTeams[game['home_team_id']]?['name'],
        _agendaTeams[game['away_team_id']]?['name'],
        swlGameDateLabel(game),
      ].whereType<String>().join(' ').toLowerCase();
      return query.split(RegExp(r'\s+')).every(search.contains);
    }).toList();
    Widget directCard(Map<String, dynamic> game) {
      final pin = game['game_pin'];
      final status = switch (game['status']) {
        'SCHEDULED' => 'Sin programación confirmada',
        'IN_PROGRESS' => 'En juego',
        'FINAL' => 'Finalizado',
        'OFFICIAL' => 'Resultado oficial',
        'CANCELLED' || 'CANCELED' => 'Cancelado',
        _ => 'Estado pendiente',
      };
      return Card(child: ListTile(
        leading: SwlTeamBadge(url: swlTeamLogo(_agendaTeams[game['away_team_id']])),
        title: Text(game['game_id'] != null
            ? '${_agendaTeams[game['home_team_id']]?['name'] ?? 'Local'} vs ${_agendaTeams[game['away_team_id']]?['name'] ?? game['external_team_name'] ?? 'Visitante'}'
            : '${_agendaTeams[game['away_team_id']]?['name'] ?? 'Visitante'} vs ${_agendaTeams[game['home_team_id']]?['name'] ?? 'Local'}'),
        subtitle: Text([
          status,
          swlGameDateLabel(game),
          if (pin is String) pin.startsWith('SWL-') ? pin : 'SWL-$pin',
          if (game['home_runs'] is num && game['away_runs'] is num) '${game['away_runs']}–${game['home_runs']}',
        ].join(' · ')),
        onTap: pin is String ? () => widget.onOpenLinkedGame(pin) : null,
        trailing: game['status'] == 'OFFICIAL' && (game['game_id'] ?? game['id']) is String
            ? IconButton(tooltip: 'Ver Box Score', icon: const Icon(Icons.table_chart_outlined),
                onPressed: () => _openResultBox((game['game_id'] ?? game['id']) as String))
            : null,
      ));
    }
    return Scaffold(
      backgroundColor: const Color(0xFF080D14),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F1722),
        title: const Text("📅 AGENDA & RETOS", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        actions: [
          IconButton(
            tooltip: 'Directorio de estadios',
            onPressed: widget.teamId == null ? null : () =>
                swlChooseStadium(context, _client, widget.teamId!, selectForGame: false),
            icon: const Icon(Icons.location_on_outlined),
          ),
          IconButton(tooltip: 'Usar código de rival',
            onPressed: _changingChallenge || widget.teamId == null ? null : _requestExternalMatch,
            icon: const Icon(Icons.qr_code_outlined)),

          IconButton(onPressed: _refreshAgenda, tooltip: 'Actualizar Agenda', icon: const Icon(Icons.refresh)),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.amber, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4)),
            icon: const Icon(Icons.add, color: Colors.black, size: 16),
            label: const Text("RETAR", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 11)),
            onPressed: widget.teamId != null ? _scheduleChallenge : null,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: PageStorage(bucket: _sections, child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (_loadingAgenda && teamMatches.isEmpty && _inbox.isEmpty && _directGames.isEmpty)
            const ListTile(subtitle: Text('Consultando agenda…')),
          if (_agendaError != null) ListTile(title: Text(_agendaError!)),
          if (_agendaError == null && teamMatches.isEmpty && _inbox.isEmpty && _directGames.isEmpty && !_loadingAgenda)
            const ListTile(title: Text('Tu equipo aún no tiene encuentros en la Agenda.')),
          if (active.isNotEmpty || directActive.isNotEmpty)
            const ListTile(title: Text('En juego')),
          for (final item in active) _challengeCard(item, now),
          for (final game in directActive) directCard(game),
          if (upcoming.isNotEmpty || external.isNotEmpty ||
              _directGames.any((game) => game['status'] == 'SCHEDULED'))
            SwlCollapsibleSection(title: 'Próximos partidos', children: [
              LayoutBuilder(builder: (_, constraints) {
                final columns = constraints.maxWidth >= 700 ? 2 : 1;
                return Wrap(children: [
                  for (final challenge in [...upcoming, ...external]..sort(swlCompareScheduled))
                    SizedBox(width: constraints.maxWidth / columns, child: _challengeCard(challenge, now)),
                ]);
              }),
              for (final game in _directGames.where((game) => game['status'] == 'SCHEDULED'))
                directCard(game),
            ]),
          if (challenges.isNotEmpty || elapsedExternal.isNotEmpty || undatedExternal.isNotEmpty ||
              finished.isNotEmpty || teamMatches.isNotEmpty ||
              _directGames.any((game) => game['status'] == 'FINAL'))
            SwlCollapsibleSection(title: 'Retos pendientes', children: [
              for (final challenge in [...challenges, ...elapsedExternal, ...undatedExternal, ...finished])
                _challengeCard(challenge, now),
              for (final game in _directGames.where((game) => game['status'] == 'FINAL'))
                directCard(game),
          for (final m in teamMatches)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFF121B27), borderRadius: BorderRadius.circular(10)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(m["date"]!, style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 11)),
                          const Text("BORRADOR", style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 10)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ListTile(
                        leading: SwlTeamBadge(url: m['awayLogo']),
                        title: Text('${m['home']} vs ${m['away']}'),
                        subtitle: Text(m['awayId'] == null ? 'Equipo externo' : 'Equipo registrado'),
                      ),
                      if (swlDoubleAgendaEnabled && m['awayId'] != null)
                        Text('Partido 2: ${swlAgendaDate(swlDoubleSecondStart(DateTime.parse(m['scheduledAt']!)))}'),
                      TextButton(
                        onPressed: _changingChallenge ? null : () => _sendChallenge(m),
                        child: Text(m['awayId'] == null ? 'PROGRAMAR EXTERNO' :
                          swlDoubleAgendaEnabled ? 'ENVIAR DOBLE JORNADA' : 'ENVIAR RETO'),
                      ),
                      TextButton(
                        onPressed: _changingChallenge ? null : () => _removeUnsentDraft(m),
                        child: const Text('Eliminar borrador'),
                      ),
                      if (m['play']?.isNotEmpty == true)
                        Text(m['play']!, style: const TextStyle(color: Colors.white70)),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.amber, foregroundColor: Colors.black),
                          icon: const Icon(Icons.play_arrow, color: Colors.white, size: 18),
                          label: const Text("🟢 PREPARAR PARTIDO EN VIVO", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11)),
                          onPressed: m['awayId'] == null ? null :
                              () => widget.onActivateMatch(m['away']!, m['homeId']!, m['awayId']!),
                        ),
                      ),
                    ],
                  ),
                ),
            ]),
          if (official.isNotEmpty)
            SwlCollapsibleSection(title: 'Resultados oficiales', children: [
              TextField(
                decoration: const InputDecoration(labelText: 'Buscar por equipo, código, estadio o fecha'),
                onChanged: (value) => setState(() { _resultSearch = value; _resultLimit = 20; }),
              ),
              DropdownButton<String>(
                value: _resultPeriod,
                onChanged: _chooseResultPeriod,
                items: [for (final label in const ['Todos', 'Día', 'Semana', 'Mes', 'Año', 'Fecha específica', 'Intervalo'])
                  DropdownMenuItem(value: label, child: Text(label))],
              ),
              if (_resultDates case final range?)
                Text(range.start == range.end
                    ? MaterialLocalizations.of(context).formatCompactDate(range.start)
                    : '${MaterialLocalizations.of(context).formatCompactDate(range.start)} – ${MaterialLocalizations.of(context).formatCompactDate(range.end)}'),
              if (visibleResults.isEmpty) const ListTile(title: Text('Sin resultados para este filtro.')),
              for (final game in visibleResults.take(_resultLimit)) directCard(game),
              if (visibleResults.length > _resultLimit)
                TextButton(onPressed: () => setState(() => _resultLimit += 20), child: const Text('Ver más resultados')),
            ]),
          if (cancelled.isNotEmpty ||
              _directGames.any((game) => const {'CANCELLED', 'CANCELED'}.contains(game['status'])))
            SwlCollapsibleSection(title: 'Cancelados o rechazados', children: [
              for (final challenge in cancelled) _challengeCard(challenge, now),
              for (final game in _directGames.where(
                  (game) => const {'CANCELLED', 'CANCELED'}.contains(game['status'])))
                directCard(game),
            ]),
        ],
      )),
    );
  }
}

// =========================================================================
// PESTAÑA 4: MI EQUIPO (CON SWIPE PARA BORRAR/EDITAR Y + FICHAR CON ID)
// =========================================================================
class MasterTeamTab extends StatefulWidget {
  final String userRole;
  final String userName;
  final String teamName;
  final String teamProvince;
  final List<Map<String, dynamic>>? authorizedTeams;
  final Map<String, dynamic>? activeTeam;
  final ValueChanged<Map<String, dynamic>>? onTeamChanged;
  final ValueChanged<List<Map<String, dynamic>>>? onAuthorizedTeamsChanged;

  const MasterTeamTab({super.key, required this.userRole, required this.userName,
    required this.teamName, required this.teamProvince,
    this.authorizedTeams, this.activeTeam, this.onTeamChanged,
    this.onAuthorizedTeamsChanged});

  @override
  State<MasterTeamTab> createState() => _MasterTeamTabState();
}

class _MasterTeamTabState extends State<MasterTeamTab> {
  late Future<List<Map<String, dynamic>>> _teams;
  ValueNotifier<Future<List<Map<String, dynamic>>>?>? _rosterChanges;

  String? _selectedTeamId;
  String? _selectedTeamName;
  String? _selectedProvince;
  Future<bool>? _canRemovePlayer;
  bool _removalInProgress = false;
  int _teamRequestVersion = 0;

  @override
  void initState() {
    super.initState();
    _teams = widget.authorizedTeams != null
        ? Future.value(widget.authorizedTeams!) : swlAuthorizedTeams();
    if (widget.activeTeam != null) {
      _selectTeam(widget.activeTeam!);
    } else {
      _autoSelectTeam();
    }
  }

  @override
  void didUpdateWidget(covariant MasterTeamTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextId = widget.activeTeam?['id']?.toString();
    if (nextId != null && nextId != _selectedTeamId &&
        (widget.authorizedTeams?.any((t) => t['id']?.toString() == nextId) ?? true)) {
      _selectTeam(widget.activeTeam!);
    } else if (oldWidget.authorizedTeams != widget.authorizedTeams && widget.authorizedTeams != null) {
      final teams = widget.authorizedTeams!;
      _teamRequestVersion++;
      setState(() {
        _teams = Future.value(teams);
        if (_selectedTeamId != null &&
            !teams.any((team) => team['id']?.toString() == _selectedTeamId)) {
          _selectedTeamId = null;
          _selectedTeamName = null;
          _selectedProvince = null;
          _rosterChanges?.value = null;
          _canRemovePlayer = null;
        }
      });
      _autoSelectTeam();
    }
  }

  // Al refrescar permisos, un equipo revocado no debe conservar controles
  // de registro, fichaje o edición de roster habilitados en la pantalla.
  Future<void> _reloadAuthorizedTeams() async {
    final requestVersion = ++_teamRequestVersion;
    final pending = swlAuthorizedTeams();
    setState(() => _teams = pending);
    try {
      final teams = await pending;
      if (!mounted || requestVersion != _teamRequestVersion ||
          !identical(_teams, pending)) return;
      final stillAuthorized = teams.any(
        (team) => team['id']?.toString() == _selectedTeamId);
      if (!stillAuthorized && _selectedTeamId != null) {
        setState(() {
          _selectedTeamId = null;
          _selectedTeamName = null;
          _selectedProvince = null;
          _rosterChanges?.value = null;
          _canRemovePlayer = null;
        });
      }
      // Sincronizar el Hub: Agenda, Pizarra y lobby usan estos mismos permisos.
      widget.onAuthorizedTeamsChanged?.call(teams);
    } catch (_) {
      // El error se muestra en FutureBuilder; no se inventan permisos.
    }
  }

  Future<void> _autoSelectTeam() async {
    final requestVersion = _teamRequestVersion;
    final pendingTeams = _teams;
    try {
      final teams = await pendingTeams;
      if (mounted && requestVersion == _teamRequestVersion &&
          identical(pendingTeams, _teams) && _selectedTeamId == null &&
          teams.length == 1) _selectTeam(teams.first);
    } catch (_) { /* FutureBuilder muestra el error de permisos. */ }
  }

  Future<List<Map<String, dynamic>>> _fetchRoster(String teamId) =>
      SwlRosterRepository(Supabase.instance.client).officialRows(teamId);

  void _selectTeam(Map<String, dynamic> team) {
    final id = team['id']?.toString();
    if (id == null || id.isEmpty) return;
    _teamRequestVersion++;
    setState(() {
      _selectedTeamId = id;
      _selectedTeamName = team['name']?.toString();
      _selectedProvince = team['province']?.toString();
      _rosterChanges?.value = null;
      _canRemovePlayer = Supabase.instance.client.rpc(
        'swl_can_manage_roster', params: {'p_team_id': id}
      ).then((value) => value == true).catchError((_) => false);
    });
  }

  void _refreshRoster() {
    final id = _selectedTeamId;
    final changes = _rosterChanges;
    if (mounted && id != null && changes?.value != null) {
      changes!.value = _fetchRoster(id);
    }
  }

  // V4.5: retiro autorizado desde Supabase; nunca eliminar directamente en Flutter.
  Future<bool> _confirmRemovePlayer(Map<String, dynamic> player) async {
    final teamId = _selectedTeamId;
    final playerId = player['player_id']?.toString();
    if (teamId == null || playerId == null || playerId.isEmpty ||
        _removalInProgress) return false;
    // La autorización se comprueba otra vez, incluso si la pantalla
    // quedó abierta después de revocar permisos.
    try {
      final allowed = await Supabase.instance.client.rpc(
        'swl_can_manage_roster', params: {'p_team_id': teamId});
      if (allowed != true || !mounted || _selectedTeamId != teamId) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No tienes permiso para retirar peloteros.')));
        return false;
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudieron verificar los permisos.')));
      return false;
    }
    final name = '${player['first_name'] ?? ''} ${player['last_name'] ?? ''}'.trim();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Retirar del equipo?'),
        content: Text('¿Deseas retirar a $name de ${_selectedTeamName ?? 'este equipo'}?\n\n'
            'Conservará su código SWL, su perfil y los fichajes en otros equipos.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirmar retiro',
                  style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return false;
    setState(() => _removalInProgress = true);
    try {
      // El RPC verifica de nuevo los permisos del administrador/mánager.
      final removed = await Supabase.instance.client.rpc(
        'swl_remove_player_from_team',
        params: {'p_team_id': teamId, 'p_player_id': playerId},
      );
      if (!mounted || _selectedTeamId != teamId) return false;
      if (removed != true) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('El pelotero ya no figura como activo. Actualiza el roster.'),
        ));
        _refreshRoster();
        return false;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$name fue retirado de este equipo.'),
      ));
      _refreshRoster();
      // El FutureBuilder reconstruye la lista con los datos del servidor.
      // No permitir que Dismissible elimine la fila localmente.
      return false;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('No se pudo retirar al pelotero. Actualiza el roster antes de reintentar.'),
        ));
      }
      return false;
    } finally {
      if (mounted) setState(() => _removalInProgress = false);
    }
  }

  Future<void> _editPlayerPositions(
      String teamId, String playerId, Map<String, dynamic> player) async {
    var primary = player['primary_position']?.toString() ?? '';
    var secondary = player['secondary_position']?.toString() ?? '';
    String? error;
    bool saving = false;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => StatefulBuilder(builder: (context, update) =>
        PopScope(
          canPop: !saving,
          child: AlertDialog(
            title: const Text('Editar posiciones del pelotero'),
            scrollable: true,
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              SwlPositionDropdown(
                label: 'Posición principal',
                selected: primary,
                allowDesignatedHitter: true,
                onChanged: saving ? null : (value) => primary = value,
              ),
              SwlPositionDropdown(
                label: 'Posición secundaria (opcional)',
                selected: secondary,
                onChanged: saving ? null : (value) => secondary = value,
              ),
              if (error != null) Text(error!),
            ]),
            actions: [
              TextButton(onPressed: saving ? null : () => Navigator.pop(dialog),
                child: const Text('CANCELAR')),
              FilledButton(onPressed: saving ? null : () async {
                final first = swlPrimaryPositionForStorage(primary);
                final second = secondary.trim().toUpperCase();
                final validation = swlValidatePlayerPositions(first, second);
                if (validation != null) {
                  update(() => error = validation);
                  return;
                }
                update(() { saving = true; error = null; });
                try {
                  await Supabase.instance.client.rpc('swl_v56_edit_player_positions', params: {
                    'p_team_id': teamId, 'p_player_id': playerId,
                    'p_primary_position': first, 'p_secondary_position': second,
                  }).timeout(const Duration(seconds: 12));
                  if (dialog.mounted) Navigator.pop(dialog, true);
                } catch (e) {
                  if (dialog.mounted) update(() {
                    saving = false;
                    error = e is PostgrestException && e.code == 'PGRST202'
                        ? 'El servidor todavía no admite editar posiciones.'
                        : 'No se confirmó el cambio. Revisa el fichaje activo y actualiza el roster.';
                  });
                }
              }, child: Text(saving ? 'GUARDANDO…' : 'GUARDAR')),
            ],
          ),
        ),
      ),
    );
    if (saved == true && mounted && _selectedTeamId == teamId) {
      _refreshRoster();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Posiciones actualizadas.')),
      );
    }
  }

  // V4.9: ficha de consulta. Solo muestra datos recibidos del roster real.
  // No escribe en Supabase ni altera los permisos de retiro/fichaje.
  void _showPlayerDetails(Map<String, dynamic> player) {
    String field(String key) {
      final value = player[key]?.toString().trim() ?? '';
      return value.isEmpty ? 'No registrado' : value;
    }
    final name = '${field('first_name')} ${field('last_name')}';
    final teamName = _selectedTeamName ?? widget.teamName;
    final teamId = _selectedTeamId;
    final playerId = (player['player_id'] ?? player['id_player'])?.toString();
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF121B27),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('FICHA DEL PELOTERO',
              style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold,
                fontSize: 17)),
            const SizedBox(height: 16),
            Text(name, style: const TextStyle(fontSize: 20,
              fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            _playerDetailRow('Código SWL', field('universal_id')),
            _playerDetailRow('Número', field('jersey_number')),
            _playerDetailRow('Posición principal', field('primary_position')),
            _playerDetailRow('Posición secundaria', field('secondary_position')),
            _playerDetailRow('Equipo', teamName),
            _playerDetailRow('Condición',
              player['is_refuerzo'] == true ? 'Refuerzo' : 'Regular'),
            const SizedBox(height: 12),
            if (teamId != null && playerId != null && player['is_refuerzo'] != true)
              FutureBuilder<bool>(
                future: _canRemovePlayer,
                builder: (context, permission) => permission.data == true
                  ? OutlinedButton.icon(
                      onPressed: () => Navigator.pop(sheetContext, true),
                      icon: const Icon(Icons.edit),
                      label: const Text('Editar posiciones'),
                    )
                  : const SizedBox.shrink(),
              ),
            if (swlDocumentEdgeEnabled && teamId != null && playerId != null)
              FutureBuilder<bool>(
                future: _canRemovePlayer,
                builder: (_, permission) => permission.data == true
                    ? OutlinedButton.icon(
                        icon: const Icon(Icons.lock_outline),
                        label: const Text('Registrar documento privado'),
                        onPressed: () => swlShowManagedIdentityDocument(
                          sheetContext, Supabase.instance.client, teamId, playerId),
                      )
                    : const SizedBox.shrink(),
              ),
            if (teamId != null && playerId != null && player['is_refuerzo'] != true)
              FutureBuilder<bool>(
                future: _canRemovePlayer,
                builder: (_, permission) => permission.data == true
                    ? OutlinedButton.icon(
                        icon: const Icon(Icons.visibility_outlined),
                        label: const Text('Visibilidad deportiva'),
                        onPressed: () => showDialog<void>(
                          context: sheetContext,
                          builder: (_) => SwlPublicationSettings(
                            client: Supabase.instance.client, team: teamId, player: playerId,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            if (teamId != null && playerId != null && player['is_refuerzo'] != true)
              FutureBuilder<bool>(
                future: _canRemovePlayer,
                builder: (context, permission) => permission.data == true
                    ? OutlinedButton.icon(
                        icon: const Icon(Icons.person_add_alt),
                        label: const Text('Invitar pelotero'),
                        onPressed: () => showDialog<void>(
                          context: sheetContext,
                          builder: (_) => SwlPlayerInvitationDialog(
                            playerName: name,
                            playerCode: field('universal_id'),
                            teamName: teamName,
                            run: (action, email) => swlRosterInvitation(
                              teamId, playerId, action, email,
                            ),
                            runWhatsApp: (action, secret) => swlWhatsAppInvitation(
                              Supabase.instance.client, action, secret,
                              teamId: teamId, playerId: playerId,
                            ),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(sheetContext).pop(),
              icon: const Icon(Icons.close),
              label: const Text('Cerrar ficha'),
            ),
          ]),
        ),
      ),
    ).then((edit) async {
      if (edit == true && mounted && teamId != null && playerId != null &&
          _selectedTeamId == teamId) {
        await _editPlayerPositions(teamId, playerId, player);
      }
    });
  }

  Widget _playerDetailRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 110, child: Text(label,
        style: const TextStyle(color: Colors.white60))),
      Expanded(child: SelectableText(value,
        style: const TextStyle(color: Colors.white,
          fontWeight: FontWeight.w600))),
    ]),
  );

  // V4.8: cada operación tiene su pantalla. Se conservan los widgets y RPC
  // de V4.7 sin cambiar la lógica de registro, fichaje o retiro.
  Future<void> _openCreateTeam() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        backgroundColor: const Color(0xFF080D14),
        appBar: AppBar(
          title: const Text('Crear equipo'),
          backgroundColor: const Color(0xFF0F1722),
        ),
        body: const SafeArea(child: SingleChildScrollView(
          padding: EdgeInsets.all(12),
          child: SwlTeamLabPanel(),
        )),
      ),
    ));
    // Una creación puede cambiar los equipos autorizados. Se vuelven a
    // consultar los permisos del servidor, nunca se conceden desde Flutter.
    if (!mounted) return;
    await _reloadAuthorizedTeams();
  }

  Future<void> _openPlayerAction(bool registerMode) async {
    final notice = await Navigator.of(context).push(MaterialPageRoute<String>(
      builder: (page) => Scaffold(
        backgroundColor: const Color(0xFF080D14),
        appBar: AppBar(title: Text(registerMode ? 'Registrar pelotero' : 'Buscar y fichar pelotero'),
          backgroundColor: const Color(0xFF0F1722)),
        body: SafeArea(child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: SwlPlayersLabPanel(registerMode: registerMode,
              initialTeamId: _selectedTeamId,
              onRegistered: (notice) => Navigator.pop(page, notice)))),
      ),
    ));
    if (!mounted) return;
    if (notice != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(notice)));
    }
    _refreshRoster();
  }

  Future<void> _openMyTeams() async {
    final selected = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (page) => Scaffold(
        appBar: AppBar(title: const Text('Mis equipos')),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _teams,
          builder: (context, snapshot) {
            if (snapshot.hasError) return const Center(child: Text('No se pudieron consultar los equipos.'));
            if (!snapshot.hasData) return const Center(child: Text('Consultando equipos…'));
            return ListView(children: [
              if (snapshot.data!.isEmpty)
                const ListTile(title: Text('Aún no tienes equipos administrados.')),
              for (final team in snapshot.data!)
                ListTile(
                  leading: SwlTeamBadge(url: swlTeamLogo(team)),
                  title: Text(team['name']?.toString() ?? 'Equipo'),
                  subtitle: Text([team['province'], team['team_code']].whereType<String>().join(' · ')),
                  selected: team['id']?.toString() == _selectedTeamId,
                  onTap: () => Navigator.pop(page, team),
                ),
              ListTile(
                leading: const Icon(Icons.add_circle_outline),
                title: const Text('Crear equipo'),
                onTap: () async {
                  await _openCreateTeam();
                  if (page.mounted) Navigator.pop(page);
                },
              ),
            ]);
          },
        ),
      )),
    );
    if (!mounted || selected == null) return;
    _selectTeam(selected);
    widget.onTeamChanged?.call(selected);
  }

  Future<void> _openTeamSettings() async {
    final id = _selectedTeamId;
    if (id == null) return;
    final result = await Navigator.of(context).push<Map<String, String>>(MaterialPageRoute(
      builder: (_) => SwlTeamSettings(teamId: id,
        name: _selectedTeamName ?? widget.teamName,
        province: _selectedProvince ?? widget.teamProvince),
    ));
    if (!mounted || _selectedTeamId != id) return;
    if (result == null) {
      await _reloadAuthorizedTeams();
      return;
    }
    final updated = {...?widget.activeTeam, 'id': id,
      'name': result['name'], 'province': result['province']};
    setState(() {
      _selectedTeamName = result['name'];
      _selectedProvince = result['province'];
    });
    widget.onTeamChanged?.call(updated);
    await _reloadAuthorizedTeams();
  }

  Future<void> _openLineupTemplates() async {
    final teamId = _selectedTeamId;
    final client = Supabase.instance.client;
    final account = client.auth.currentUser?.id;
    if (teamId == null || account == null) return;
    try {
      final allowed = await client.rpc('swl_can_manage_roster', params: {'p_team_id': teamId});
      if (!mounted || _selectedTeamId != teamId || client.auth.currentUser?.id != account) return;
      if (allowed != true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tu cuenta no puede administrar las alineaciones de este equipo.')),
        );
        return;
      }
      final players = await SwlRosterRepository(client).activePlayers(teamId);
      if (!mounted || _selectedTeamId != teamId || client.auth.currentUser?.id != account) return;
      await showSwlLineupEditor(
        context,
        teamName: _selectedTeamName ?? widget.teamName,
        roster: {for (final player in players) player.playerId: player},
        draft: SwlLineupDraft([], {}),
        templates: swlLineupTemplates(client, teamId, null),
        templateOnly: true,
      );
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudieron abrir las alineaciones. Inténtalo de nuevo.')),
      );
    }
  }

  Future<void> _exportOfficialRoster(String teamId) async {
    final client = Supabase.instance.client;
    final account = client.auth.currentUser?.id;
    String? activeSession() => switch (client.auth.currentSession?.accessToken) {
      final String token => swlPushSessionClaim(token),
      _ => null,
    };
    final session = activeSession();
    bool sameTeam() => mounted && _selectedTeamId == teamId &&
        account != null && session != null && client.auth.currentUser?.id == account &&
        activeSession() == session;
    Future<bool> canShare() async => sameTeam() &&
        await client.rpc('swl_can_manage_roster', params: {'p_team_id': teamId}) == true &&
        sameTeam();
    try {
      if (!await canShare()) return;
      final roster = await SwlRosterRepository(client).officialPlayers(teamId);
      final teams = await _teams;
      final logo = swlTeamLogo(teams.where((team) => team['id']?.toString() == teamId).firstOrNull);
      if (!sameTeam() || !mounted) return;
      await swlShareRoster(context, _selectedTeamName ?? widget.teamName, roster,
        canShare: canShare, manager: widget.userName, teamLogoUrl: logo,
        date: swlVenueDate(DateTime.now(), withTime: false),
        readAuthorizedDocument: swlDocumentEdgeEnabled ? (playerId) async {
          if (!await canShare()) throw StateError('Permiso no vigente');
          final data = await swlCallDocumentEdge(client, {
            'p_team': teamId, 'p_player': playerId, 'p_action': 'export',
          }).timeout(const Duration(seconds: 12));
          if (!sameTeam() || data is! Map || data['number'] is! String) {
            throw StateError('Documento no disponible');
          }
          return '${data['kind']}: ${data['number']}';
        } : null);
    } catch (_) {
      if (sameTeam() && mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo compartir el roster.')),
      );
    }
  }

  Future<void> _openOfficialRoster() async {
    final teamId = _selectedTeamId;
    if (teamId == null || _rosterChanges != null) return;
    final teamName = _selectedTeamName ?? widget.teamName;
    final changes = ValueNotifier<Future<List<Map<String, dynamic>>>?>(
      _fetchRoster(teamId),
    );
    _rosterChanges = changes;
    var term = '';
    final route = MaterialPageRoute<void>(
      builder: (_) => StatefulBuilder(builder: (context, setLocal) => Scaffold(
        appBar: AppBar(
          title: Text('Roster oficial · $teamName'),
          actions: [
            IconButton(onPressed: () => _exportOfficialRoster(teamId),
              tooltip: 'Exportar roster', icon: const Icon(Icons.ios_share)),
            IconButton(onPressed: _refreshRoster,
              tooltip: 'Actualizar roster', icon: const Icon(Icons.refresh)),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: ValueListenableBuilder(
              valueListenable: changes,
              builder: (context, rosterFuture, _) {
                if (!mounted || _selectedTeamId != teamId || rosterFuture == null) {
                  return const Center(child: Text('El equipo activo cambió. Vuelve a abrir el roster.'));
                }
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TextField(
                    decoration: const InputDecoration(labelText: 'Nombre, dorsal, código SWL o posición'),
                    onChanged: (value) => setLocal(() => term = value),
                  ),
                  const SizedBox(height: 12),
          FutureBuilder<bool>(
            future: _canRemovePlayer,
            builder: (context, permission) => Text(
              permission.data == true
                ? 'ROSTER REAL · DESLIZA A LA IZQUIERDA PARA RETIRAR'
                : 'ROSTER REAL',
              style: const TextStyle(color: Colors.white54, fontSize: 10),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(child: FutureBuilder<List<Map<String, dynamic>>>(
                future: rosterFuture,
                builder: (context, snapshot) {
                  if (snapshot.hasError) return const Center(child: Text('No se pudo consultar el roster.'));
                  if (!snapshot.hasData) return const Center(
                    child: Text('Consultando roster…'));
                  final search = term.trim().toLowerCase();
                  final roster = snapshot.data!.where((player) {
                    return ['first_name', 'last_name', 'universal_id',
                      'jersey_number', 'primary_position', 'secondary_position']
                      .map((field) => player[field]?.toString() ?? '')
                      .join(' ').toLowerCase().contains(search);
                  }).toList();
                  if (roster.isEmpty) return Center(child: Text(
                    search.isEmpty ? 'Este equipo todavía no tiene peloteros fichados.'
                    : 'No hay peloteros que coincidan con la búsqueda.',
                    style: const TextStyle(color: Colors.white54)));
                  return ListView.builder(
                    itemCount: roster.length,
                    itemBuilder: (context, index) {
                      final p = roster[index];
                      return FutureBuilder<bool>(
                        future: _canRemovePlayer,
                        builder: (context, permission) => Dismissible(
                        key: ValueKey('roster-$teamId-${p['player_id']}'),
                        direction: permission.data == true && !_removalInProgress
                            ? DismissDirection.endToStart
                            : DismissDirection.none,
                        confirmDismiss: (_) => _confirmRemovePlayer(p),
                        background: Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          alignment: Alignment.centerRight,
                          decoration: BoxDecoration(
                            color: const Color(0xFF9E2929),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(mainAxisAlignment: MainAxisAlignment.end,
                            children: [Icon(Icons.person_remove, color: Colors.white),
                              SizedBox(width: 8),
                              Text('Retirar', style: TextStyle(color: Colors.white,
                                fontWeight: FontWeight.bold))]),
                        ),
                        child: Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: const Color(0xFF121B27),
                          borderRadius: BorderRadius.circular(8)),
                        child: InkWell(
                        onTap: () => _showPlayerDetails(p),
                        borderRadius: BorderRadius.circular(8),
                        child: Row(children: [
                          CircleAvatar(backgroundColor: const Color(0xFF0F172A),
                            radius: 16, child: Text('${p['jersey_number'] ?? '00'}',
                              style: const TextStyle(color: Colors.amber, fontSize: 10))),
                          const SizedBox(width: 10),
                          Expanded(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${p['first_name'] ?? ''} ${p['last_name'] ?? ''}',
                                style: const TextStyle(color: Colors.white,
                                  fontWeight: FontWeight.bold, fontSize: 12)),
                              Text('${p['universal_id'] ?? ''} · ${swlPositionLabel(p['primary_position'], p['secondary_position'])}'
                                '${p['is_refuerzo'] == true ? ' · Refuerzo' : ''}',
                                style: const TextStyle(color: Colors.white54, fontSize: 10)),
                            ])),
                          const Icon(Icons.chevron_right,
                            color: Colors.white54, size: 18),
                        ]),
                        ),
                        ),
                        ),
                      );
                    },
                  );
                },
              )),
                ]);
              },
            ),
          ),
        ),
      )),
    );
    try {
      await Navigator.of(context).push(route);
    } finally {
      _rosterChanges = null;
      // The route can still be drawing its exit transition after pop.
      await route.completed;
      changes.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF080D14),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F1722),
        title: TextButton(
          onPressed: _selectedTeamId == null ? null : _openTeamSettings,
          child: Text(_selectedTeamName ?? widget.teamName,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        ),
      ),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(14), children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFF121B27),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.amber)),
            child: InkWell(
              onTap: _selectedTeamId == null ? null : _openTeamSettings,
              child: Row(children: [
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _teams,
                builder: (_, snapshot) => SwlTeamBadge(
                  url: swlTeamLogo(snapshot.data?.where(
                    (team) => team['id']?.toString() == _selectedTeamId,
                  ).firstOrNull),
                  size: 48,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: _selectedTeamId == null ? null : _openTeamSettings,
                    child: Text(_selectedTeamName ?? widget.teamName,
                      style: const TextStyle(color: Colors.white,
                        fontWeight: FontWeight.bold, fontSize: 15))),

                  Text(_selectedProvince ?? widget.teamProvince,
                    style: const TextStyle(color: Colors.white54, fontSize: 11)),
                ])),
            ])),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _selectedTeamId == null ? null : () async {
              final id = _selectedTeamId;
              final teams = await _teams;
              if (!context.mounted || id != _selectedTeamId) return;
              final team = teams.where((row) => row['id'] == id).firstOrNull;
              if (team == null) return;
              await Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => SwlTeamStatsScreen(team: team),
              ));
            },
            icon: const Icon(Icons.insights_outlined),
            label: const Text('Perfil y estadísticas'),
          ),
          OutlinedButton.icon(
            onPressed: _openMyTeams,
            icon: const Icon(Icons.groups_outlined),
            label: const Text('Mis equipos'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _selectedTeamId == null ? null : _openLineupTemplates,
            icon: const Icon(Icons.view_list_outlined),
            label: const Text('Mis alineaciones'),
          ),
          const Text('GESTIÓN DE PELOTEROS', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _selectedTeamId == null ? null : () => _openPlayerAction(true),
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Registrar nuevo pelotero'),
          ),
          const SizedBox(height: 6),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.amber),
            onPressed: _selectedTeamId == null ? null : () => _openPlayerAction(false),
            icon: const Icon(Icons.search, color: Colors.black),
            label: const Text('Buscar y fichar pelotero',
              style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _selectedTeamId == null ? null : _openOfficialRoster,
            icon: const Icon(Icons.badge_outlined),
            label: const Text('Roster oficial'),
          ),
        ]),
      ),
    );
  }
}
