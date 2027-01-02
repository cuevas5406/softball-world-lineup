import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'swl_push_consent.dart';

/// A push received while the app is backgrounded is handled by Android/FCM.
/// Never call Supabase or write private data from this background isolate.
@pragma('vm:entry-point')
Future<void> swlFirebaseBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

/// Receives FCM messages and registers consented Android devices through SWL.
class SwlPushNotifications {
  SwlPushNotifications._();
  static final instance = SwlPushNotifications._();
  final StreamController<RemoteMessage> _messages =
      StreamController<RemoteMessage>.broadcast();
  Stream<RemoteMessage> get messages => _messages.stream;
  final _opens = StreamController<RemoteMessage>.broadcast();
  Stream<RemoteMessage> get opens => _opens.stream;
  static const _tray = MethodChannel('swl/android_notices');
  final _trayOpens = StreamController<void>.broadcast();
  Stream<void> get trayOpens => _trayOpens.stream;

  bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> _clearTray() async {
    if (_android && await _tray.invokeMethod<bool>('clear') != true) {
      throw StateError('No se pudo cerrar la bandeja de esta sesión.');
    }
  }

  Future<bool> openAndroidNoticeSettings() async {
    if (!_android) return false;
    try {
      return await _tray.invokeMethod<bool>('openSettings') == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> takeTrayOpen() async {
    if (!_android || _suspended) return false;
    final tap = await _tray.invokeMapMethod<String, String>('takeOpen');
    final current = Supabase.instance.client.auth.currentSession;
    return !_suspended && current != null && !current.isExpired && tap != null &&
        tap['session'] == _sessionId() && tap['account'] == current.user.id;
  }

  String? _registeredToken;
  String? _registeredSession;
  bool _suspended = false;
  Future<void> _pending = Future.value();
  Timer? _retry;
  static const _bindingKey = 'swl.push.session.v591';

  String? _sessionId() {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null || session.isExpired) return null;
    return swlPushSessionClaim(session.accessToken);
  }

  bool _accept(RemoteMessage message) => !_suspended &&
      _registeredSession != null && _registeredSession == _sessionId() &&
      message.data['session'] == _registeredSession;

  bool _isInboxRefreshHint(RemoteMessage message) =>
      _accept(message) || (!_suspended &&
          _registeredSession != null && _registeredSession == _sessionId() &&
          message.data['screen'] == 'notifications' &&
          message.data['receipt'] is String);

  Future<void> _serialize(Future<void> Function() work) {
    final task = _pending.then((_) => work());
    _pending = task.catchError((Object _) {});
    return task;
  }
  StreamSubscription<RemoteMessage>? _foreground;
  StreamSubscription<RemoteMessage>? _opened;
  bool _initialized = false;
  StreamSubscription<String>? _tokenRefresh;
  StreamSubscription<AuthState>? _authChanges;

  Future<void>? _initializing;

  Future<void> initialize() => _initializing ??= _initialize();

  Future<void> _cancelSubscriptions() async {
    final subscriptions = [_foreground, _opened, _tokenRefresh, _authChanges];
    _foreground = null;
    _opened = null;
    _tokenRefresh = null;
    _authChanges = null;
    for (final subscription in subscriptions) {
      try {
        await subscription?.cancel();
      } catch (_) {
        debugPrint('No se pudo cancelar una suscripción FCM.');
      }
    }
  }

  Future<void> _initialize() async {
    if (_initialized) return;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(swlFirebaseBackgroundHandler);
      if (_android) {
        _tray.setMethodCallHandler((call) async {
          if (call.method == 'noticeAvailable' && await takeTrayOpen()) {
            _trayOpens.add(null);
          }
        });
      }
      _foreground = FirebaseMessaging.onMessage.where(_isInboxRefreshHint).listen(_messages.add);
      _opened = FirebaseMessaging.onMessageOpenedApp.where(_accept).listen(_opens.add);
      _tokenRefresh = FirebaseMessaging.instance.onTokenRefresh.listen((_) {
        unawaited(registerCurrentDevice());
      });
      _authChanges = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
        if (state.event == AuthChangeEvent.signedIn) _suspended = false;
        if (state.session == null || _registeredSession != _sessionId()) {
          final hadBinding = _registeredSession != null;
          _registeredSession = null;
          if (hadBinding || state.session == null) {
            unawaited(_clearTray().catchError((Object _) {}));
          }
        }
        unawaited(registerCurrentDevice());
      });

      _initialized = true;
    } catch (_) {
      await _cancelSubscriptions();
      _initializing = null;
      debugPrint('FCM no disponible.');
    }
  }

  Future<bool> requestPermission() async {
    if (!_initialized) return false;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true, badge: true, sound: true,
      );
      final granted = settings.authorizationStatus == AuthorizationStatus.authorized;
      if (granted) _suspended = false;
      return granted;
    } catch (_) {
      debugPrint('Permiso de notificaciones no disponible.');
      return false;
    }
  }

  bool _offeringInitialConsent = false;
  static const _initialConsentKey = 'swl.push.initial-consent.v1.';

  /// Do not register a token or persist opt-in unless Android grants permission.
  Future<SwlPushConsentResult> enableCurrentDevice() async {
    if (!_android) return SwlPushConsentResult.unavailable;
    await initialize();
    final session = _sessionId();
    if (!_initialized || session == null) return SwlPushConsentResult.unavailable;
    return swlActivatePushConsent(
      isCurrent: () => _sessionId() == session,
      requestPermission: requestPermission,
      saveConsent: () async {
        final result = await Supabase.instance.client.rpc(
          'swl_v59_notifications',
          params: {'p_action': 'preferences', 'p_data': {'push': true}},
        ).timeout(const Duration(seconds: 10));
        return result is Map && (result['preferences'] as Map?)?['push'] == true;
      },
      registerDevice: () async {
        await registerCurrentDevice();
        return _registeredSession == session;
      },
    );
  }

  /// Offer once per installed app/account. Never confuse a dismissal with
  /// consent, and never carry a prompt across an account/session switch.
  Future<SwlPushConsentResult?> offerInitialConsent(
    Future<bool?> Function() ask,
  ) async {
    if (!_android || !_initialized || _offeringInitialConsent) return null;
    final session = _sessionId();
    final account = Supabase.instance.client.auth.currentUser?.id;
    if (session == null || account == null) return null;
    bool current() => !_suspended && _sessionId() == session &&
        Supabase.instance.client.auth.currentUser?.id == account;
    _offeringInitialConsent = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = '$_initialConsentKey$account';
      if (!current() || prefs.getBool(key) == true) return null;
      final os = await FirebaseMessaging.instance.getNotificationSettings();
      final state = await Supabase.instance.client.rpc(
        'swl_v59_notifications',
        params: {'p_action': 'read', 'p_data': <String, dynamic>{}},
      ).timeout(const Duration(seconds: 10));
      if (!current()) return null;
      final consent = state is Map && (state['preferences'] as Map?)?['push'] == true;
      if (!swlShouldOfferInitialPush(
        alreadyOffered: false,
        osAllowed: os.authorizationStatus == AuthorizationStatus.authorized,
        accountConsent: consent,
      )) {
        await prefs.setBool(key, true);
        return null;
      }
      final choice = await ask();
      if (!current() || choice == null) return null;
      await prefs.setBool(key, true);
      if (!current()) return null;
      if (!choice) return SwlPushConsentResult.later;
      return await enableCurrentDevice();
    } catch (_) {
      debugPrint('SWL: no se pudo comprobar el consentimiento inicial.');
      return null;
    } finally {
      _offeringInitialConsent = false;
    }
  }

  Future<RemoteMessage?> initialMessage() async {
    if (!_initialized) return null;
    final message = await FirebaseMessaging.instance.getInitialMessage();
    return message != null && _accept(message) ? message : null;
  }

  Future<void> registerCurrentDevice() => _serialize(() async {
    if (!_initialized || _suspended || defaultTargetPlatform != TargetPlatform.android) return;
    final session = _sessionId();
    if (session == null) return;
    final messaging = FirebaseMessaging.instance;
    try {
      final settings = await messaging.getNotificationSettings();
      if (_suspended || _sessionId() != session ||
          settings.authorizationStatus != AuthorizationStatus.authorized) return;
      final preferences = await SharedPreferences.getInstance();
      if (preferences.getString(_bindingKey) != session) {
        await _clearTray();
        _registeredSession = null;
        _registeredToken = null;
        await messaging.deleteToken().timeout(const Duration(seconds: 5));
        if (_suspended || _sessionId() != session) return;
        if (!await preferences.setString(_bindingKey, session)) return;
      }
      if (_suspended || _sessionId() != session) return;
      final token = await messaging.getToken().timeout(const Duration(seconds: 8));
      if (token == null || _suspended || _sessionId() != session) return;
      final result = await Supabase.instance.client.rpc('swl_v59_notifications', params: {
        'p_action': 'device',
        'p_data': {'token': token},
      }).timeout(const Duration(seconds: 8));
      if (result is! Map || result['registered'] != true) return;
      if (_suspended || _sessionId() != session) return;
      final current = Supabase.instance.client.auth.currentSession;
      if (current == null || !_android) return;
      final bound = await _tray.invokeMethod<bool>('bind', {
        'session': session, 'account': current.user.id, 'token': token,
      });
      if (bound != true) return;
      if (_suspended || _sessionId() != session) {
        await _clearTray();
        return;
      }
      _registeredToken = token;
      _registeredSession = session;
      _retry?.cancel();
    } on PostgrestException catch (error) {
      if (error.code == '23505') {
        // Force rotation on the next attempt. Do not reassign the remote token.
        final preferences = await SharedPreferences.getInstance();
        await preferences.remove(_bindingKey);
      }
      if (error.code != '42501') _scheduleRetry();
    } catch (_) {
      _scheduleRetry();
    }
  });

  void _scheduleRetry() {
    if (_suspended || _sessionId() == null) return;
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 30), () {
      unawaited(registerCurrentDevice());
    });
  }

  Future<void> unregisterCurrentDevice() async {
    _suspended = true;
    _registeredSession = null; // close the receive gate before any network call
    _retry?.cancel();
    await _clearTray();
    return _serialize(() async {
      await _clearTray();
      if (!_initialized) return;
      final session = _sessionId();
      final token = _registeredToken;
      _registeredToken = null;
      try {
        final preferences = await SharedPreferences.getInstance();
        await preferences.remove(_bindingKey);
        if (token != null && session != null && _sessionId() == session) {
          await Supabase.instance.client.rpc('swl_v59_notifications', params: {
            'p_action': 'revoke_device', 'p_data': {'token': token},
          }).timeout(const Duration(seconds: 5));
        }
      } catch (_) {
        debugPrint('La revocación de sesión no se confirmó.');
      } finally {
        try {
          await FirebaseMessaging.instance.deleteToken().timeout(const Duration(seconds: 5));
        } catch (_) {
          debugPrint('La siguiente sesión deberá rotar el token antes de registrarse.');
        }
      }
    });
  }

  Future<String?> deviceToken() async {
    if (!_initialized) return null;
    return FirebaseMessaging.instance.getToken();
  }
}

/// Routing claim only. The server verifies the signed JWT and session row.
String? swlPushSessionClaim(String jwt) {
  try {
    final raw = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(jwt.split('.')[1]))));
    final claim = (raw as Map)['session_id'];
    return claim is String && claim.isNotEmpty ? claim : null;
  } catch (_) {
    return null;
  }
}
