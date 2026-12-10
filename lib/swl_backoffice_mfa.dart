import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String? _sessionId(Session? session) {
  if (session == null) return null;
  try {
    final payload = session.accessToken.split('.')[1];
    final claims = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(payload))));
    return claims is Map ? claims['session_id'] as String? : null;
  } catch (_) {
    return null;
  }
}

/// Verifies an existing TOTP factor; never enrolls or bypasses server checks.
Future<bool> swlVerifyBackofficeMfa(BuildContext context, SupabaseClient client) async {
  final account = client.auth.currentUser?.id;
  final session = _sessionId(client.auth.currentSession);
  bool sameSession() => context.mounted &&
      client.auth.currentUser?.id == account &&
      _sessionId(client.auth.currentSession) == session;
  if (account == null || session == null) return false;
  try {
    final level = client.auth.mfa.getAuthenticatorAssuranceLevel();
    if (level.currentLevel == AuthenticatorAssuranceLevels.aal2) return true;
    final factors = await client.auth.mfa.listFactors();
    final verified = factors.totp.where((f) => f.status == FactorStatus.verified).toList();
    if (verified.isEmpty || !sameSession()) return false;
    final code = await showDialog<String>(
      context: context,
      builder: (_) => StreamBuilder<AuthState>(
        stream: client.auth.onAuthStateChange,
        builder: (context, snapshot) {
          if (!sameSession() || snapshot.hasError) {
            return AlertDialog(
              content: const Text('La sesión administrativa cambió.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cerrar'),
                ),
              ],
            );
          }
          return const _SwlMfaDialog();
        },
      ),
    );
    if (code == null || !sameSession()) return false;
    final challenge = await client.auth.mfa.challenge(factorId: verified.first.id);
    if (!sameSession()) return false;
    await client.auth.mfa.verify(factorId: verified.first.id, challengeId: challenge.id, code: code);
    return sameSession() &&
      client.auth.mfa.getAuthenticatorAssuranceLevel().currentLevel == AuthenticatorAssuranceLevels.aal2;
  } catch (_) { return false; }
}

/// Keeps administrative content mounted only while this session is authorized.
class SwlBackofficeGate extends StatefulWidget {
  const SwlBackofficeGate({
    super.key,
    required this.scope,
    required this.child,
    this.requestMfa = true,
  });

  final String scope;
  final Widget child;
  final bool requestMfa;

  @override
  State<SwlBackofficeGate> createState() => _SwlBackofficeGateState();
}

class _SwlBackofficeGateState extends State<SwlBackofficeGate>
    with WidgetsBindingObserver {
  final _client = Supabase.instance.client;
  late final String? _account;
  late final String? _session;
  late final StreamSubscription<AuthState> _auth;
  Timer? _timer;
  bool _visible = false;
  bool _failed = false;
  bool _checking = false;
  bool _invalidated = false;
  bool _recheckOnResume = false;
  bool _backgrounded = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _account = _client.auth.currentUser?.id;
    _session = _sessionId(_client.auth.currentSession);
    _auth = _client.auth.onAuthStateChange.listen((change) {
      if (change.event == AuthChangeEvent.signedOut ||
          change.session?.user.id != _account ||
          _sessionId(change.session) != _session) {
        _invalidated = true;
        _hide();
      } else if (!_checking &&
          _client.auth.mfa.getAuthenticatorAssuranceLevel().currentLevel !=
              AuthenticatorAssuranceLevels.aal2) {
        _hide();
      }
    }, onError: (Object _) => _hide());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_check(prompt: widget.requestMfa));
    });
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_visible) unawaited(_check());
    });
  }

  void _hide() {
    _generation++;
    if (mounted) setState(() {
      _visible = false;
      _failed = true;
    });
  }

  Future<void> _check({bool prompt = false}) async {
    if (_checking || _invalidated || _backgrounded) return;
    _checking = true;
    final generation = _generation;
    try {
      if (_account == null || _session == null ||
          (prompt && !await swlVerifyBackofficeMfa(context, _client))) {
        _hide();
        return;
      }
      if (!mounted || _backgrounded || generation != _generation) return;
      final caps = await _client.rpc('swl_pf_backoffice_capabilities')
          .timeout(const Duration(seconds: 5));
      if (!mounted || _backgrounded || generation != _generation) return;
      if (caps is Map && caps[widget.scope] == true &&
          _client.auth.currentUser?.id == _account &&
          _sessionId(_client.auth.currentSession) == _session &&
          _client.auth.mfa.getAuthenticatorAssuranceLevel().currentLevel ==
              AuthenticatorAssuranceLevels.aal2) {
        setState(() {
          _visible = true;
          _failed = false;
        });
      } else {
        _hide();
      }
    } catch (_) {
      if (generation == _generation) _hide();
    } finally {
      _checking = false;
      if (mounted && _recheckOnResume) {
        _recheckOnResume = false;
        unawaited(_check());
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_invalidated) {
      _backgrounded = false;
      if (_checking) {
        _recheckOnResume = true;
      } else {
        unawaited(_check());
      }
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _backgrounded = true;
      if (_visible) _hide();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_auth.cancel());
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_visible) return widget.child;
    final message = _failed
        ? 'Acceso administrativo no confirmado.'
        : 'Verificando acceso administrativo…';
    if (!widget.requestMfa) {
      return AlertDialog(
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Backoffice')),
      body: Center(child: Text(message)),
    );
  }
}

class _SwlMfaDialog extends StatefulWidget {
  const _SwlMfaDialog();
  @override
  State<_SwlMfaDialog> createState() => _SwlMfaDialogState();
}
class _SwlMfaDialogState extends State<_SwlMfaDialog> {
  final _code = TextEditingController();
  @override
  void dispose() { _code.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Verificación administrativa'),
    content: TextField(controller: _code, obscureText: true, maxLength: 6,
      keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Código del autenticador')),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
      FilledButton(onPressed: () {
        final code = _code.text.trim();
        if (RegExp(r'^\d{6}$').hasMatch(code)) Navigator.pop(context, code);
      }, child: const Text('Verificar')),
    ],
  );
}
