// lib/servicios/notification_service.dart
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flygo_nuevo/app_flavor.dart';
import 'package:flygo_nuevo/servicios/pool_timbre_session_guard.dart';

/// Notificaciones locales con sonido + anti-spam (dedupe + debounce).
/// Requisitos:
/// - android/app/src/main/res/raw/notification.wav (minúsculas; mismo audio que assets/sounds/)
/// - Android 13+: permiso POST_NOTIFICATIONS en el Manifest.
/// Uso:
///   await NotificationService.I.ensureInited();
///   await NotificationService.I.notifyNuevoViaje(
///     viajeId: 'abc123',
///     titulo: 'Nuevo viaje disponible',
///     cuerpo: 'AILA → Bonao • RD$ 4,436.40',
///   );
class NotificationService {
  NotificationService._();
  static final NotificationService I = NotificationService._();

  /// Tap en notificación local (p. ej. chat FCM en foreground). La asigna [FcmService].
  static void Function(String? payload)? notificationTapPayloadHandler;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _inited = false;
  AudioPlayer? _timbrePlayer;
  int _lastPoolOfferSoundMs = 0;
  static const int _poolOfferSoundDebounceMs = 480;

  /// Viajes que el pasajero acaba de crear: nunca timbre en su dispositivo.
  final Set<String> _viajesPropiosSinTimbreMem = <String>{};

  /// Ventana corta tras confirmar pedido (app unificada: evita timbre del pool propio).
  int _suprimirTimbreClienteHastaMs = 0;

  // 🔔 CANALES ANDROID ACTUALIZADOS (SIN RASTRO DE FLYGO)
  static const String _channelId = 'rai_driver_offers_v1'; // ✅ NUEVO ID
  static const String _channelName = 'Viajes disponibles';
  static const String _channelDesc = 'Alertas de nuevos viajes';

  /// Cliente — catálogo Giras por cupos (independiente del timbre del conductor).
  static const String _girasClienteChannelId = 'rai_giras_cupos_cliente_v1';
  static const String _girasClienteChannelName = 'Giras por cupos';
  static const String _girasClienteChannelDesc =
      'Nuevas salidas y avisos del catálogo de giras';

  /// Requisitos:
  /// - Coloca el audio en: android/app/src/main/res/raw/notification.wav  (minúsculas)
  static const String _rawSound = 'notification';

  // Preferencias (anti-spam)
  static const String _kSeenIds = 'notif_seen_ids_v1';
  static const String _kLastTs = 'notif_last_ts_v1';
  static const int _debounceSeconds = 8;

  /// Inicializa plugin + canal con el sonido personalizado (idempotente).
  /// 🔐 Blindado con try/catch para que NUNCA tumbe el arranque de la app.
  Future<void> ensureInited() async {
    if (_inited) return;

    try {
      const initAndroid = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initDarwin = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );

      await _plugin.initialize(
        const InitializationSettings(android: initAndroid, iOS: initDarwin),
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          notificationTapPayloadHandler?.call(response.payload);
        },
      );

      // Canal Android 8+ (con sonido personalizado) - ACTUALIZADO
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: _channelDesc,
          importance: Importance.max,
          playSound: true,
          sound: RawResourceAndroidNotificationSound(_rawSound),
          enableVibration: true,
        ),
      );

      // ⚠️ Canal por defecto para FCM - ACTUALIZADO para coincidir con AndroidManifest
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          'rai_driver_notifications', // ✅ Debe coincidir con AndroidManifest
          'RAI Driver', // ✅ Nombre visible
          description: 'Notificaciones de viajes y chat',
          importance: Importance.high,
          playSound: true,
          sound: RawResourceAndroidNotificationSound(_rawSound),
          enableVibration: true,
        ),
      );

      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          _girasClienteChannelId,
          _girasClienteChannelName,
          description: _girasClienteChannelDesc,
          importance: Importance.high,
          playSound: true,
          sound: RawResourceAndroidNotificationSound(_rawSound),
          enableVibration: true,
        ),
      );

      // Android 13+: pedir permiso si el plugin lo expone
      try {
        await android?.requestNotificationsPermission();
      } catch (_) {
        // ignoramos fallo de permiso
      }

      _inited = true;
    } catch (e, st) {
      debugPrint('Error inicializando NotificationService: $e');
      debugPrint(st.toString());
      // Aunque falle, marcamos como inited para no intentar en bucle
      _inited = true;
    }
  }

  /// Timbre de ofertas del pool: solo APK conductor o sesión taxista explícita.
  static bool get _timbrePoolPermitido => PoolTimbreSessionGuard.timbrePoolPermitido;

  /// Timbre / bandeja Giras por cupos: pasajero o Play unificada.
  static bool get _girasClientePermitido => isPasajeroCapableFlavor;

  /// Marca un viaje como ya notificado para no reproducir timbre de pool
  /// (p. ej. el pasajero acaba de crear su propio pedido).
  Future<void> marcarViajePropioSinTimbre(String viajeId) async {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    _viajesPropiosSinTimbreMem.add(id);
    await ensureInited();
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_kSeenIds) ?? <String>[];
    if (ids.contains(id)) return;
    await _markSeen(
      prefs,
      ids,
      id,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// Antes de escribir en Firestore: el ID ya está reservado; evita carrera con el pool.
  Future<void> prepararViajeClienteSinTimbre(String viajeId) async {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    _viajesPropiosSinTimbreMem.add(id);
    suprimirTimbrePoolCliente();
    await marcarViajePropioSinTimbre(id);
    await stopTimbre();
  }

  /// Silencia timbre de pool en el dispositivo del pasajero (p. ej. al confirmar viaje).
  void suprimirTimbrePoolCliente({
    Duration duracion = const Duration(minutes: 30),
  }) {
    final int hasta =
        DateTime.now().add(duracion).millisecondsSinceEpoch;
    if (hasta > _suprimirTimbreClienteHastaMs) {
      _suprimirTimbreClienteHastaMs = hasta;
    }
  }

  bool _esViajePropioSinTimbre(String viajeId) {
    final String id = viajeId.trim();
    if (id.isEmpty) return false;
    return _viajesPropiosSinTimbreMem.contains(id);
  }

  bool _debeSuprimirTimbreComoCliente() {
    // Mismo teléfono Play unificada: al volver a conductor no aplicar ventana pasajero.
    if (PoolTimbreSessionGuard.timbrePoolPermitido) return false;
    return DateTime.now().millisecondsSinceEpoch < _suprimirTimbreClienteHastaMs;
  }

  /// Al activar sesión conductor (mismo dispositivo tras pedir como pasajero).
  void reanudarTimbrePoolTrasSesionConductor() {
    _suprimirTimbreClienteHastaMs = 0;
  }

  /// Timbre inmediato (app abierta) con el mismo WAV que el canal Android.
  Future<void> _playTimbreAsset({bool pool = false}) async {
    if (pool) {
      if (!_timbrePoolPermitido) return;
      if (_debeSuprimirTimbreComoCliente()) return;
    }
    try {
      _timbrePlayer ??= AudioPlayer();
      await _timbrePlayer!.stop();
      await _timbrePlayer!.setReleaseMode(ReleaseMode.stop);
      // audioplayers antepone `assets/` — no repetir en la ruta.
      await _timbrePlayer!.play(
        AssetSource('sounds/notification.wav'),
      );
    } catch (e, st) {
      debugPrint('Error timbre in-app: $e');
      debugPrint(st.toString());
    }
  }

  /// Detiene cualquier timbre in-app en reproducción.
  Future<void> stopTimbre() async {
    try {
      await _timbrePlayer?.stop();
    } catch (_) {}
  }

  /// Notificación local para mensajes / avisos de contacto del viaje (FCM data).
  Future<void> showTripCommsLocal({
    required String title,
    required String body,
    required String payload,
    bool playSound = true,
  }) async {
    await ensureInited();
    try {
      const darwinDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );
      final androidDetailsBody = AndroidNotificationDetails(
        'rai_driver_notifications',
        'RAI Driver',
        channelDescription: 'Mensajes y avisos del viaje en curso',
        importance: Importance.high,
        priority: Priority.high,
        playSound: playSound,
        sound: playSound
            ? const RawResourceAndroidNotificationSound(_rawSound)
            : null,
        enableVibration: true,
        styleInformation: BigTextStyleInformation(
          body,
          contentTitle: title,
          summaryText: 'RAI',
        ),
      );
      final details = NotificationDetails(
        android: androidDetailsBody,
        iOS: playSound
            ? darwinDetails
            : const DarwinNotificationDetails(
                presentAlert: true,
                presentBadge: true,
                presentSound: false,
              ),
      );
      final int notifId = payload.hashCode & 0x3fffffff;
      debugPrint('[FCM] showTripCommsLocal id=$notifId');
      await _plugin.show(
        notifId,
        title,
        body,
        details,
        payload: payload,
      );
    } catch (e, st) {
      debugPrint('showTripCommsLocal: $e');
      debugPrint(st.toString());
    }
  }

  /// Timbre inmediato para el pool con la pantalla abierta: **no** usa el dedupe
  /// global de SharedPreferences (ese dedupe silenciaba el sonido si el ID ya
  /// había sido notificado antes). La pantalla [ViajeDisponible] evita repeticiones
  /// con `_vistosParaTimbre`.
  Future<void> playPoolOfferSoundInApp() async {
    if (!_timbrePoolPermitido) return;
    if (_debeSuprimirTimbreComoCliente()) return;
    try {
      final int now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastPoolOfferSoundMs < _poolOfferSoundDebounceMs) return;
      _lastPoolOfferSoundMs = now;
      await ensureInited();
      await _playTimbreAsset(pool: true);
    } catch (e, st) {
      debugPrint('playPoolOfferSoundInApp: $e');
      debugPrint(st.toString());
    }
  }

  /// Timbre al abrir el catálogo Giras por cupos (cliente).
  Future<void> playGiraCuposClienteSoundInApp() async {
    if (!_girasClientePermitido) return;
    try {
      await ensureInited();
      await _playTimbreAsset();
    } catch (e, st) {
      debugPrint('playGiraCuposClienteSoundInApp: $e');
      debugPrint(st.toString());
    }
  }

  /// Entrada al catálogo: timbre + resumen solo si hay salidas nuevas para el cliente.
  Future<void> notifyEntradaCatalogoGirasCliente({
    required int salidasVisibles,
    required int salidasNuevas,
  }) async {
    if (!_girasClientePermitido ||
        salidasVisibles < 1 ||
        salidasNuevas < 1) {
      return;
    }
    await ensureInited();
    try {
      await HapticFeedback.mediumImpact();
    } catch (_) {}
    await playGiraCuposClienteSoundInApp();

    final String titulo;
    final String cuerpo;
    titulo = salidasNuevas == 1
        ? 'Nueva salida por cupos'
        : '$salidasNuevas nuevas salidas por cupos';
    cuerpo =
        '$salidasVisibles en el catálogo. Tocá para ver giras, tours y excursiones.';

    await _showGiraCuposClienteLocal(
      notifId: 'entrada_giras_${DateTime.now().millisecondsSinceEpoch}'.hashCode &
          0x7fffffff,
      titulo: titulo,
      cuerpo: cuerpo,
      payload: 'giras_cupos_catalogo',
    );
  }

  /// Nueva salida publicada mientras el cliente está en el catálogo.
  Future<void> notifyGiraCuposCliente({
    required String poolId,
    required String titulo,
    required String cuerpo,
    bool skipSound = false,
  }) async {
    if (!_girasClientePermitido) return;
    await ensureInited();

    if (!skipSound) {
      try {
        await HapticFeedback.lightImpact();
      } catch (_) {}
      await playGiraCuposClienteSoundInApp();
    }

    await _showGiraCuposClienteLocal(
      notifId: poolId.hashCode & 0x7fffffff,
      titulo: titulo,
      cuerpo: cuerpo,
      payload: poolId,
    );
  }

  Future<void> _showGiraCuposClienteLocal({
    required int notifId,
    required String titulo,
    required String cuerpo,
    required String payload,
  }) async {
    try {
      const darwinDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );
      final androidDetails = AndroidNotificationDetails(
        _girasClienteChannelId,
        _girasClienteChannelName,
        channelDescription: _girasClienteChannelDesc,
        importance: Importance.high,
        priority: Priority.high,
        playSound: false,
        enableVibration: true,
        styleInformation: BigTextStyleInformation(
          cuerpo,
          contentTitle: titulo,
          summaryText: 'RAI Driver',
        ),
        category: AndroidNotificationCategory.event,
        ticker: 'Giras por cupos',
      );
      await _plugin.show(
        notifId,
        titulo,
        cuerpo,
        NotificationDetails(android: androidDetails, iOS: darwinDetails),
        payload: payload,
      );
    } catch (e, st) {
      debugPrint('_showGiraCuposClienteLocal: $e');
      debugPrint(st.toString());
    }
  }

  /// Vibración in-app para ofertas nuevas del pool (sin repetir el WAV).
  Future<void> vibratePoolOfferInApp() async {
    try {
      await HapticFeedback.heavyImpact();
      await HapticFeedback.vibrate();
    } catch (e, st) {
      debugPrint('vibratePoolOfferInApp: $e');
      debugPrint(st.toString());
    }
  }

  /// Notifica “nuevo viaje” con sonido, evitando duplicados por ID
  /// y limitando frecuencia a 1 cada [_debounceSeconds] segundos.
  ///
  /// [skipSound]: si es true, no reproduce WAV aquí (p. ej. ya sonó con
  /// [playPoolOfferSoundInApp] en el pool con la pantalla abierta).
  Future<void> notifyNuevoViaje({
    required String viajeId,
    required String titulo,
    required String cuerpo,
    bool skipSound = false,
  }) async {
    if (!_timbrePoolPermitido) return;
    if (_esViajePropioSinTimbre(viajeId)) return;
    if (_debeSuprimirTimbreComoCliente()) {
      skipSound = true;
    }
    await ensureInited();

    final prefs = await SharedPreferences.getInstance();

    // Dedupe por ID
    final ids = prefs.getStringList(_kSeenIds) ?? <String>[];
    if (ids.contains(viajeId)) return;

    // Timbre al instante (primer plano); el debounce solo limita la tarjeta en bandeja.
    if (!skipSound) {
      final int now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastPoolOfferSoundMs < 1500) {
        skipSound = true;
      }
    }
    if (!skipSound) {
      await _playTimbreAsset(pool: true);
    }

    // Debounce temporal (solo notificación visual; el sonido ya sonó arriba)
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final lastMs = prefs.getInt(_kLastTs) ?? 0;
    final diffSec = ((nowMs - lastMs) / 1000).floor();
    if (diffSec < _debounceSeconds) {
      await _markSeen(prefs, ids, viajeId, nowMs);
      return;
    }

    try {
      // Android: sin playSound en la notificación para no duplicar el timbre asset.
      final androidDetails = AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDesc,
        importance: Importance.max,
        priority: Priority.high,
        playSound: false,
        enableVibration: true,
        styleInformation: BigTextStyleInformation(
          cuerpo,
          contentTitle: titulo,
          summaryText: 'RAI Driver',
        ),
        category: AndroidNotificationCategory.event,
        ticker: 'RAI Driver',
      );

      // iOS: sin sonido del sistema (ya va por asset); alerta sí.
      const darwinDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: false,
        presentSound: false,
      );

      final details = NotificationDetails(
        android: androidDetails,
        iOS: darwinDetails,
      );

      // ID estable por viaje
      final notifId = viajeId.hashCode & 0x7fffffff;

      await _plugin.show(
        notifId,
        titulo,
        cuerpo,
        details,
        payload: viajeId,
      );
    } catch (e, st) {
      debugPrint('Error mostrando notificación local: $e');
      debugPrint(st.toString());
    }

    await _markSeen(prefs, ids, viajeId, nowMs);
  }

  /// Prueba manual del tono (no hace dedupe).
  Future<void> testOfferSound() async {
    final ts = DateTime.now().millisecondsSinceEpoch.toString();
    await notifyNuevoViaje(
      viajeId: 'test_$ts',
      titulo: '🔔 Prueba de sonido RAI Driver', // ✅ Actualizado
      cuerpo:
          'Este es el tono RAI Driver (canal $_channelId).', // ✅ Actualizado
    );
  }

  /// Limpia cache de IDs vistos (útil en QA).
  Future<void> clearSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kSeenIds);
    await prefs.remove(_kLastTs);
  }

  // ---- Helpers ----
  Future<void> _markSeen(
    SharedPreferences prefs,
    List<String> ids,
    String viajeId,
    int nowMs,
  ) async {
    ids.add(viajeId);
    // limite a 200 entradas
    if (ids.length > 200) {
      ids.removeRange(0, ids.length - 200);
    }
    await prefs.setStringList(_kSeenIds, ids);
    await prefs.setInt(_kLastTs, nowMs);
  }
}
