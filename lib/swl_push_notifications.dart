import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
  String? _registeredToken;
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
      _foreground = FirebaseMessaging.onMessage.listen(_messages.add);
      _opened = FirebaseMessaging.onMessageOpenedApp.listen(_opens.add);
      _tokenRefresh = FirebaseMessaging.instance.onTokenRefresh.listen((token) {
        registerDevice(token);
      });
      _authChanges = Supabase.instance.client.auth.onAuthStateChange.listen((_) {
        registerCurrentDevice();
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
      return settings.authorizationStatus == AuthorizationStatus.authorized;
    } catch (_) {
      debugPrint('Permiso de notificaciones no disponible.');
      return false;
    }
  }

  Future<RemoteMessage?> initialMessage() async {
    if (!_initialized) return null;
    return FirebaseMessaging.instance.getInitialMessage();
  }

  /// Registers only the signed-in user's own device in LAB. No FCM token is logged.
  Future<void> registerDevice(String token) async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null || token.isEmpty) return;
    try {
      if (defaultTargetPlatform != TargetPlatform.android) return;
      final settings = await FirebaseMessaging.instance.getNotificationSettings();
      if (settings.authorizationStatus != AuthorizationStatus.authorized ||
          client.auth.currentUser?.id != user.id) return;
      await client.rpc('swl_v59_notifications', params: {
        'p_action': 'device', 'p_data': {'token': token},
      }).timeout(const Duration(seconds: 8));
      final previous = _registeredToken;
      _registeredToken = token;
      if (previous != null && previous != token && client.auth.currentUser?.id == user.id) {
        await client.rpc('swl_v59_notifications', params: {
          'p_action': 'revoke_device', 'p_data': {'token': previous},
        }).timeout(const Duration(seconds: 5));
      }
    } catch (_) {
      debugPrint('No se pudo registrar el dispositivo para notificaciones.');
    }
  }

  Future<void> registerCurrentDevice() async {
    if (!_initialized || Supabase.instance.client.auth.currentUser == null) return;
    try {
      final settings = await FirebaseMessaging.instance.getNotificationSettings();
      if (settings.authorizationStatus != AuthorizationStatus.authorized) return;
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await registerDevice(token);
    } catch (error) {
      debugPrint('Token FCM no disponible: $error');
    }
  }

  Future<void> unregisterCurrentDevice() async {
    if (!_initialized) return;
    try {
      final token = _registeredToken ?? await FirebaseMessaging.instance.getToken();
      _registeredToken = null;
      if (token != null && Supabase.instance.client.auth.currentUser != null) {
        await Supabase.instance.client.rpc('swl_v59_notifications', params: {
          'p_action': 'revoke_device', 'p_data': {'token': token},
        }).timeout(const Duration(seconds: 5));
      }
    } catch (_) {
      debugPrint('No se pudo revocar el registro de notificaciones.');
    } finally {
      try {
        await FirebaseMessaging.instance.deleteToken().timeout(const Duration(seconds: 5));
      } catch (_) {
        debugPrint('No se pudo invalidar el token FCM.');
      }
    }
  }

  Future<String?> deviceToken() async {
    if (!_initialized) return null;
    return FirebaseMessaging.instance.getToken();
  }
}
