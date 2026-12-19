// lib/pantallas/cliente/viaje_en_curso_cliente.dart
// ignore_for_file: avoid_print -- [VIAJE_ACTIVO] / [FINALIZAR]

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugPrint, defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'package:flygo_nuevo/modelo/viaje.dart';
import 'package:flygo_nuevo/widgets/viaje_overlay_error_shield.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';
import 'package:flygo_nuevo/utils/telefono_viaje.dart';
import 'package:flygo_nuevo/utils/calculos/estados.dart';
import 'package:flygo_nuevo/utils/cliente_viaje_data_merge.dart';
import 'package:flygo_nuevo/utils/cliente_viaje_estado_efectivo.dart';
import 'package:flygo_nuevo/utils/metodo_pago_viaje.dart';
import 'package:flygo_nuevo/utils/multiparada_ruta_helper.dart';
import 'package:flygo_nuevo/utils/viaje_navegacion_resolver.dart';
import 'package:flygo_nuevo/widgets/multiparada_navegacion_tarjetas.dart';
import 'package:flygo_nuevo/servicios/finance_config_service.dart';
import 'package:flygo_nuevo/utils/pago_tarjeta_cliente_gate.dart';
import 'package:flygo_nuevo/widgets/rai_pago_tarjeta_panel.dart';
import 'package:flygo_nuevo/widgets/viaje_metodo_pago_selector.dart';
import 'package:flygo_nuevo/widgets/tarjeta_pago_estado_viaje.dart';
import 'package:flygo_nuevo/utils/release_build_flags.dart';
import 'package:flygo_nuevo/widgets/rai_app_bar.dart';
import 'package:flygo_nuevo/servicios/active_trip_service.dart';
import 'package:flygo_nuevo/servicios/cliente_metodo_pago_viaje_ui.dart';
import 'package:flygo_nuevo/servicios/corporativo_taxista_service.dart';
import 'package:flygo_nuevo/servicios/directions_service.dart';
import 'package:flygo_nuevo/servicios/navegacion_externa_launcher.dart';
import 'package:flygo_nuevo/servicios/viajes_repo.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';
import 'package:flygo_nuevo/servicios/rai_local_read_cache.dart';
import 'package:flygo_nuevo/servicios/error_auth_es.dart';
import 'package:flygo_nuevo/utils/chat_viaje_nav.dart';
import 'package:flygo_nuevo/widgets/viaje_chat_mapa_overlay.dart';
import 'package:flygo_nuevo/navegacion/post_viaje_cliente_nav.dart';
import 'package:flygo_nuevo/widgets/cliente_post_viaje_reopen_guard.dart';
import 'package:flygo_nuevo/servicios/distancia_service.dart';
import 'package:flygo_nuevo/servicios/drivers_location_nearby_config.dart';
import 'package:flygo_nuevo/servicios/drivers_location_nearby_repo.dart';
import 'package:flygo_nuevo/servicios/gps_service.dart';
import 'package:flygo_nuevo/widgets/cliente_espera_taxista_panel.dart';
import 'package:flygo_nuevo/widgets/cliente/cliente_espera_turismo_chofer_panel.dart';
import 'package:flygo_nuevo/widgets/cliente_viaje_conductor_asignado_panel.dart';
import 'package:flygo_nuevo/widgets/cliente_viaje_espera_cronometro.dart';
import 'package:flygo_nuevo/widgets/cliente_viaje_live_conductores.dart';
import 'package:flygo_nuevo/widgets/cliente_conductor_top_chip.dart';
import 'package:flygo_nuevo/widgets/cliente_abordo_pin_hero_bar.dart';
import 'package:flygo_nuevo/widgets/mapa_tiempo_real.dart';
import 'package:flygo_nuevo/utils/rai_polyline_bearing.dart';
import 'package:flygo_nuevo/utils/rai_live_marker_animator.dart';
import 'package:flygo_nuevo/widgets/rai_live_driver_map_animator.dart';
import 'package:flygo_nuevo/widgets/rai_map_vehicle_icons.dart';
import 'package:flygo_nuevo/utils/rai_map_presentation.dart';
import 'package:flygo_nuevo/widgets/navegacion_waze_maps_sheet.dart';
import 'package:flygo_nuevo/servicios/pool_timbre_session_guard.dart';
import 'package:flygo_nuevo/servicios/notification_service.dart';
import 'package:flygo_nuevo/servicios/viaje_comunicacion_repo.dart';
import 'package:flygo_nuevo/servicios/asignacion_turismo_repo.dart';
import 'package:flygo_nuevo/widgets/cliente_pantalla_viaje_activo.dart';
import 'package:flygo_nuevo/widgets/viaje_chat_mensajes_en_vivo.dart';
import 'package:flygo_nuevo/utils/transferencia_recaudo_ui.dart';
import 'package:flygo_nuevo/utils/viaje_codigo_verificacion_helper.dart';
import 'package:flygo_nuevo/widgets/viaje_flujo_orientacion.dart';
import 'package:flygo_nuevo/widgets/rai_viaje_en_curso_ui.dart';
import 'package:flygo_nuevo/widgets/cliente_viaje_sheet_policy.dart';
import 'package:flygo_nuevo/widgets/cliente_viaje_fase_navegacion_ui.dart';
import 'package:flygo_nuevo/widgets/cliente_viaje_sheet_scroll_host.dart';
import 'package:flygo_nuevo/widgets/cliente/evidencia_seguridad_pin_button.dart';
import 'package:flygo_nuevo/servicios/calculadora_costos_service.dart';
import 'package:flygo_nuevo/servicios/cliente_evidencia_seguridad_host.dart';

part 'viaje_en_curso_cliente_pin_sync.dart';
part 'viaje_en_curso_cliente_pin_widgets.dart';

// ===== Helpers =====
LatLng _latLng(double lat, double lon) => LatLng(lat, lon);

bool _isValidCoord(double lat, double lon) =>
    lat.isFinite &&
    lon.isFinite &&
    !(lat == 0 && lon == 0) &&
    lat >= -90 &&
    lat <= 90 &&
    lon >= -180 &&
    lon <= 180;

GeoPoint? _geoPointSeguro(Object? raw) {
  if (raw is GeoPoint) return raw;
  if (raw is Map) {
    final lat = raw['latitude'] ?? raw['lat'];
    final lon = raw['longitude'] ?? raw['lng'] ?? raw['lon'];
    if (lat is num && lon is num) {
      return GeoPoint(lat.toDouble(), lon.toDouble());
    }
  }
  return null;
}

String _safeFecha(DateTime? dt) {
  try {
    return dt == null ? '—' : DateFormat('dd/MM/yyyy - HH:mm').format(dt);
  } catch (_) {
    return '—';
  }
}

String _safeMoney(num? n) {
  try {
    return FormatosMoneda.rd((n ?? 0).toDouble());
  } catch (_) {
    return FormatosMoneda.rd(0);
  }
}

/// Barra lineal (evita doble círculo con el diálogo de bloqueo; más actual que el spinner).
Widget _cargaLinealOscura({String? mensaje}) {
  return Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              minHeight: 4,
              color: Colors.greenAccent,
              backgroundColor: Colors.white.withValues(alpha: 0.12),
            ),
          ),
          if (mensaje != null && mensaje.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              mensaje,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white54, fontSize: 13),
            ),
          ],
        ],
      ),
    ),
  );
}

bool _esPermisoDenegadoFirestore(Object? e) {
  if (e is FirebaseException) {
    return e.code == 'permission-denied';
  }
  final String s = e.toString().toLowerCase();
  return s.contains('permission-denied') || s.contains('permission_denied');
}

String _s(Object? x) => x?.toString() ?? '';

double _taxistaHueByEstado(String estado) {
  final String e = EstadosViaje.normalizar(estado);
  if (e == EstadosViaje.aceptado || e == EstadosViaje.enCaminoPickup) {
    return BitmapDescriptor.hueRed;
  }
  if (e == EstadosViaje.aBordo || e == EstadosViaje.enCurso) {
    return BitmapDescriptor.hueOrange;
  }
  return BitmapDescriptor.hueYellow;
}

double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
  const double R = 6371.0;
  final double dLat = (lat2 - lat1) * math.pi / 180.0;
  final double dLon = (lon2 - lon1) * math.pi / 180.0;
  final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1 * math.pi / 180.0) *
          math.cos(lat2 * math.pi / 180.0) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);
  final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  return R * c;
}

/// Firma del documento de viaje para el mapa / UI: ignora campos de alta frecuencia irrelevantes (timestamps, etc.).
String _viajeDocMapUiSig(DocumentSnapshot<Map<String, dynamic>> ds) {
  if (!ds.exists) return '';
  final Map<String, dynamic> d = ds.data() ?? {};
  // ~11 m: marcador del taxista se mueve, pero no reconstruye todo el árbol en cada ping.
  String r4(Object? n) {
    if (n is num && n.isFinite) return n.toStringAsFixed(4);
    return 'x';
  }

  final String est = EstadosViaje.normalizar((d['estado'] ?? '').toString());
  final Object? dLat = d['driverLat'] ?? d['latTaxista'];
  final Object? dLon = d['driverLon'] ?? d['lonTaxista'];
  final String tid = (d['uidTaxista'] ?? d['taxistaId'] ?? '').toString();
  final bool codigoOk = d['codigoVerificado'] == true;
  final bool completado = d['completado'] == true;
  final int wp = (d['waypoints'] is List) ? (d['waypoints'] as List).length : 0;
  final String codPin =
      (d['codigoVerificacion'] ?? d['codigo_verificacion'] ?? '').toString();
  final bool clienteAbordo = d['clienteAbordo'] == true;
  final dynamic exAb = d['extras'];
  final bool clienteAbordoExtras = exAb is Map && exAb['clienteAbordo'] == true;

  return '${ds.id}|$est|${r4(dLat)}|${r4(dLon)}|${r4(d['latCliente'])}|${r4(d['lonCliente'])}|'
      '${r4(d['latDestino'])}|${r4(d['lonDestino'])}|$tid|$codigoOk|$completado|'
      '${d['metodoPago']}|${d['precio']}|$wp|$codPin|${d['multiparadaLegCompletadas']}|${d['multiparadaCompleta']}|'
      '$clienteAbordo|$clienteAbordoExtras|'
      '${d['nombreTaxista']}|${d['telefonoTaxista']}|${d['telefono']}';
}

class ViajeEnCursoCliente extends StatefulWidget {
  /// Cuando es hijo de [ClientePantallaViajeActivo], la espera turismo la resuelve el router.
  final bool delegarEsperaTurismoAlRouter;

  const ViajeEnCursoCliente({
    super.key,
    this.delegarEsperaTurismoAlRouter = false,
  });

  @override
  State<ViajeEnCursoCliente> createState() => _ViajeEnCursoClienteState();
}

class _ViajeEnCursoClienteState extends State<ViajeEnCursoCliente>
    with
        TickerProviderStateMixin,
        WidgetsBindingObserver,
        _ViajeEnCursoClientePinSync,
        _ViajeEnCursoClientePinWidgets {
  /// Pruebas en silla: solo debug/profile con define; nunca en Play Store.
  bool get _simCasa => ReleaseBuildFlags.simCasaEnabled;

  /// Forzar “conductor cerca del pickup” sin GPS real (solo [_simCasa]).
  bool _debugConductorCercaPickup = false;

  GoogleMapController? _map;
  bool _myLoc = false;

  final Map<PolylineId, Polyline> _polylines = {};
  Timer? _routeDebounce;
  Timer? _routeLiveGpsDebounce;
  String _routeLiveGpsSig = '';

  String _lastRouteKey = '';
  String _lastBoundsKey = '';

  /// Último snapshot del viaje para no mostrar pantalla negra si el stream reconecta.
  DocumentSnapshot<Map<String, dynamic>>? _lastViajeUiCache;


  /// Evita avisar dos veces al cliente que el conductor canceló (una por marca de tiempo).
  DateTime? _cancelacionTaxistaAvisada;

  /// Para evitar abrir la pantalla de Factura más de una vez por viaje.
  String _postViajeFlujoIniciadoParaViajeId = '';

  /// Multiparada: destinos ya visitados (solo UI cliente; prefs por viaje).
  int _multiLegCompletadas = 0;
  final Set<int> _clienteMultiNavLegIndices = <int>{};
  bool _clienteOrigenMultiNavAbierto = false;
  String? _clienteMultiNavViajeId;
  String? _multiNavLoadedForViajeId;

  /// Publica la posición del cliente en el documento del viaje (Firestore en vivo).
  StreamSubscription<Position>? _clienteViajePosSub;
  String? _clienteViajePosViajeId;

  /// Evita solapar varias corridas de [_ensureClienteUbicacionEnViaje] (mismo viaje).
  String? _clienteViajeUbicacionEnsuringFor;

  /// Tras fallo de permiso o GPS apagado en este viaje, no reintentar en cada
  /// rebuild del stream; se limpia al [AppLifecycleState.resumed].
  String? _clienteViajeUbicacionPermisoDenegadoViajeId;

  /// Seguimiento automático de cámara al taxista (el usuario puede soltar con gesto en el mapa).
  bool _seguirTaxistaCamara = true;
  DateTime? _ultimoSeguimientoTaxistaMs;
  double? _ultimoSeguimientoTaxLat;
  double? _ultimoSeguimientoTaxLon;
  LatLng? _prevTaxistaMarkerPos;
  double _bearingTaxista = 0;
  static const String _kTaxistaAnimId = 'taxista';
  late final RaiLiveMarkerAnimator _taxistaAnim;
  late final RaiLiveDriverMapAnimator _poolDriverAnim;
  Viaje? _viajeCamaraFollowCache;
  String _estadoCamaraFollowCache = '';

  /// Cámara movida por código (no colapsar/expandir tarjeta como si fuera gesto del usuario).
  int _programmaticCameraDepth = 0;
  Timer? _mapGestureEndDebounce;

  /// Última fase en la que se auto-expandió el sheet (permite re-expandir al cambiar fase).
  String? _sheetAutoExpandFaseClave;

  /// Última fase UI del sheet (pickup vs a bordo) para re-expandir al marcar abordo.
  String? _sheetFaseUiViajeId;
  bool _sheetFaseUiEsAbordo = false;

  /// Tarjeta PIN en fase a bordo: el usuario la pliega/despliega (solo UI).
  bool _pinVerificacionExpandido = false;

  final DraggableScrollableController _viajeSheetCtrl =
      DraggableScrollableController();

  double _sheetExpandedTarget = ClienteViajeSheetPolicy.kInicialFase;

  /// Si el controlador no estaba listo, reintentar en el próximo frame.
  double? _sheetExpandPendienteTarget;

  /// Último gesto manual del usuario sobre el sheet (evita pelear con auto-expand).
  DateTime? _sheetUltimoGestUsuario;
  double? _sheetTamanoPrevio;

  /// Touch/scroll activo: bloquea animateTo programático (causa #1 de touch muerto en device).
  bool _sheetPointerActivo = false;
  bool _sheetScrollArrastrando = false;

  /// Bloquea el mapa al arrastrar el sheet sin [setState] (evita reset del sheet).
  final ValueNotifier<bool> _sheetBloqueaMapaPuntero = ValueNotifier<bool>(false);
  DateTime? _sheetUltimaRecuperacionAtascado;
  String? _sheetUltimoExpandSigProgramado;
  /// Evita encolar trabajo de cámara/ETA en cada tick del stream o rebuild leve.
  String? _streamMapWorkSig;

  /// El cliente bajó la tarjeta para ver el mapa: no re-expandir en rebuilds.
  bool _sheetUsuarioPrefiereMapa = false;

  /// Gesto temporal en mapa (bajar al tocar, subir al soltar) — no bloquea restore.
  bool _sheetMapaGestoActivo = false;
  double? _sheetTargetRestaurarTrasMapa;

  /// Tras desplegar manualmente, no bajar la tarjeta por debajo de esta altura.
  double? _sheetAlturaMinimaUsuario;

  /// Evita re-forzar expand al mismo PIN en cada rebuild.
  String? _sheetPinAbordoExpandSig;

  /// Scroll interno del sheet (compartido con DraggableScrollableSheet).
  ScrollController? _viajeSheetScrollCtrl;

  /// Cache de fase abordo+PIN para callbacks del mapa (se actualiza en build).
  bool _faseAbordoPinUiCache = false;

  /// Snaps vigentes del sheet (para cerrar en el hito más cercano tras arrastrar el handle).
  List<double> _sheetSnapSizesActuales = const <double>[];

  /// ETA taxista → pickup (Directions con tráfico, con fallback).
  String? _pickupEtaTitulo;
  String? _pickupEtaDetalle;
  /// Por defecto minimizado: más mapa libre y el sheet desliza mejor.
  bool _pickupEtaMinimizado = true;
  Timer? _pickupEtaDebounce;
  String _pickupEtaSigPendiente = '';
  DateTime? _pickupEtaUltimoHttp;
  String _pickupEtaSigUltimoHttp = '';

  // Variables para control de auto-centrado y cercanía
  bool _mostrarMensajeCercania = false;
  Timer? _mensajeCercaniaTimer;
  bool? _lastPickupProximity;
  bool _subiendoComprobanteTransfer = false;
  bool _cancelandoViajeCliente = false;
  bool _yendoAlInicio = false;
  bool _salidaAutoSinViajeDisparada = false;
  bool _clienteNavDestinoUsado = false;
  int _clienteNavOrientacionLegDismissed = -1;

  /// Re-asignación turismo tras cancelación del chofer (misma cadencia que [EsperaAsignacionTurismo]).
  Timer? _turismoReasignacionTimer;
  bool _turismoReasignacionEnCurso = false;
  String _turismoReasignacionViajeId = '';
  String? _turismoRedirEsperaViajeId;
  bool _turismoRedirEsperaEnCurso = false;

  /// Último viaje activo visto (para pantalla de cierre cuando `viajeActivoId` ya se limpió en servidor).
  String _lastNonEmptyViajeActivoId = '';
  String _bootstrapViajeIntentadoId = '';
  int _bootstrapViajeUltimoIntentoMs = 0;
  String _viajeDatosOfflineId = '';
  Map<String, dynamic>? _viajeDatosOffline;
  DocumentSnapshot<Map<String, dynamic>>? _viajeCierreDocSnap;
  String? _viajeCierreFetchKey;

  /// Evita abrir dos veces el flujo post-viaje para el mismo id.
  String? _navPostViajeParaId;
  bool _abriendoFlujoPostViaje = false;
  bool _postViajeRequiereAccionManual = false;
  String? _postViajeManualViajeId;
  Map<String, dynamic>? _postViajeManualSemilla;
  Timer? _postViajeTimeoutTimer;

  /// Tras cancelar desde esta pantalla: no abrir factura/post-viaje (solo completados).
  String? _viajeIdCanceladoPorCliente;

  /// Evita bucle irAlInicio ↔ overlay cuando el taxista cancela.
  String? _salidaCierreIniciadaParaViajeId;
  bool _snackCancelConductorMostrado = false;

  // Conductores disponibles (consulta geohash — escala)
  DriversLocationNearbySession? _nearbyDriversSession;
  List<DocumentSnapshot<Map<String, dynamic>>> _driversList = [];

  /// Posición en vivo del conductor asignado (`drivers_location`, más rápida que el doc del viaje).
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
      _assignedDriverLocSub;
  String? _assignedDriverLocUid;
  LatLng? _assignedDriverLivePos;
  double? _assignedDriverLiveHeading;
  String _lastDriversPoolSig = '';
  Map<String, String?> _driverFotoPorUid = <String, String?>{};
  Timer? _fotosDebounce;
  late final AnimationController _radarCtrl;
  late final AnimationController _progresoBrilloCtrl;

  /// Evita spam del snack al volver de Waze/Maps.
  DateTime? _lastClienteNavResumeSnackAt;
  DateTime? _lastClienteGpsSistemaSnackAt;

  /// Tras retomar/remontar overlay, ignorar PopScope espurio un instante.
  bool _suprimirPopScopeAutomatico = true;
  Timer? _popScopeSuprimidoTimer;

  /// Mapa nativo: montar tras el 1.er frame. Si falla (ErrorWidget), reintento auto.
  bool _mapaPermitido = false;
  bool _mapaDesactivadoPorError = false;
  Timer? _mapaAutoRetryTimer;
  int _mapaAutoRetryIntentos = 0;
  static const int _kMapaAutoRetryMax = 6;

  @override
  void initState() {
    super.initState();
    final String vidInicial =
        ActiveTripService.resolverViajeIdClienteParaPausa();
    if (vidInicial.isNotEmpty) {
      _lastNonEmptyViajeActivoId = vidInicial;
      ActiveTripService.registrarViajeOperativoCliente(vidInicial);
    }
    PoolTimbreSessionGuard.activarSesionPasajero();
    NotificationService.I.suprimirTimbrePoolCliente();
    WidgetsBinding.instance.addObserver(this);
    _radarCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
    _progresoBrilloCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
    _taxistaAnim = RaiLiveMarkerAnimator(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
      onTick: () {
        if (!mounted) return;
        setState(() {});
        _actualizarCamaraSeguimientoAnimado();
      },
    );
    _poolDriverAnim = RaiLiveDriverMapAnimator(vsync: this)
      ..onFrame = () {
        if (mounted) setState(() {});
      };
    unawaited(RaiMapVehicleIcons.ensureLoaded().then((_) {
      if (mounted) setState(() {});
    }));
    _enableMyLocation();
    _lastNotifiedState = '';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Mapa entra al siguiente frame (evita setState en build). Si el shield
      // forzó sin mapa o ya falló, la ficha del viaje sigue visible.
      if (ViajeSinMapaScope.of(context)) {
        _marcarMapaFallido(programarReintento: true);
      } else {
        setState(() {
          _mapaPermitido = true;
          _mapaDesactivadoPorError = false;
          _mapaAutoRetryIntentos = 0;
        });
      }
      unawaited(_verificarViajeTerminadoAlAbrirCliente());
      unawaited(_bootstrapViajeClienteAlAbrir());
    });

    _viajeSheetCtrl.addListener(_onViajeSheetUsuarioGest);

    ActiveTripService.markClienteTripScreenMounted();
    final bool retomarActivo = ActiveTripService.retomarClienteEnCurso;
    _suprimirPopScopeAutomatico = true;
    _popScopeSuprimidoTimer = Timer(
      Duration(milliseconds: retomarActivo ? 12000 : 900),
      () {
      if (!mounted) return;
      setState(() => _suprimirPopScopeAutomatico = false);
    },
    );
  }

  void _marcarMapaFallido({bool programarReintento = true}) {
    if (!mounted) return;
    setState(() {
      _mapaDesactivadoPorError = true;
      _mapaPermitido = false;
    });
    if (programarReintento) {
      _programarReintentoMapaAutomatico();
    }
  }

  void _programarReintentoMapaAutomatico({
    Duration delay = const Duration(milliseconds: 1200),
    bool resetIntentos = false,
  }) {
    if (!mounted) return;
    if (resetIntentos) _mapaAutoRetryIntentos = 0;
    if (_mapaAutoRetryIntentos >= _kMapaAutoRetryMax) return;
    _mapaAutoRetryTimer?.cancel();
    _mapaAutoRetryTimer = Timer(delay, () {
      if (!mounted) return;
      _mapaAutoRetryIntentos++;
      setState(() {
        _mapaDesactivadoPorError = false;
        _mapaPermitido = true;
      });
    });
  }

  void _reintentarMapaViajeManual() {
    _mapaAutoRetryTimer?.cancel();
    _mapaAutoRetryIntentos = 0;
    if (!mounted) return;
    setState(() {
      _mapaDesactivadoPorError = false;
      _mapaPermitido = true;
    });
  }

  Future<void> _verificarViajeTerminadoAlAbrirCliente() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null || !mounted) return;
    print('[VIAJE_ACTIVO] cliente en_curso init: verificar si viaje ya cerró');
    try {
      String resolvedViajeId =
          ActiveTripService.resolverViajeIdClienteParaPausa();
      if (resolvedViajeId.isEmpty) {
        resolvedViajeId = _lastNonEmptyViajeActivoId.trim();
      }

      final us = await FirebaseFirestore.instance
          .collection('usuarios')
          .doc(u.uid)
          .get(const GetOptions(source: Source.server));
      final String vidUsuario =
          (us.data()?['viajeActivoId'] ?? '').toString().trim();
      if (resolvedViajeId.isEmpty) {
        resolvedViajeId = vidUsuario;
      }
      if (resolvedViajeId.isNotEmpty) {
        _lastNonEmptyViajeActivoId = resolvedViajeId;
        ActiveTripService.registrarViajeOperativoCliente(resolvedViajeId);
      }

      Map<String, dynamic>? d;
      bool lecturaDenegada = false;

      if (resolvedViajeId.isNotEmpty) {
        try {
        final vs = await FirebaseFirestore.instance
            .collection('viajes')
            .doc(resolvedViajeId)
            .get(const GetOptions(source: Source.server));
        if (vs.exists) d = vs.data();
        } on FirebaseException catch (e) {
          if (_esPermisoDenegadoFirestore(e)) lecturaDenegada = true;
        } catch (e) {
          if (_esPermisoDenegadoFirestore(e)) lecturaDenegada = true;
        }
      }

      if (d == null && resolvedViajeId.isNotEmpty && !lecturaDenegada) {
          for (int i = 0; i < 3; i++) {
            await Future<void>.delayed(Duration(milliseconds: 350 * (i + 1)));
            if (!mounted) return;
            try {
              final DocumentSnapshot<Map<String, dynamic>> retry =
                  await FirebaseFirestore.instance
                      .collection('viajes')
                      .doc(resolvedViajeId)
                      .get(const GetOptions(source: Source.server));
              if (retry.exists) {
                d = retry.data();
                break;
              }
          } catch (e) {
            if (_esPermisoDenegadoFirestore(e)) {
              lecturaDenegada = true;
              break;
            }
          }
        }
      }

      if (lecturaDenegada) {
        print(
          '[VIAJE_ACTIVO] cliente init: lectura viaje limitada, esperar stream',
        );
        return;
      }

      if (d == null || !mounted || resolvedViajeId.isEmpty) {
        if (mounted &&
            resolvedViajeId.isNotEmpty &&
            d == null &&
            !_yendoAlInicio) {
            unawaited(_salirTrasViajeDesaparecido(
              viajeId: resolvedViajeId,
              uid: u.uid,
              origen: 'initDocInexistente',
            ));
          }
        return;
      }

      _manejarViajeCerradoSiCorresponde(
        viajeId: resolvedViajeId,
        uid: u.uid,
        data: d,
        origen: 'init',
      );
    } catch (e) {
      if (_esPermisoDenegadoFirestore(e)) {
        print(
          '[VIAJE_ACTIVO] cliente init: usuarios/viaje limitado, esperar stream',
        );
        return;
      }
      print('[VIAJE_ACTIVO] cliente init check error: $e');
    }
  }



  @override
  void dispose() {
    _mapaAutoRetryTimer?.cancel();
    _map?.dispose();
    _routeDebounce?.cancel();
    _routeLiveGpsDebounce?.cancel();
    _disposeDocWatch();
    _stopClienteUbicacionEnViaje();
    _mensajeCercaniaTimer?.cancel();
    _nearbyDriversSession?.dispose();
    _stopAssignedDriverLiveLocation();
    _fotosDebounce?.cancel();
    _radarCtrl.dispose();
    _progresoBrilloCtrl.dispose();
    _pickupEtaDebounce?.cancel();
    _mapGestureEndDebounce?.cancel();
    _viajeSheetCtrl.removeListener(_onViajeSheetUsuarioGest);
    _viajeSheetCtrl.dispose();
    _taxistaAnim.dispose();
    _poolDriverAnim.dispose();
    _stopTurismoReasignacionTimer();
    _stopClienteViajeSyncPulse();
    _postViajeTimeoutTimer?.cancel();
    _popScopeSuprimidoTimer?.cancel();
    _sheetBloqueaMapaPuntero.dispose();
    WidgetsBinding.instance.removeObserver(this);

    ActiveTripService.markClienteTripScreenUnmounted();
    super.dispose();
  }


  void _syncTaxistaAnimador(Viaje v) {
    if (v.uidTaxista.isEmpty || !_isValidCoord(v.latTaxista, v.lonTaxista)) {
      _taxistaAnim.clear();
      return;
    }
    _syncTaxistaAnimadorDesdePosicion(_latLng(v.latTaxista, v.lonTaxista));
  }

  void _syncTaxistaAnimadorDesdePosicion(
    LatLng target, {
    double? headingGps,
  }) {
    final Viaje? viaje = _viajeCamaraFollowCache;
    final List<LatLng> ruta = _puntosPolylineSnapBearing(
      viaje: viaje,
      posTaxista: target,
    );
    LatLng targetAnim = target;
    if (ruta.length >= 2) {
      final RaiPolylineSnap? snap = RaiPolylineBearing.snapAlongRoute(
        polyline: ruta,
        position: target,
      );
      if (snap != null) {
        targetAnim = snap.position;
        _bearingTaxista = snap.bearing;
      } else {
        _bearingTaxista = RaiMapVehicleIcons.resolverBearing(
          actual: target,
          anterior: _prevTaxistaMarkerPos,
          headingGps: headingGps,
          rutaPolyline: ruta,
          fallback: _bearingTaxista,
        );
      }
    } else {
      _bearingTaxista = RaiMapVehicleIcons.resolverBearing(
        actual: target,
        anterior: _prevTaxistaMarkerPos,
        headingGps: headingGps,
        rutaPolyline: null,
        fallback: _bearingTaxista,
      );
    }
    _prevTaxistaMarkerPos = target;
    _taxistaAnim.syncTargets(
      <String, LatLng>{_kTaxistaAnimId: targetAnim},
      headings: <String, double?>{_kTaxistaAnimId: _bearingTaxista},
    );
  }

  LatLng _posTaxistaAnimada(Viaje v) {
    if (!_isValidCoord(v.latTaxista, v.lonTaxista)) {
      return const LatLng(0, 0);
    }
    final LatLng raw = _latLng(v.latTaxista, v.lonTaxista);
    return _taxistaAnim.position(_kTaxistaAnimId, raw);
  }

  String _uidTaxistaAsignado(Viaje v) {
    final String uid = v.uidTaxista.trim();
    if (uid.isNotEmpty) return uid;
    return v.taxistaId.trim();
  }

  LatLng? _posTaxistaParaMapa(Viaje v) {
    final String uid = _uidTaxistaAsignado(v);
    if (uid.isNotEmpty &&
        uid == (_assignedDriverLocUid ?? '') &&
        _assignedDriverLivePos != null) {
      return _taxistaAnim.position(_kTaxistaAnimId, _assignedDriverLivePos!);
    }
    if (_isValidCoord(v.latTaxista, v.lonTaxista)) {
      return _posTaxistaAnimada(v);
    }
    if (_assignedDriverLivePos != null) {
      return _taxistaAnim.position(_kTaxistaAnimId, _assignedDriverLivePos!);
    }
    return null;
  }

  /// Posición del conductor en mapa (snap + animación); web y nativo usan la misma.
  LatLng? _ubicacionTaxistaGpsSinAnimar(Viaje v) => _posTaxistaParaMapa(v);

  LatLng? _puntoNavegacionMapaCliente(Viaje v, String estadoBase) {
    final bool haciaDestino = _mostrarRutaHaciaDestinoCliente(v) ||
        estadoBase == EstadosViaje.enCurso ||
        estadoBase == EstadosViaje.aBordo;
    if (haciaDestino && _isValidCoord(v.latDestino, v.lonDestino)) {
      return _latLng(v.latDestino, v.lonDestino);
    }
    if (_isValidCoord(v.latCliente, v.lonCliente)) {
      return _latLng(v.latCliente, v.lonCliente);
    }
    return null;
  }

  bool _tienePosTaxistaParaMapa(Viaje v) => _posTaxistaParaMapa(v) != null;

  void _ensureAssignedDriverLiveLocation(Viaje v) {
    final String uid = _uidTaxistaAsignado(v);
    if (uid.isEmpty) {
      _stopAssignedDriverLiveLocation();
      return;
    }
    if (_assignedDriverLocUid == uid && _assignedDriverLocSub != null) {
        return;
    }
    _stopAssignedDriverLiveLocation();
    _assignedDriverLocUid = uid;
    _assignedDriverLocSub = FirebaseFirestore.instance
        .collection('drivers_location')
        .doc(uid)
        .snapshots()
        .listen(
      _onAssignedDriverLocationSnap,
      onError: (_) {},
    );
  }

  void _onAssignedDriverLocationSnap(
    DocumentSnapshot<Map<String, dynamic>> snap,
  ) {
    if (!snap.exists) return;
    final Map<String, dynamic>? data = snap.data();
    if (data == null) return;
    final dynamic rawLoc = data['location'];
    if (rawLoc is! GeoPoint) return;
    final double lat = rawLoc.latitude;
    final double lon = rawLoc.longitude;
    if (!_isValidCoord(lat, lon)) return;
    final LatLng pos = LatLng(lat, lon);
    final double? headingGps = (data['heading'] is num)
        ? (data['heading'] as num).toDouble()
        : null;
    _syncTaxistaAnimadorDesdePosicion(pos, headingGps: headingGps);
    if (!mounted) return;
    setState(() {
      _assignedDriverLivePos = pos;
      _assignedDriverLiveHeading = headingGps;
    });
    final Viaje? v = _viajeCamaraFollowCache;
    if (v != null) {
      _maybeRefreshRutaLiveDesdeGpsLive(v, pos);
      if (_seguirTaxistaCamara) {
        _maybeAnimarCamaraAlTaxista(v, _estadoCamaraFollowCache);
      }
    }
  }

  LatLng? _origenRutaLiveParaViaje(Viaje v) {
    if (_assignedDriverLivePos != null &&
        _uidTaxistaAsignado(v) == (_assignedDriverLocUid ?? '')) {
      return _assignedDriverLivePos;
    }
    if (_isValidCoord(v.latTaxista, v.lonTaxista)) {
      return _latLng(v.latTaxista, v.lonTaxista);
    }
    return null;
  }

  void _programarRefreshRutaLiveGps({
    required String sigPrefix,
    required LatLng livePos,
    required Future<void> Function() draw,
  }) {
    final String sig =
        '$sigPrefix|${livePos.latitude.toStringAsFixed(3)},${livePos.longitude.toStringAsFixed(3)}';
    if (sig == _routeLiveGpsSig) return;
    _routeLiveGpsDebounce?.cancel();
    _routeLiveGpsDebounce = Timer(const Duration(milliseconds: 4200), () {
    if (!mounted) return;
      _routeLiveGpsSig = sig;
      unawaited(draw().then((_) {
        if (mounted) setState(() {});
      }));
    });
  }

  /// Pickup o destino: recalcula polyline activa sin vaciar el resto del mapa.
  void _maybeRefreshRutaLiveDesdeGpsLive(Viaje v, LatLng livePos) {
    final String est = EstadosViaje.normalizar(v.estado);
    final bool fasePickup = est == EstadosViaje.aceptado ||
        est == EstadosViaje.enCaminoPickup;

    if (fasePickup) {
      if (!_isValidCoord(v.latCliente, v.lonCliente)) return;
      _programarRefreshRutaLiveGps(
        sigPrefix: 'pickup',
        livePos: livePos,
        draw: () => _drawRoute(
          livePos,
          _latLng(v.latCliente, v.lonCliente),
          id: 'pickup',
        ),
      );
      return;
    }

    final bool faseDestino = est == EstadosViaje.enCurso ||
        est == EstadosViaje.aBordo;
    if (!faseDestino) return;

    final bool multiEnCurso = _esViajeMultiparada(v) &&
        faseDestino &&
        !_multiparadaRutaCompletaCliente(v);
    if (multiEnCurso) {
      final leg = _destinoMultiActualCliente(v);
      if (leg == null || !_isValidCoord(leg.lat, leg.lon)) return;
      _programarRefreshRutaLiveGps(
        sigPrefix: 'leg',
        livePos: livePos,
        draw: () => _drawRoute(
          livePos,
          _latLng(leg.lat, leg.lon),
          id: 'ruta_leg_actual',
        ),
      );
        return;
      }

    if (!_isValidCoord(v.latDestino, v.lonDestino)) return;
    final List<({double lat, double lon})>? vias =
        _coordsWaypointsValidos(v);
    _programarRefreshRutaLiveGps(
      sigPrefix: 'ruta',
      livePos: livePos,
      draw: () => _drawRoute(
        livePos,
        _latLng(v.latDestino, v.lonDestino),
        id: 'ruta',
        viaIntermediate: vias,
      ),
    );
  }

  void _stopAssignedDriverLiveLocation() {
    unawaited(_assignedDriverLocSub?.cancel());
    _assignedDriverLocSub = null;
    _assignedDriverLocUid = null;
    _assignedDriverLivePos = null;
    _assignedDriverLiveHeading = null;
  }

  Polyline? _polylineActivaPorId(String id) {
    for (final Polyline p in _polylines.values) {
      if (p.polylineId.value == id) return p;
    }
    return null;
  }

  /// Polyline de la fase activa (pickup o ruta al destino), no la más larga al azar.
  List<LatLng> _puntosPolylineSnapBearing({
    Viaje? viaje,
    LatLng? posTaxista,
  }) {
    if (viaje != null) {
      final String est = EstadosViaje.normalizar(viaje.estado);
      final bool fasePickup = est == EstadosViaje.aceptado ||
          est == EstadosViaje.enCaminoPickup;

      if (fasePickup &&
          posTaxista != null &&
          _isValidCoord(viaje.latCliente, viaje.lonCliente)) {
        final Polyline? pickup = _polylineActivaPorId('pickup');
        if (pickup != null && pickup.points.length >= 2) {
          return pickup.points;
        }
        return <LatLng>[
          posTaxista,
          _latLng(viaje.latCliente, viaje.lonCliente),
        ];
      }

      if (_mostrarRutaHaciaDestinoCliente(viaje)) {
        final Polyline? leg = _polylineActivaPorId('ruta_leg_actual');
        if (leg != null && leg.points.length >= 2) return leg.points;
        final Polyline? ruta = _polylineActivaPorId('ruta');
        if (ruta != null && ruta.points.length >= 2) return ruta.points;
      }
    }

    if (viaje != null) {
      final String est = EstadosViaje.normalizar(viaje.estado);
      if (est == EstadosViaje.aBordo || est == EstadosViaje.enCurso) {
        final Polyline? ruta = _polylineActivaPorId('ruta');
        if (ruta != null && ruta.points.length >= 2) return ruta.points;
        final Polyline? leg = _polylineActivaPorId('ruta_leg_actual');
        if (leg != null && leg.points.length >= 2) return leg.points;
      }
    }

    final Polyline? pickup = _polylineActivaPorId('pickup');
    if (pickup != null && pickup.points.length >= 2) return pickup.points;
    final Polyline? preview = _polylineActivaPorId('preview_viaje');
    if (preview != null && preview.points.length >= 2) return preview.points;

    List<LatLng>? mejor;
    int mejorLen = 0;
    for (final Polyline p in _polylines.values) {
      final String id = p.polylineId.value;
      if (id.endsWith('_glow')) continue;
      if (id == 'pickup_live_taxista' ||
          id == 'preview_origen_destino_live' ||
          id == 'preview_viaje') {
        continue;
      }
      if (p.points.length >= 2 && p.points.length > mejorLen) {
        mejorLen = p.points.length;
        mejor = p.points;
      }
    }
    return mejor ?? const <LatLng>[];
  }

  Set<Polyline> _polylinesConPickupEnVivo(Viaje v, LatLng? posTaxista) {
    final Set<Polyline> out = Set<Polyline>.of(_polylines.values);
    final String est = EstadosViaje.normalizar(v.estado);

    final bool yaHayRutaDestino = out.any((Polyline p) {
      final String id = p.polylineId.value;
      return id == 'ruta' ||
          id == 'preview_viaje' ||
          id == 'ruta_leg_actual';
    });
    final bool mostrarPreviewDestino =
        !_mostrarRutaHaciaDestinoCliente(v) &&
            _isValidCoord(v.latCliente, v.lonCliente) &&
            _isValidCoord(v.latDestino, v.lonDestino);
    if (mostrarPreviewDestino && !yaHayRutaDestino) {
      out.add(
        Polyline(
          polylineId: const PolylineId('preview_origen_destino_live'),
          points: <LatLng>[
            _latLng(v.latCliente, v.lonCliente),
            _latLng(v.latDestino, v.lonDestino),
          ],
          color: const Color(0xFF0A0A0A),
          width: 5,
          geodesic: true,
          patterns: <PatternItem>[
            PatternItem.dash(22),
            PatternItem.gap(12),
          ],
          zIndex: 1,
        ),
      );
    }

    final bool fasePickup = posTaxista != null &&
        _isValidCoord(v.latCliente, v.lonCliente) &&
        (est == EstadosViaje.aceptado || est == EstadosViaje.enCaminoPickup);
    if (!fasePickup || posTaxista == null) return out;
    final bool yaHayPickupReal =
        out.any((Polyline p) => p.polylineId.value == 'pickup');
    if (yaHayPickupReal) return out;
    final LatLng taxista = posTaxista;
    out.add(
      Polyline(
        polylineId: const PolylineId('pickup_live_taxista'),
        points: <LatLng>[
          taxista,
          _latLng(v.latCliente, v.lonCliente),
        ],
        color: const Color(0xFF49F18B),
        width: 5,
        geodesic: true,
        patterns: <PatternItem>[
          PatternItem.dash(16),
          PatternItem.gap(10),
        ],
        zIndex: 3,
      ),
    );
    return out;
  }

  double _bearingTaxistaAnimado() {
    return _taxistaAnim.bearing(_kTaxistaAnimId, fallback: _bearingTaxista);
  }

  bool _clienteFacturaPostViajeYaMostrada() {
    return _postViajeFlujoIniciadoParaViajeId.isNotEmpty;
  }

  bool _clienteEnFlujoPostViajeOCompletado() {
    if (_clienteFacturaPostViajeYaMostrada()) return true;
    if (_abriendoFlujoPostViaje || _navPostViajeParaId != null) {
      return true;
    }
    return false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
    print('[VIAJE_ACTIVO] cliente lifecycle resumed');
      ActiveTripService.mantenerOverlayViajeEnShell(
        NavigationService.kOverlayClienteViajeActivo,
      );
      if (_clienteFacturaPostViajeYaMostrada()) {
      ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
      return;
    }
    if (_mapaDesactivadoPorError || !_mapaPermitido) {
      _programarReintentoMapaAutomatico(
        delay: const Duration(milliseconds: 400),
        resetIntentos: true,
      );
    }
    _clienteViajeUbicacionPermisoDenegadoViajeId = null;
      // Al volver de la app taxista: cache→server y PIN sin salir/entrar.
    unawaited(_refrescarViajeActivoClienteResume());
      return;
    }
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      // Mientras cambias a la app taxista, el pulso sigue activo si el SO lo permite.
      final String? vid = _syncPulseViajeId;
      if (vid != null && vid.isNotEmpty) {
        ActiveTripService.registrarViajeOperativoCliente(vid);
        final String? uid = FirebaseAuth.instance.currentUser?.uid;
        if (uid != null && uid.trim().isNotEmpty) {
          unawaited(RaiLocalReadCache.rememberActiveTripId(uid, vid));
        }
        _startClienteViajeSyncPulse(vid, forceRestart: true, rapido: true);
      }
    }
  }

  void _stopClienteUbicacionEnViaje() {
    _clienteViajePosSub?.cancel();
    _clienteViajePosSub = null;
    _clienteViajePosViajeId = null;
    _clienteViajeUbicacionEnsuringFor = null;
    _clienteViajeUbicacionPermisoDenegadoViajeId = null;
  }

  void _maybeSnackActivarGpsSistemaCliente() {
    final DateTime now = DateTime.now();
    if (_lastClienteGpsSistemaSnackAt != null &&
        now.difference(_lastClienteGpsSistemaSnackAt!) <
            const Duration(seconds: 14)) {
      return;
    }
    _lastClienteGpsSistemaSnackAt = now;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Activa la ubicación del teléfono (GPS). Así el conductor puede verte.',
          ),
          duration: const Duration(seconds: 5),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'Ubicación',
            onPressed: () => unawaited(GpsService.openLocationSettings()),
          ),
        ),
      );
    });
  }

  Future<void> _ensureClienteUbicacionEnViaje(String viajeId) async {
    if (_clienteViajePosViajeId == viajeId && _clienteViajePosSub != null) {
      return;
    }
    if (_clienteViajeUbicacionPermisoDenegadoViajeId == viajeId) {
      return;
    }
    if (_clienteViajeUbicacionEnsuringFor == viajeId) {
      return;
    }
    _clienteViajeUbicacionEnsuringFor = viajeId;
    try {
      await _clienteViajePosSub?.cancel();
      _clienteViajePosSub = null;

      // Nunca [Geolocator.requestPermission] aquí: el builder puede re-ejecutar
      // al volver de segundo plano / Waze; solo lectura estabilizada.
      final ({bool serviceEnabled, LocationPermission permission}) snap =
          await GpsService.readServiceAndPermissionStabilizedNoRequest();
      if (!snap.serviceEnabled) {
        _clienteViajeUbicacionPermisoDenegadoViajeId = viajeId;
        _maybeSnackActivarGpsSistemaCliente();
        return;
      }
      final LocationPermission perm = snap.permission;
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        _clienteViajeUbicacionPermisoDenegadoViajeId = viajeId;
        return;
      }

      _clienteViajePosViajeId = viajeId;

      final LocationSettings settings =
          (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
              ? AndroidSettings(
                  accuracy: LocationAccuracy.high,
                  distanceFilter: 8,
                  intervalDuration: const Duration(seconds: 2),
                )
              : const LocationSettings(
                  accuracy: LocationAccuracy.high,
                  distanceFilter: 10,
                );

      final DocumentReference<Map<String, dynamic>> ref =
          FirebaseFirestore.instance.collection('viajes').doc(viajeId);
      _clienteViajePosSub =
          Geolocator.getPositionStream(locationSettings: settings).listen(
        (Position p) async {
          try {
            await ref.set(
              {
                'latCliente': p.latitude,
                'lonCliente': p.longitude,
                'updatedAt': FieldValue.serverTimestamp(),
                'actualizadoEn': FieldValue.serverTimestamp(),
              },
              SetOptions(merge: true),
            );
          } catch (_) {}
        },
        onError: (_) {},
      );
    } finally {
      if (_clienteViajeUbicacionEnsuringFor == viajeId) {
        _clienteViajeUbicacionEnsuringFor = null;
      }
    }
  }

  void _maybeAnimarCamaraAlTaxista(Viaje v, String estadoBase) {
    _viajeCamaraFollowCache = v;
    _estadoCamaraFollowCache = estadoBase;
    _ejecutarSeguimientoCamaraTaxista(v, estadoBase);
  }

  void _actualizarCamaraSeguimientoAnimado() {
    final Viaje? v = _viajeCamaraFollowCache;
    if (v == null) return;
    _ejecutarSeguimientoCamaraTaxista(v, _estadoCamaraFollowCache);
  }

  bool _clienteDebeUsarCamaraNavegacion(Viaje v, String estadoBase) {
    if (!_seguirTaxistaCamara || v.uidTaxista.trim().isEmpty) return false;
    if (estadoBase == EstadosViaje.aceptado ||
        estadoBase == EstadosViaje.enCaminoPickup ||
        estadoBase == EstadosViaje.enCurso) {
      return true;
    }
    if (estadoBase == EstadosViaje.aBordo &&
        _tienePosTaxistaParaMapa(v)) {
      return true;
    }
    return false;
  }

  void _ejecutarSeguimientoCamaraTaxista(Viaje v, String estadoBase) {
    if (!_seguirTaxistaCamara) return;
    final LatLng? taxiLive = _posTaxistaParaMapa(v);
    if (taxiLive == null) return;
    if (v.uidTaxista.isEmpty) return;
    if (!(estadoBase == EstadosViaje.aceptado ||
        estadoBase == EstadosViaje.enCaminoPickup ||
        estadoBase == EstadosViaje.enCurso ||
        estadoBase == EstadosViaje.aBordo)) {
      return;
    }

    final DateTime now = DateTime.now();
    if (_ultimoSeguimientoTaxistaMs != null &&
        now.difference(_ultimoSeguimientoTaxistaMs!) <
            const Duration(milliseconds: 220)) {
      return;
    }

    if (_assignedDriverLivePos != null &&
        _uidTaxistaAsignado(v) == (_assignedDriverLocUid ?? '')) {
      _syncTaxistaAnimadorDesdePosicion(
        _assignedDriverLivePos!,
        headingGps: _assignedDriverLiveHeading,
      );
    } else {
    _syncTaxistaAnimador(v);
    }
    final LatLng taxiPos = taxiLive;

    if (_ultimoSeguimientoTaxLat != null && _ultimoSeguimientoTaxLon != null) {
      final double dKm = _haversineKm(
        _ultimoSeguimientoTaxLat!,
        _ultimoSeguimientoTaxLon!,
        taxiPos.latitude,
        taxiPos.longitude,
      );
      if (dKm < 0.0004) {
        return;
      }
    }

    _ultimoSeguimientoTaxistaMs = now;
    _ultimoSeguimientoTaxLat = taxiPos.latitude;
    _ultimoSeguimientoTaxLon = taxiPos.longitude;

    final GoogleMapController? c = _map;
    if (c == null) return;

    final bool fasePickupCam = estadoBase == EstadosViaje.aceptado ||
        estadoBase == EstadosViaje.enCaminoPickup;
    final bool haciaDestino = !fasePickupCam &&
        (estadoBase == EstadosViaje.enCurso ||
            estadoBase == EstadosViaje.aBordo) &&
        _isValidCoord(v.latDestino, v.lonDestino);

    final List<LatLng> rutaCam = _puntosPolylineSnapBearing(
      viaje: v,
      posTaxista: taxiPos,
    );
    double camBearing = _bearingTaxistaAnimado();
    LatLng camAnchor = taxiPos;
    if (rutaCam.length >= 2) {
      final RaiPolylineSnap? snap = RaiPolylineBearing.snapAlongRoute(
        polyline: rutaCam,
        position: taxiPos,
      );
      if (snap != null) {
        camAnchor = snap.position;
        camBearing = snap.bearing;
      }
    } else if (!haciaDestino && _isValidCoord(v.latCliente, v.lonCliente)) {
      camBearing = Geolocator.bearingBetween(
        taxiPos.latitude,
        taxiPos.longitude,
        v.latCliente,
        v.lonCliente,
      );
    } else if (haciaDestino && _isValidCoord(v.latDestino, v.lonDestino)) {
      camBearing = Geolocator.bearingBetween(
        taxiPos.latitude,
        taxiPos.longitude,
        v.latDestino,
        v.lonDestino,
      );
    }

    final LatLng camTarget = RaiMapPresentation.cameraTargetNavigation(
      vehicle: camAnchor,
      bearingDegrees: camBearing,
      haciaDestino: haciaDestino,
    );

    _programmaticCameraDepth++;
      unawaited(
      RaiMapPresentation.animateNavigationFollow(
        c,
        target: camTarget,
        bearing: camBearing,
        tilt: haciaDestino
            ? RaiMapPresentation.followTiltNavigationTrip
            : RaiMapPresentation.followTiltNavigationPickup,
        zoom: haciaDestino
            ? RaiMapPresentation.followZoomNavigationTrip
            : RaiMapPresentation.followZoomNavigationPickup,
        ).then((_) {}, onError: (_) {
          if (_programmaticCameraDepth > 0) _programmaticCameraDepth--;
        }),
      );
  }

  void _onViajeSheetUsuarioGest() {
    if (!_viajeSheetCtrl.isAttached) return;
    final double size = _viajeSheetCtrl.size;
    final double? prev = _sheetTamanoPrevio;
    _sheetTamanoPrevio = size;
    if (prev != null && (size - prev).abs() > 0.008) {
      _sheetUltimoGestUsuario = DateTime.now();
      final bool bajando = size < prev - 0.006;
      if (bajando) {
        _sheetExpandedTarget = size;
        if (ClienteViajeSheetPolicy.usuarioPrefiereMapaPorTamano(size)) {
          _sheetUsuarioPrefiereMapa = true;
          _sheetExpandPendienteTarget = null;
        }
      } else if (size > _sheetExpandedTarget) {
        _sheetExpandedTarget = size;
      }
      if (ClienteViajeSheetPolicy.usuarioPrefiereMapaPorTamano(size)) {
        _sheetAlturaMinimaUsuario = null;
        _sheetUsuarioPrefiereMapa = true;
      } else if (size >= ClienteViajeSheetPolicy.kContenidoExpandido - 0.04) {
        _sheetUsuarioPrefiereMapa = false;
      }
    }
  }

  /// Colapso por tap en mapa: altura estándar de fase (~48%).
  double _targetColapsoSheetPorTapMapa() =>
      ClienteViajeSheetPolicy.kInicialFase;

  bool _sheetUsuarioInteractuandoAhora() {
    return _sheetPointerActivo || _sheetScrollArrastrando;
  }

  void _marcarSheetArrastrando({required bool activo}) {
    if (activo) {
      _sheetBloqueaMapaPuntero.value = true;
      return;
    }
    _sheetPointerActivo = false;
    _sheetScrollArrastrando = false;
    if (_sheetBloqueaMapaPuntero.value) {
      _sheetBloqueaMapaPuntero.value = false;
    }
  }

  void _finalizarInteraccionSheetUsuario() {
    final bool estabaActivo =
        _sheetPointerActivo || _sheetScrollArrastrando || _sheetBloqueaMapaPuntero.value;
    _marcarSheetArrastrando(activo: false);
    if (!estabaActivo) return;
    if (_viajeSheetCtrl.isAttached) {
      final double size = _viajeSheetCtrl.size;
      if (ClienteViajeSheetPolicy.usuarioPrefiereMapaPorTamano(size)) {
        _sheetUsuarioPrefiereMapa = true;
        _sheetExpandPendienteTarget = null;
      } else if (size >= ClienteViajeSheetPolicy.kContenidoExpandido + 0.10) {
        _sheetUsuarioPrefiereMapa = false;
      }
    }
    _snapSheetAlHitoMasCercano();
  }

  void _snapSheetAlHitoMasCercano() {
    if (!_viajeSheetCtrl.isAttached || _sheetSnapSizesActuales.isEmpty) {
      return;
    }
    final double size = _viajeSheetCtrl.size;
    double nearest = _sheetSnapSizesActuales.first;
    double best = (nearest - size).abs();
    for (final double s in _sheetSnapSizesActuales) {
      final double d = (s - size).abs();
      if (d < best) {
        best = d;
        nearest = s;
      }
    }
    if (best < 0.018) return;
    _viajeSheetCtrl.animateTo(
      nearest,
      duration: ClienteViajeSheetPolicy.kSnapDuration,
      curve: ClienteViajeSheetPolicy.kAnimCurve,
    );
  }

  bool _puedeAnimarSheetProgramatico({required bool forzar}) {
    if (_sheetUsuarioInteractuandoAhora()) return false;
    if (!forzar && _usuarioAcabaDeAjustarSheet()) return false;
    return true;
  }

  bool _usuarioAcabaDeAjustarSheet() {
    final DateTime? t = _sheetUltimoGestUsuario;
    if (t == null) return false;
    final Duration ventana = _sheetFaseUiEsAbordo
        ? const Duration(seconds: 20)
        : const Duration(seconds: 10);
    return DateTime.now().difference(t) < ventana;
  }

  void _colapsarSheetPorTapMapa({double? target}) {
    final DraggableScrollableController ctrl = _sheetCtrlActivoCliente();
    if (!ctrl.isAttached) return;
    if (_sheetUsuarioInteractuandoAhora()) return;
    ctrl.animateTo(
      target ?? _targetColapsoSheetPorTapMapa(),
      duration: ClienteViajeSheetPolicy.kAnimDuration,
      curve: ClienteViajeSheetPolicy.kAnimCurve,
    );
  }

  /// Al explorar el mapa: tarjeta al mínimo (como taxista); al soltar, vuelve a altura de fase.
  void _colapsarSheetPorMapaCliente({
    required double minChildSize,
    required double restaurarTarget,
  }) {
    final DraggableScrollableController ctrl = _viajeSheetCtrl;
    if (!ctrl.isAttached) return;
    if (_sheetUsuarioInteractuandoAhora()) return;
    final double actual = ctrl.size;
    if (actual <= minChildSize + 0.02) return;
    _sheetMapaGestoActivo = true;
    _sheetTargetRestaurarTrasMapa = restaurarTarget;
    unawaited(
      ctrl.animateTo(
        minChildSize,
        duration: ClienteViajeSheetPolicy.kAnimDuration,
        curve: ClienteViajeSheetPolicy.kAnimCurve,
      ),
    );
  }

  void _expandirSheetTrasMapaCliente() {
    final DraggableScrollableController ctrl = _viajeSheetCtrl;
    if (!ctrl.isAttached) return;
    if (!_sheetMapaGestoActivo) return;
    if (_sheetUsuarioInteractuandoAhora()) return;
    final double target = _sheetTargetRestaurarTrasMapa ??
        _sheetExpandedTarget.clamp(
          ClienteViajeSheetPolicy.kMinNormal,
          ClienteViajeSheetPolicy.kMax,
        );
    _sheetMapaGestoActivo = false;
    _sheetTargetRestaurarTrasMapa = null;
    final double actual = ctrl.size;
    if (actual >= target - 0.03) return;
    unawaited(
      ctrl.animateTo(
        target,
        duration: ClienteViajeSheetPolicy.kAnimDuration,
        curve: ClienteViajeSheetPolicy.kAnimCurve,
      ),
    );
    _sheetExpandedTarget = target;
  }

  DraggableScrollableController _sheetCtrlActivoCliente() => _viajeSheetCtrl;

  void _alternarSheetMapaVsContenido() {
    final DraggableScrollableController ctrl = _viajeSheetCtrl;
    if (!ctrl.isAttached) return;
    final double actual = ctrl.size;
    final bool expandir =
        actual < ClienteViajeSheetPolicy.kContenidoExpandido - 0.10;
    final double target = expandir
        ? ClienteViajeSheetPolicy.kContenidoExpandido
        : ClienteViajeSheetPolicy.kInicialFase;
    _sheetUsuarioPrefiereMapa =
        target <= ClienteViajeSheetPolicy.kInicialFase + 0.05;
    _sheetUltimoGestUsuario = DateTime.now();
    ctrl.animateTo(
      target,
      duration: ClienteViajeSheetPolicy.kAnimDuration,
      curve: ClienteViajeSheetPolicy.kAnimCurve,
    );
  }

  /// Al mostrar PIN a bordo: expandir tarjeta casi completa (pago/chat visibles) y
  /// permitir colapsar después hacia abajo para ver el mapa.
  void prepararSheetPinAbordoVisible({
    required String viajeId,
    required String pin,
    bool forzar = false,
  }) {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    final String sig = '$id|${pin.trim()}';
    final bool esPrimeraVezPin = _sheetPinAbordoExpandSig != sig;
    if (!esPrimeraVezPin && !forzar) return;
    _sheetPinAbordoExpandSig = sig;
    if (esPrimeraVezPin || forzar) {
      _pinVerificacionExpandido = true;
    }
    _sheetAlturaMinimaUsuario = null;
    _sheetExpandedTarget = ClienteViajeSheetPolicy.kAbordoSheetInicial;
      WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_sheetUsuarioPrefiereMapa) return;
      _solicitarExpandirSheetCliente(
        target: ClienteViajeSheetPolicy.kAbordoSheetInicial,
        forzar: false,
      );
      final ScrollController? sc = _viajeSheetScrollCtrl;
      if (sc != null && sc.hasClients) {
        sc.jumpTo(0);
      }
    });
  }

  void _solicitarExpandirSheetCliente({
    required double target,
    bool forzar = false,
    int intento = 0,
  }) {
    if (_sheetUsuarioPrefiereMapa &&
        !forzar &&
        target > ClienteViajeSheetPolicy.kInicialFase + 0.02) {
      return;
    }
    _sheetExpandedTarget = target;
    if (!_puedeAnimarSheetProgramatico(forzar: forzar)) {
      _sheetExpandPendienteTarget = target;
      return;
    }

    final DraggableScrollableController ctrl = _sheetCtrlActivoCliente();

    if (!ctrl.isAttached) {
      _sheetExpandPendienteTarget = target;
      if (intento >= ClienteViajeSheetPolicy.kExpandMaxReintentos) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _solicitarExpandirSheetCliente(
            target: target,
            forzar: forzar,
            intento: intento + 1,
          );
        }
      });
      return;
    }

    _sheetExpandPendienteTarget = null;

    final double actual = ctrl.size;
    // No bloquear colapso manual: el piso solo aplica si el usuario está subiendo otra vez.
    final double? piso = _sheetAlturaMinimaUsuario;
    if (piso != null &&
        target > actual + 0.02 &&
        target < piso - 0.03 &&
        actual >= piso - 0.03) {
      return;
    }
    if ((actual - target).abs() < 0.02) return;
    // Solo subir automáticamente: si el usuario desplegó más arriba, no bajar sola.
    if (actual > target + 0.025) {
      if (actual > _sheetExpandedTarget) {
        _sheetExpandedTarget = actual;
      }
      return;
    }

    if (forzar && _faseAbordoPinUiCache) {
      ctrl.jumpTo(target);
      return;
    }

    ctrl.animateTo(
      target,
      duration: ClienteViajeSheetPolicy.kAnimDuration,
      curve: ClienteViajeSheetPolicy.kAnimCurve,
    );
  }

  void _procesarSheetExpandPendiente() {
    if (_sheetUsuarioInteractuandoAhora()) return;
    if (_usuarioAcabaDeAjustarSheet() || _sheetUsuarioPrefiereMapa) {
      _sheetExpandPendienteTarget = null;
      return;
    }
    final double? pendiente = _sheetExpandPendienteTarget;
    if (pendiente == null) return;
    _solicitarExpandirSheetCliente(target: pendiente, forzar: false);
  }

  /// Re-expande tras eventos (taxista más cerca, ETA) — con debounce para no pelear con touch.
  void _intentarRecuperarSheetTrasEvento({bool forzar = false}) {
    if (_sheetUsuarioPrefiereMapa && !forzar) return;
    if (!forzar && _usuarioAcabaDeAjustarSheet()) return;
    if (_sheetUsuarioInteractuandoAhora()) return;
    if (_sheetMapaGestoActivo && !forzar) return;
    final DateTime now = DateTime.now();
    if (!forzar &&
        _sheetUltimaRecuperacionAtascado != null &&
        now.difference(_sheetUltimaRecuperacionAtascado!) <
            const Duration(seconds: 4)) {
      return;
    }
    final double target = _sheetExpandedTarget;
    final DraggableScrollableController ctrl = _sheetCtrlActivoCliente();
    if (!ctrl.isAttached) {
      _sheetExpandPendienteTarget = target;
      return;
    }
    if (ctrl.size < target - 0.035) {
      _sheetUltimaRecuperacionAtascado = now;
      _solicitarExpandirSheetCliente(target: target, forzar: false);
    }
  }

  double? _targetSheetPorFaseCliente({
    required Viaje v,
    required String estadoBase,
    required bool faseAbordoPin,
    required bool codigoVerificado,
    required bool faseEnRuta,
  }) {
    final bool esperandoPool = !v.esTurismo &&
        v.uidTaxista.isEmpty &&
        (estadoBase == EstadosViaje.pendiente ||
            estadoBase == EstadosViaje.pendientePago);
    final bool turismoSinConductor = v.esTurismo &&
        (v.uidTaxista.isEmpty || !v.aceptado);
    final bool fasePickup = v.uidTaxista.isNotEmpty &&
        !faseAbordoPin &&
        !codigoVerificado &&
        (estadoBase == EstadosViaje.aceptado ||
            estadoBase == EstadosViaje.enCaminoPickup);

    if (faseAbordoPin && !codigoVerificado) {
      return ClienteViajeSheetPolicy.kAbordoSheetInicial;
    }
    if (faseEnRuta || fasePickup || esperandoPool || turismoSinConductor) {
      return ClienteViajeSheetPolicy.kInicialFase;
    }
    return null;
  }

  String? _claveFaseSheetCliente({
    required String viajeId,
    required bool faseAbordoPin,
    required bool codigoVerificado,
    required bool faseEnRuta,
    required bool fasePickup,
    required bool esperandoConductor,
  }) {
    if (faseAbordoPin && !codigoVerificado) return '$viajeId|abordo';
    if (faseEnRuta) return '$viajeId|en_curso';
    if (fasePickup) return '$viajeId|pickup';
    if (esperandoConductor) return '$viajeId|espera';
    return null;
  }

  void _expandirSheetTrasMapaInteract({int intento = 0, bool forzar = false}) {
    if (_sheetMapaGestoActivo || forzar) {
      _expandirSheetTrasMapaCliente();
      return;
    }
    if (_sheetUsuarioPrefiereMapa && !forzar) return;
    _solicitarExpandirSheetCliente(
      target: _sheetExpandedTarget,
      forzar: forzar,
      intento: intento,
    );
  }

  /// Auto-expande la tarjeta solo al **cambiar de fase** (espera → pickup → abordo → en curso).
  void _maybeAutoExpandirSheetPorFaseCliente({
    required Viaje v,
    required String estadoBase,
    required bool faseAbordoPin,
    required bool codigoVerificado,
    required bool faseEnRuta,
    required bool fasePickupConductor,
    required bool esperandoConductor,
  }) {
    final double? target = _targetSheetPorFaseCliente(
      v: v,
      estadoBase: estadoBase,
      faseAbordoPin: faseAbordoPin,
      codigoVerificado: codigoVerificado,
      faseEnRuta: faseEnRuta,
    );
    final String? faseClave = _claveFaseSheetCliente(
      viajeId: v.id,
      faseAbordoPin: faseAbordoPin,
      codigoVerificado: codigoVerificado,
      faseEnRuta: faseEnRuta,
      fasePickup: fasePickupConductor,
      esperandoConductor: esperandoConductor,
    );

    if (target == null || faseClave == null) return;

    final bool faseCambio = _sheetAutoExpandFaseClave != faseClave;
    if (!faseCambio) return;

    _sheetAutoExpandFaseClave = faseClave;
    _sheetFaseUiViajeId = v.id;
    _sheetFaseUiEsAbordo = faseAbordoPin;
    _sheetUsuarioPrefiereMapa = false;
    _sheetAlturaMinimaUsuario = null;
    final double autoTarget = faseAbordoPin
        ? ClienteViajeSheetPolicy.kAbordoSheetInicial
        : ClienteViajeSheetPolicy.kInicialFase;
    _sheetExpandedTarget = autoTarget;
    if (faseAbordoPin) {
      _pinVerificacionExpandido = true;
    }

    _solicitarExpandirSheetCliente(
      target: autoTarget,
      forzar: true,
    );

    if (fasePickupConductor &&
        _isValidCoord(v.latTaxista, v.lonTaxista) &&
        !_seguirTaxistaCamara) {
      setState(() => _seguirTaxistaCamara = true);
    }
  }


  List<Widget> _buildClientePagoYDetallesSheetWidgets({
    required Viaje v,
    required Map<String, dynamic> data,
    required String estadoBase,
    required bool codigoVerificado,
  }) {
    return <Widget>[
      _wrapSelectorMetodoPago(
        v: v,
        data: data,
        estadoEfectivo: estadoBase,
      ),
      if (_mostrarAvisoTarjetaPreAbordo(v, estadoBase, data))
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1F2E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.deepPurpleAccent.withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              PagoTarjetaClienteGate.bloqueado
                  ? 'Pago con tarjeta: cuando esté activo, al subir al vehículo y verificar el código '
                      'con el conductor verás el botón para pagar desde la app antes de llegar al destino.'
                  : 'Pago con tarjeta: cuando subas al vehículo y verifiques el código '
                      'con el conductor, verás el botón para pagar desde la app antes de llegar al destino.',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        ),
      if (_mostrarAvisoTransferenciaPreAbordo(v, estadoBase, data))
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1F2E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.amberAccent.withValues(alpha: 0.35),
              ),
            ),
            child: const Text(
              'Pago por transferencia: cuando subas al vehículo verás '
              'la cuenta del conductor para transferir. Al finalizar el viaje '
              'también recibirás el comprobante oficial con los mismos datos.',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        ),
      if (_mostrarDatosTransferenciaCliente(v, estadoBase, data)) ...<Widget>[
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF10231A),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.greenAccent.withValues(alpha: 0.35),
              ),
            ),
            child: const Text(
              'Ya estás a bordo o en camino al destino. '
              'Transferí a la cuenta del conductor abajo y conservá el comprobante. '
              'Al cerrar el viaje verás la factura oficial.',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        ),
        _buildDatosBancarios(
          v,
          _uidTaxistaDelViaje(v, data),
          v.precio,
          data,
        ),
        const SizedBox(height: 16),
      ],
      if (_mostrarPagoTarjetaCliente(
        v,
        estadoBase,
        data,
        codigoVerificado: codigoVerificado,
      )) ...<Widget>[
        const SizedBox(height: 12),
        RaiPagoTarjetaPanel(
          viajeId: v.id,
          viajeData: data,
          montoRd: _montoTotalClienteMostrado(v, data),
          fondoOscuro: true,
          role: 'cliente',
          modoViajeEnCurso: true,
        ),
        const SizedBox(height: 16),
      ] else if (_mostrarTarjetaPagadaCliente(v, estadoBase, data)) ...<Widget>[
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF10231A),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Colors.greenAccent.withValues(alpha: 0.45),
            ),
          ),
          child: const Row(
            children: <Widget>[
              Icon(Icons.check_circle_outline, color: Colors.greenAccent),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Pago con tarjeta confirmado. '
                  'Al finalizar el viaje verás tu recibo.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ] else if (_mostrarPagoEfectivoCliente(
        v,
        estadoBase,
        data,
        codigoVerificado: codigoVerificado,
      )) ...<Widget>[
        const SizedBox(height: 12),
        EfectivoPagoClienteBanner(
          montoRd: v.precio,
          desdeTarjeta: true,
        ),
        const SizedBox(height: 16),
      ],
    ];
  }

  /// A bordo + PIN: bloque de pago (el conductor, llamada y PIN van arriba en el sheet).
  List<Widget> _buildClienteAbordoEssencialWidgets({
    required Viaje v,
    required Map<String, dynamic> data,
    required String estadoBase,
    required bool codigoVerificado,
  }) {
    // El selector vive solo en [_buildClientePagoYDetallesSheetWidgets].
    return <Widget>[
      ..._buildClientePagoYDetallesSheetWidgets(
        v: v,
        data: data,
        estadoBase: estadoBase,
        codigoVerificado: codigoVerificado,
      ),
      const SizedBox(height: 12),
    ];
  }

  List<Widget> _buildClienteAbordoSheetBodyChildren({
    required Viaje v,
    required Map<String, dynamic> data,
    required String estadoBase,
    required String estadoEfectivo,
    required bool panelConductorAsignado,
    required bool mostrarCodigoCliente,
    required bool codigoVerificado,
    required String codigoVerificacion,
    required bool mostrarBotonTocaPinGrande,
    bool omitirPagoEnScroll = false,
    bool conductorCompactoPin = false,
  }) {
    final List<Widget> pagoYDetalles = omitirPagoEnScroll
        ? const <Widget>[]
        : _buildClientePagoYDetallesSheetWidgets(
            v: v,
            data: data,
            estadoBase: estadoBase,
            codigoVerificado: codigoVerificado,
          );

    final String miUidChat =
        FirebaseAuth.instance.currentUser?.uid ?? '';
    final String otroUidChat = _uidTaxistaDelViaje(v, data);

    return <Widget>[
      if (panelConductorAsignado && conductorCompactoPin) ...<Widget>[
        _viajeSheetDivider('Tu conductor'),
        _buildDriverCard(v, soloDatosConductor: true),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _llamarConductorCliente(v),
                icon: const Icon(Icons.phone, size: 18),
                label: const Text('Llamar'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _abrirChatConductorCliente(v),
                icon: const Icon(Icons.chat, size: 18),
                label: const Text('Chat'),
              ),
            ),
          ],
        ),
        if (miUidChat.isNotEmpty && otroUidChat.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          ViajeChatMensajesEnVivo(
            viajeId: v.id,
            miUid: miUidChat,
            otroUid: otroUidChat,
            otroNombre: v.nombreTaxista.isNotEmpty
                ? v.nombreTaxista
                : 'Conductor',
          ),
        ],
        const SizedBox(height: 8),
      ] else if (panelConductorAsignado) ...<Widget>[
        ClienteViajeConductorAsignadoPanel(
          viaje: v,
          estadoBase: estadoEfectivo,
          etaLinea: _lineaEtaPickupCliente(v, estadoEfectivo),
          etaTituloHttp: _pickupEtaTitulo,
          conductorCard: _buildDriverCard(v, soloDatosConductor: true),
          pinAbordo: null,
          onLlamar: () => _llamarConductorCliente(v),
          onWhatsApp: () => _whatsAppConductorCliente(v),
          onChat: () => _abrirChatConductorCliente(v),
          onVerEnMapa: () => _centrarEnTaxista(v),
          onCentrarMapa: _isValidCoord(v.latTaxista, v.lonTaxista)
              ? () => _centrarClienteYTaxista(v)
              : null,
        ),
      ],
      if (mostrarBotonTocaPinGrande && !mostrarCodigoCliente) ...<Widget>[
        const SizedBox(height: 10),
        _buildBotonTocaActualizarViaje(
          viajeId: v.id,
          enEsperaAbordo: false,
        ),
      ],
      if (pagoYDetalles.isNotEmpty) ...pagoYDetalles,
    ];
  }

  /// Handle del sheet (misma idea que taxista: agarre opaco + arrastre suave).
  Widget _viajeSheetHandleCliente({
    bool mostrarHintDeslizar = false,
    required double minSize,
  }) {
    return _wrapZonaArrastreSheet(
      minSize: minSize,
      child: Semantics(
      label: 'Deslizar tarjeta del viaje',
      button: true,
      child: SizedBox(
        width: double.infinity,
        height: (mostrarHintDeslizar ? 72 : 64) +
            ClienteViajeSheetPolicy.kHandleDragOvershoot,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: double.infinity,
              height: 36 + ClienteViajeSheetPolicy.kHandleDragOvershoot,
              child: Center(
                child: Container(
                  width: 48,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Colors.white38,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
            if (mostrarHintDeslizar) ...[
              const SizedBox(height: 6),
              const Text(
                'Deslizá con la barrita gris (no sobre los botones de pago)',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0x6BFFFFFF),
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            const SizedBox(height: 4),
          ],
        ),
      ),
    ),
    );
  }

  /// Zona que mueve el [DraggableScrollableSheet] sin pelear con InkWell del contenido.
  Widget _wrapZonaArrastreSheet({
    required Widget child,
    required double minSize,
    double maxSize = ClienteViajeSheetPolicy.kMax,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (_) {
        _sheetPointerActivo = true;
        _sheetBloqueaMapaPuntero.value = true;
        _sheetUltimoGestUsuario = DateTime.now();
      },
      onVerticalDragUpdate: (DragUpdateDetails details) {
        final DraggableScrollableController ctrl = _viajeSheetCtrl;
        if (!ctrl.isAttached) return;
        _sheetPointerActivo = true;
        _sheetUltimoGestUsuario = DateTime.now();
        final double h = MediaQuery.sizeOf(context).height;
        if (h <= 0) return;
        final double next =
            (ctrl.size - details.delta.dy / h).clamp(minSize, maxSize);
        ctrl.jumpTo(next);
      },
      onVerticalDragEnd: (_) => _finalizarInteraccionSheetUsuario(),
      onVerticalDragCancel: () => _finalizarInteraccionSheetUsuario(),
      child: child,
    );
  }

  void _colapsarSheetPorMapaEnFase({
    required double minChildSize,
    required double restaurarTarget,
  }) {
    _colapsarSheetPorMapaCliente(
      minChildSize: minChildSize,
      restaurarTarget: restaurarTarget,
    );
  }

  Widget _viajeSheetDivider([String label = 'Detalles del viaje']) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Divider(
              color: Colors.white.withValues(alpha: 0.15),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white38,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Divider(
              color: Colors.white.withValues(alpha: 0.15),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildClienteZonaAccionesSticky(
    Viaje v,
    String estadoBase,
    bool cancelarHabilitado, {
    bool compacto = false,
    bool reforzarComunicacionEnSticky = false,
    bool ocultarVolverARai = false,
  }) {
    final bool multiparada = _clienteNavegacionMultiparadaActiva(v, estadoBase);
    final bool mostrarNavDestino = estadoBase == EstadosViaje.enCurso &&
        !multiparada &&
        (_isValidCoord(v.latDestino, v.lonDestino) || _simCasa);
    final bool tieneTaxista = v.uidTaxista.isNotEmpty;
    final String miUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final String nombreCond =
        v.nombreTaxista.isNotEmpty ? v.nombreTaxista : 'Conductor';
    final String telCond =
        v.telefonoTaxista.isNotEmpty ? v.telefonoTaxista : v.telefono.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!EstadosViaje.esTerminal(estadoBase) && !ocultarVolverARai) ...[
          _botonVolverARaiEnPanel(v),
          const SizedBox(height: 10),
        ],
        if (multiparada) ...[
          _bloqueNavegacionMultiparadaCliente(v),
          const SizedBox(height: 10),
        ],
        if (mostrarNavDestino)
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                if (_isValidCoord(v.latDestino, v.lonDestino)) {
                  abrirNavegacionAlDestino(v);
                } else if (_simCasa) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        '[SIM CASA] Sin coords de destino en Firestore: '
                        'usa el mapa o finaliza desde el taxista.',
                      ),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.navigation, color: Colors.black, size: 24),
              label: const Text(
                'NAVEGAR AL DESTINO',
                style: TextStyle(
                  color: Colors.black,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.greenAccent,
                foregroundColor: Colors.black,
                minimumSize: const Size(double.infinity, 56),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
            ),
          ),
        if (tieneTaxista && (!compacto || reforzarComunicacionEnSticky)) ...[
          if (mostrarNavDestino) const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _actionButton(
                  context,
                  icon: Icons.phone,
                  label: 'Llamar',
                  onPressed: () async {
                    final String tc = await _digitosTelefonoConductor(v);
                    if (tc.isEmpty) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Número del conductor no disponible aún. Usa el chat.',
                          ),
                        ),
                      );
                      return;
                    }
                    unawaited(
                        ViajeComunicacionRepo.notificarIntentoComunicacion(
                      viajeId: v.id,
                      tipo: 'llamada',
                    ));
                    await telefonoLaunchUri(telefonoUriLlamada(tc));
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _actionButton(
                  context,
                  icon: Icons.chat_bubble_outline,
                  label: 'WhatsApp',
                  onPressed: () async {
                    final String tc = await _digitosWhatsAppConductor(v);
                    if (tc.isEmpty) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Número del conductor no disponible aún. Usa el chat.',
                          ),
                        ),
                      );
                      return;
                    }
                    unawaited(
                        ViajeComunicacionRepo.notificarIntentoComunicacion(
                      viajeId: v.id,
                      tipo: 'whatsapp',
                    ));
                    const String waMsg = 'Hola, soy tu cliente de RAI.';
                    if (await telefonoLaunchUri(
                        telefonoUriWhatsAppApp(tc, waMsg))) {
                      return;
                    }
                    await telefonoLaunchUri(telefonoUriWhatsAppWeb(tc, waMsg));
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _actionButton(
                  context,
                  icon: Icons.chat,
                  label: 'Chat',
                  onPressed: () {
                    final String uidTx = _uidTaxistaDelViaje(v);
                    final String miUid =
                        FirebaseAuth.instance.currentUser?.uid ?? '';
                    unawaited(ChatViajeNav.abrir(
                      context: context,
                      miUid: miUid,
                      otroUid: uidTx,
                          otroNombre: nombreCond,
                          viajeId: v.id,
                    ));
                  },
                ),
              ),
            ],
          ),
          if (_isValidCoord(v.latTaxista, v.lonTaxista)) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _centrarClienteYTaxista(v),
                    icon: const Icon(Icons.center_focus_strong),
                    label: const Text('Centrar mapa'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _centrarEnTaxista(v),
                    icon: const Icon(Icons.my_location),
                    label: const Text('Ver en vivo'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.greenAccent,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (miUid.isNotEmpty) ...[
            const SizedBox(height: 10),
            ViajeChatMensajesEnVivo(
              viajeId: v.id,
              miUid: miUid,
              otroUid: v.uidTaxista,
              otroNombre: nombreCond,
            ),
          ],
        ],
        if (cancelarHabilitado) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _cancelandoViajeCliente
                  ? null
                  : () => _deleteOrCancelEstricto(v),
              icon: const Icon(Icons.cancel_outlined, size: 20),
              label: Text(
                _cancelandoViajeCliente ? 'Cancelando...' : 'Cancelar viaje',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.redAccent,
                side: const BorderSide(color: Colors.redAccent, width: 1.4),
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<String> _digitosTelefonoConductor(Viaje v) async {
    String raw = telefonoConductorCombinado(
      viajeData: <String, dynamic>{
        'telefonoTaxista': v.telefonoTaxista,
        'telefono': v.telefono,
      },
    );
    if (raw.isEmpty && v.uidTaxista.trim().isNotEmpty) {
      try {
        final DocumentSnapshot<Map<String, dynamic>> snap =
            await FirebaseFirestore.instance
                .collection('usuarios')
                .doc(v.uidTaxista.trim())
                .get();
        raw = telefonoContactoDesdePerfilUsuario(
          snap.data() ?? <String, dynamic>{},
        );
      } catch (_) {}
    }
    return telefonoNormalizarDigitos(raw);
  }

  Future<String> _digitosWhatsAppConductor(Viaje v) async {
    final String desdeViaje = telefonoDesdeSnapshotViajeTaxista(
      <String, dynamic>{
        'telefonoTaxista': v.telefonoTaxista,
        'telefono': v.telefono,
      },
    );
    if (desdeViaje.isNotEmpty) {
      return telefonoNormalizarDigitos(desdeViaje);
    }
    if (v.uidTaxista.trim().isEmpty) return '';
    try {
      final DocumentSnapshot<Map<String, dynamic>> snap =
          await FirebaseFirestore.instance
              .collection('usuarios')
              .doc(v.uidTaxista.trim())
              .get();
      return telefonoNormalizarDigitos(
        telefonoWhatsAppDesdePerfilUsuario(snap.data() ?? <String, dynamic>{}),
      );
    } catch (_) {
      return '';
    }
  }

  Future<void> _llamarConductorCliente(Viaje v) async {
    final String tc = await _digitosTelefonoConductor(v);
    if (tc.isEmpty) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Número del conductor no disponible aún. Usa el chat.',
          ),
        ),
      );
      return;
    }
    unawaited(ViajeComunicacionRepo.notificarIntentoComunicacion(
      viajeId: v.id,
      tipo: 'llamada',
    ));
    await telefonoLaunchUri(telefonoUriLlamada(tc));
  }

  Future<void> _whatsAppConductorCliente(Viaje v) async {
    final String tc = await _digitosWhatsAppConductor(v);
    if (tc.isEmpty) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Número del conductor no disponible aún. Usa el chat.',
          ),
        ),
      );
      return;
    }
    unawaited(ViajeComunicacionRepo.notificarIntentoComunicacion(
      viajeId: v.id,
      tipo: 'whatsapp',
    ));
    const String waMsg = 'Hola, soy tu cliente de RAI.';
    if (await telefonoLaunchUri(telefonoUriWhatsAppApp(tc, waMsg))) {
      return;
    }
    await telefonoLaunchUri(telefonoUriWhatsAppWeb(tc, waMsg));
  }

  void _abrirChatConductorCliente(Viaje v) {
    final String nombreCond =
        v.nombreTaxista.isNotEmpty ? v.nombreTaxista : 'Conductor';
    final String uidTx = _uidTaxistaDelViaje(v);
    final String miUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    unawaited(ChatViajeNav.abrir(
      context: context,
      miUid: miUid,
      otroUid: uidTx,
          otroNombre: nombreCond,
          viajeId: v.id,
    ));
  }

  void _maybeColapsarSheetPickupNav(Viaje v, String estadoBase) {
    _maybeAutoExpandirSheetPorFaseCliente(
      v: v,
      estadoBase: estadoBase,
      faseAbordoPin: EstadosViaje.esAbordo(estadoBase) ||
          _clienteAbordoEnViajeDoc(
            <String, dynamic>{'estado': estadoBase},
            v,
          ),
      codigoVerificado: v.codigoVerificado,
      faseEnRuta: v.codigoVerificado &&
          EstadosViaje.esEnCurso(estadoBase),
      fasePickupConductor: v.uidTaxista.isNotEmpty &&
          !v.codigoVerificado &&
        (estadoBase == EstadosViaje.aceptado ||
              estadoBase == EstadosViaje.enCaminoPickup),
      esperandoConductor:
          _clienteEsperandoChoferEnSheet(v: v, estadoBase: estadoBase),
    );
  }

  void _schedulePickupEtaRefresh(Viaje v, String estadoBase) {
    final bool fase = v.uidTaxista.isNotEmpty &&
        _isValidCoord(v.latTaxista, v.lonTaxista) &&
        _isValidCoord(v.latCliente, v.lonCliente) &&
        (estadoBase == EstadosViaje.aceptado ||
            estadoBase == EstadosViaje.enCaminoPickup);
    if (!fase) {
      _pickupEtaDebounce?.cancel();
      _pickupEtaSigPendiente = '';
      if (_pickupEtaTitulo != null || _pickupEtaDetalle != null) {
        if (mounted) {
          setState(() {
            _pickupEtaTitulo = null;
            _pickupEtaDetalle = null;
            _pickupEtaMinimizado = false;
          });
        }
      }
      return;
    }
    final String sig =
        '${v.latTaxista.toStringAsFixed(4)},${v.lonTaxista.toStringAsFixed(4)}';
    if (sig == _pickupEtaSigPendiente) return;
    _pickupEtaSigPendiente = sig;
    _pickupEtaDebounce?.cancel();
    _pickupEtaDebounce = Timer(const Duration(milliseconds: 1600), () {
      if (!mounted) return;
      unawaited(_fetchPickupEtaHttp(v, sig));
    });
  }

  Future<void> _fetchPickupEtaHttp(Viaje v, String sig) async {
    if (!mounted) return;
    final DateTime now = DateTime.now();
    if (_pickupEtaUltimoHttp != null &&
        now.difference(_pickupEtaUltimoHttp!) < const Duration(seconds: 24) &&
        sig == _pickupEtaSigUltimoHttp) {
      return;
    }
    _pickupEtaUltimoHttp = now;
    _pickupEtaSigUltimoHttp = sig;
    try {
      final DirectionsResult? dir = await DirectionsService.drivingDistanceKm(
        originLat: v.latTaxista,
        originLon: v.lonTaxista,
        destLat: v.latCliente,
        destLon: v.lonCliente,
        withTraffic: true,
        region: 'do',
      );
      if (!mounted) return;
      if (dir != null && dir.seconds > 0) {
        final int min = (dir.seconds / 60).ceil().clamp(1, 240);
        final String kmTxt =
            dir.distanceText ?? '${dir.km.toStringAsFixed(1)} km';
        setState(() {
          _pickupEtaTitulo = 'Tu conductor llega en unos $min min';
          _pickupEtaDetalle =
              dir.durationText != null ? '${dir.durationText} · $kmTxt' : kmTxt;
        });
        _intentarRecuperarSheetTrasEvento();
        return;
      }
    } catch (_) {}
    if (!mounted) return;
    final double km = _haversineKm(
      v.latTaxista,
      v.lonTaxista,
      v.latCliente,
      v.lonCliente,
    );
    final int min = (km / 0.45).ceil().clamp(1, 240);
    setState(() {
      _pickupEtaTitulo = 'Tu conductor llega en unos $min min';
      _pickupEtaDetalle =
          '${km.toStringAsFixed(1)} km aprox. (sin tráfico en vivo)';
    });
    _intentarRecuperarSheetTrasEvento();
  }

  // 🚀 NUEVO: Iniciar escucha de conductores disponibles
  void _startListeningDrivers(
    double pickupLat,
    double pickupLon, {
    String? tipoServicioViaje,
  }) {
    if (_nearbyDriversSession != null) return;

    _nearbyDriversSession = DriversLocationNearbyRepo.createSession(
      initialCenter: LatLng(pickupLat, pickupLon),
      uidCliente: FirebaseAuth.instance.currentUser?.uid,
      tipoServicioViaje: tipoServicioViaje,
      radiusKm: _kRadioKmConductoresMapa,
      maxResultados: DriversLocationNearbyConfig.maxConductoresMapaCliente,
      onUpdate: (DriversLocationNearbyUpdate update) {
        final Viaje? viajePool = _viajeCamaraFollowCache;
        final List<LatLng> rutaPool =
            _puntosPolylineSnapBearing(viaje: viajePool);
        _poolDriverAnim.syncTargets(
          update.conductores,
          rutaPolyline: rutaPool.isEmpty ? null : rutaPool,
        );
        final String sig = update.conductores
            .map(
              (RaiLiveDriverPoint d) =>
                  '${d.uid}:${d.position.latitude.toStringAsFixed(4)},${d.position.longitude.toStringAsFixed(4)}',
            )
            .join('|');
        if (sig == _lastDriversPoolSig) return;
        _lastDriversPoolSig = sig;
        if (mounted) {
          setState(() {
            _driversList = update.docs;
          });
          _schedulePrefetchDriverFotos();
        }
      },
    );
  }

  // 🚀 NUEVO: Detener escucha de conductores
  /// No llamar [setState] síncrono desde el builder del StreamBuilder (al aceptar
  /// el taxista, `esperandoTaxista` pasa a false y esto se invocaba en build → ErrorWidget).
  void _stopListeningDrivers({bool deferSetState = false}) {
    _fotosDebounce?.cancel();
    _fotosDebounce = null;
    _nearbyDriversSession?.dispose();
    _nearbyDriversSession = null;
    _poolDriverAnim.syncTargets(const <RaiLiveDriverPoint>[]);
    _lastDriversPoolSig = '';
    void clear() {
      if (!mounted) return;
      setState(() {
        _driversList = [];
        _driverFotoPorUid = <String, String?>{};
      });
    }

    if (!mounted) return;
    if (deferSetState) {
      WidgetsBinding.instance.addPostFrameCallback((_) => clear());
    } else {
      clear();
    }
  }

  void _schedulePrefetchDriverFotos() {
    _fotosDebounce?.cancel();
    _fotosDebounce =
        Timer(const Duration(milliseconds: 500), _prefetchDriverFotos);
  }

  Future<void> _prefetchDriverFotos() async {
    if (!mounted) return;
    final List<DocumentSnapshot<Map<String, dynamic>>> docs =
        List<DocumentSnapshot<Map<String, dynamic>>>.from(_driversList);
    if (docs.isEmpty) {
      if (mounted) setState(() => _driverFotoPorUid = <String, String?>{});
      return;
    }
    final List<String> ids = docs
        .map((DocumentSnapshot<Map<String, dynamic>> d) => d.id)
        .take(14)
        .toList(growable: false);
    final Map<String, String?> next = <String, String?>{};
    for (int i = 0; i < ids.length; i += 4) {
      final List<String> chunk =
          ids.sublist(i, i + 4 > ids.length ? ids.length : i + 4);
      await Future.wait(chunk.map((String uid) async {
        try {
          final DocumentSnapshot<Map<String, dynamic>> s =
              await FirebaseFirestore.instance
                  .collection('usuarios')
                  .doc(uid)
                  .get();
          final String? url = s.data()?['fotoUrl']?.toString();
          if (url != null && url.isNotEmpty) {
            next[uid] = url;
          }
        } catch (_) {}
      }));
      if (!mounted) return;
    }
    if (!mounted) return;
    setState(() => _driverFotoPorUid = next);
  }

  /// Lista UI «cerca del pickup» (metros / chips).
  static const double _kRadioKmConductoresCerca = 20;

  /// Marcadores en mapa + consulta Firestore (cobertura regional / país).
  static const double _kRadioKmConductoresMapa =
      DriversLocationNearbyConfig.radioKmMapaCliente;

  List<DocumentSnapshot<Map<String, dynamic>>> _conductoresCercaPickup(
    Viaje v,
  ) {
    if (!_isValidCoord(v.latCliente, v.lonCliente)) {
      return const <DocumentSnapshot<Map<String, dynamic>>>[];
    }
    final List<DocumentSnapshot<Map<String, dynamic>>> near =
        <DocumentSnapshot<Map<String, dynamic>>>[];
    for (final DocumentSnapshot<Map<String, dynamic>> d in _driversList) {
      final Map<String, dynamic>? data = d.data();
      if (data == null) continue;
      if (data['tracking'] != true && data['online'] != true) continue;
      final GeoPoint? gp = _geoPointSeguro(data['location']);
      if (gp == null) continue;
      if (!_isValidCoord(gp.latitude, gp.longitude)) continue;
      final double km = DistanciaService.calcularDistancia(
        v.latCliente,
        v.lonCliente,
        gp.latitude,
        gp.longitude,
      );
      if (km <= _kRadioKmConductoresCerca) near.add(d);
    }
    return conductoresOrdenadosPorPickup(
      near,
      pickupLat: v.latCliente,
      pickupLon: v.lonCliente,
    );
  }

  Widget _radarSearchingOverlay() {
    return IgnorePointer(
      child: Center(
        child: SizedBox(
          width: 320,
          height: 320,
          child: AnimatedBuilder(
            animation: _radarCtrl,
            builder: (context, _) {
              final double t = _radarCtrl.value;
              Widget pulse(double phase, double baseSize, Color color) {
                final double p = (t + phase) % 1.0;
                final double size = baseSize + (180 * p);
                final double opacity = (1.0 - p) * 0.28;
                final Color waveColor = Color.lerp(
                      color,
                      Colors.purpleAccent,
                      (math.sin((t + phase) * math.pi * 2) + 1) / 2,
                    ) ??
                    color;
                return Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: waveColor.withValues(alpha: opacity),
                    border: Border.all(
                      color: waveColor.withValues(alpha: opacity + 0.06),
                      width: 1.2,
                    ),
                  ),
                );
              }

              return Stack(
                alignment: Alignment.center,
                children: [
                  pulse(0.00, 78, Colors.greenAccent),
                  pulse(0.33, 68, Colors.lightBlueAccent),
                  pulse(0.66, 58, Colors.greenAccent),
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.75),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.greenAccent, width: 1.6),
                    ),
                    child: const Icon(
                      Icons.local_taxi,
                      color: Colors.greenAccent,
                      size: 36,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _enableMyLocation() async {
    // Solo lectura: el permiso se gestiona en bootstrap / solicitar viaje.
    final ({bool serviceEnabled, LocationPermission permission}) snap =
        await GpsService.readServiceAndPermissionStabilizedNoRequest();
    if (!mounted) return;
    if (!snap.serviceEnabled) {
      setState(() => _myLoc = false);
      _maybeSnackActivarGpsSistemaCliente();
      return;
    }
    final LocationPermission p = snap.permission;
    final bool denied = (p == LocationPermission.denied ||
        p == LocationPermission.deniedForever);
    setState(() => _myLoc = !denied);
  }

  // Navegación externa
  String _fmtCoord(double v) => v.toStringAsFixed(6);

  Future<bool> _tryLaunch(Uri uri, {bool preferExternalApp = true}) async {
    try {
      if (kIsWeb) {
        if (uri.scheme != 'http' && uri.scheme != 'https') return false;
        return await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
          webOnlyWindowName: '_blank',
        );
      }
      final bool ok1 = await launchUrl(
        uri,
        mode: preferExternalApp
            ? LaunchMode.externalApplication
            : LaunchMode.platformDefault,
      );
      if (ok1) return true;

      final bool ok2 = await launchUrl(uri, mode: LaunchMode.platformDefault);
      if (ok2) return true;

      if (uri.scheme.startsWith('http')) {
        final bool ok3 =
            await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (ok3) return true;
      }
    } catch (_) {}
    return false;
  }

  void _avisarDestinoSinCoordenadas() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'El destino no tiene coordenadas válidas. '
          'Selecciona un destino en el mapa antes de navegar.',
        ),
        duration: Duration(seconds: 4),
      ),
    );
  }

  Future<void> _openGoogleMapsTo(double lat, double lon,
      {String? label}) async {
    if (!_isValidCoord(lat, lon)) {
      _avisarDestinoSinCoordenadas();
      return;
    }
    final String la = _fmtCoord(lat), lo = _fmtCoord(lon);
    final String qLabel = (label == null || label.trim().isEmpty)
        ? '$la,$lo'
        : Uri.encodeComponent('$la,$lo($label)');
    final Uri web = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$la,$lo&travelmode=driving');

    if (kIsWeb) {
      await _tryLaunch(web);
      return;
    }

    final Uri navIntent = Uri(
      scheme: 'google.navigation',
      queryParameters: {'q': '$la,$lo', 'mode': 'd'},
    );
    final Uri geoIntent = Uri.parse('geo:$la,$lo?q=$qLabel');

    if (await _tryLaunch(navIntent)) return;
    if (await _tryLaunch(geoIntent)) return;
    await _tryLaunch(web, preferExternalApp: false);
  }

  Future<void> _openWazeTo(double lat, double lon) async {
    if (!NavegacionExternaLauncher.coordsValidas(lat, lon)) {
      _avisarDestinoSinCoordenadas();
      return;
    }
    await NavegacionExternaLauncher.abrirWazeDestino(lat, lon);
  }

  /// Abre Google Maps en el punto del conductor (vista / marcador), sin forzar ruta en la app RAI.
  Future<void> _openGoogleMapsVerUbicacionConductor(
      double lat, double lon) async {
    final String la = _fmtCoord(lat), lo = _fmtCoord(lon);
    final Uri mapsSearch = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$la,$lo',
    );
    if (kIsWeb) {
      await _tryLaunch(mapsSearch);
      return;
    }
    final Uri geoIntent = Uri.parse('geo:$la,$lo');
    if (await _tryLaunch(geoIntent)) return;
    await _tryLaunch(mapsSearch, preferExternalApp: false);
  }

  Future<void> abrirNavegacionAlDestino(Viaje v) async {
    final destRes = ViajeNavegacionResolver.destino(v);
    if (destRes == null) {
      _avisarDestinoSinCoordenadas();
      return;
    }
    final double destLat = destRes.lat;
    final double destLon = destRes.lon;
    if (!mounted) return;
    _marcarClienteNavOrientacionOk();

    final origenRes = ViajeNavegacionResolver.origen(v);
    final double origenLat = origenRes?.lat ?? v.latCliente;
    final double origenLon = origenRes?.lon ?? v.lonCliente;

    final List<({double lat, double lon, String label})> paradas =
        _paradasIntermediasResueltas(v);
    final bool multi =
        paradas.isNotEmpty && _isValidCoord(origenLat, origenLon);

    if (multi) {
      await showNavegacionWazeMapsSheet(
        context,
        title: 'Navegar ruta con paradas',
        addressLine: '${v.origen} → ${paradas.length} parada(s) → ${v.destino}',
        tieneCoords: true,
        footerHint:
            'Google Maps abre la ruta completa. Waze navega al destino final.',
        onWaze: () => unawaited(_openWazeTo(destLat, destLon)),
        onMaps: () => unawaited(
          NavegacionExternaLauncher.abrirGoogleMapsRutaConParadas(
            origenLat: origenLat,
            origenLon: origenLon,
            destinoLat: destLat,
            destinoLon: destLon,
            paradas: paradas
                .map((p) => (lat: p.lat, lon: p.lon))
                .toList(growable: false),
          ),
        ),
      );
      return;
    }

    await showNavegacionWazeMapsSheet(
      context,
      title: 'Navegar al destino',
      addressLine: v.destino.trim().isNotEmpty ? 'Destino: ${v.destino}' : null,
      tieneCoords: true,
      gpsCoordinatesLine: 'GPS: ${_fmtCoord(destLat)}, ${_fmtCoord(destLon)}',
      footerHint: 'Elige Waze o Google Maps.',
      onWaze: () => unawaited(_openWazeTo(destLat, destLon)),
      onMaps: () => unawaited(
        _openGoogleMapsTo(destLat, destLon, label: v.destino),
      ),
    );
  }

  // ===== Centrar cámara en el taxista =====
  Future<void> _centrarEnTaxista(Viaje v) async {
    if (!mounted) return;
    final GoogleMapController? mapRef = _map;
    if (mapRef == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cargando mapa... intenta de nuevo.')),
      );
      return;
    }

    if (!_isValidCoord(v.latTaxista, v.lonTaxista)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Esperando ubicación GPS del conductor en tiempo real.'),
        ),
      );
      return;
    }

    setState(() => _seguirTaxistaCamara = true);
    _programmaticCameraDepth++;
    try {
      await mapRef.animateCamera(CameraUpdate.newLatLngZoom(
        LatLng(v.latTaxista, v.lonTaxista),
        16,
      ));
      _colapsarSheetPorTapMapa();
      HapticFeedback.lightImpact();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 2),
            content: Text('Seguimiento en vivo activado'),
          ),
        );
    } catch (_) {
      if (_programmaticCameraDepth > 0) _programmaticCameraDepth--;
    }
  }

  Future<void> _centrarClienteYTaxista(Viaje v) async {
    final GoogleMapController? mapRef = _map;
    if (mapRef == null) return;
    if (!_isValidCoord(v.latCliente, v.lonCliente) ||
        !_isValidCoord(v.latTaxista, v.lonTaxista)) {
      await _fitBoundsFor(v);
      return;
    }
    final LatLng a = LatLng(v.latCliente, v.lonCliente);
    final LatLng b = LatLng(v.latTaxista, v.lonTaxista);
    final LatLngBounds bounds = LatLngBounds(
      southwest: LatLng(
        math.min(a.latitude, b.latitude),
        math.min(a.longitude, b.longitude),
      ),
      northeast: LatLng(
        math.max(a.latitude, b.latitude),
        math.max(a.longitude, b.longitude),
      ),
    );
    try {
      _programmaticCameraDepth++;
      await mapRef.animateCamera(CameraUpdate.newLatLngBounds(bounds, 90));
    } catch (_) {
      if (_programmaticCameraDepth > 0) _programmaticCameraDepth--;
      await _fitBoundsFor(v);
    }
  }

  String _normEstadoViaje(Viaje v) {
    return EstadosViaje.normalizar(
      v.estado.isNotEmpty
          ? v.estado
          : (v.completado
              ? EstadosViaje.completado
              : (v.aceptado ? EstadosViaje.aceptado : EstadosViaje.pendiente)),
    );
  }

  bool _esViajeMultiparada(Viaje v) =>
      MultiparadaRutaHelper.esViajeMultiparada(_viajeDocMultiparada(v));



  Map<String, dynamic> _viajeDocMultiparada(Viaje v) =>
      ViajeNavegacionResolver.documento(v);

  Map<String, dynamic> _viajeDocNavegacion(Viaje v) => _viajeDocMultiparada(v);

  List<({double lat, double lon, String label})> _paradasIntermediasResueltas(
    Viaje v,
  ) {
    return MultiparadaRutaHelper.paradasIntermediasParaNavegacion(
      viajeData: _viajeDocMultiparada(v),
      waypointsModel: v.waypoints,
    );
  }

  List<({double lat, double lon, String label, bool esFinal})>
      _destinosOrdenadosMultiparadaCliente(Viaje v) =>
          ViajeNavegacionResolver.legs(v);

  ({double lat, double lon, String label, bool esFinal})?
      _destinoMultiActualCliente(Viaje v) {
    final List<({double lat, double lon, String label, bool esFinal})> legs =
        _destinosOrdenadosMultiparadaCliente(v);
    if (legs.isEmpty) return null;
    if (v.multiparadaCompleta) return null;
    final Set<int> visitados = multiparadaLegsVisitadosDesdeViaje(
      v,
      totalLegs: legs.length,
    );
    if (visitados.length >= legs.length) return null;
    for (var i = 0; i < legs.length; i++) {
      if (visitados.contains(i)) continue;
      final leg = legs[i];
      if (!_isValidCoord(leg.lat, leg.lon)) continue;
      return leg;
    }
    return null;
  }

  bool _clienteNavegacionMultiparadaActiva(Viaje v, String estadoBase) {
    if (!_esViajeMultiparada(v)) return false;
    if (estadoBase == EstadosViaje.enCurso) return true;
    if (estadoBase == EstadosViaje.aBordo && v.codigoVerificado) return true;
    return false;
  }

  bool _multiparadaRutaCompletaCliente(Viaje v) {
    if (!_esViajeMultiparada(v)) return true;
    if (v.multiparadaCompleta) return true;
    final int total = _destinosOrdenadosMultiparadaCliente(v).length;
    if (total <= 0) return true;
    final visitados =
        multiparadaLegsVisitadosDesdeViaje(v, totalLegs: total);
    return visitados.length >= total;
  }

  void _syncMultiLegClienteDesdeViaje(Viaje v) {
    if (!_esViajeMultiparada(v)) {
      if (_multiLegCompletadas != 0) _multiLegCompletadas = 0;
      _clienteMultiNavLegIndices.clear();
      _clienteOrigenMultiNavAbierto = false;
      _clienteMultiNavViajeId = null;
      return;
    }
    if (_clienteMultiNavViajeId != v.id) {
      _clienteMultiNavLegIndices.clear();
      _clienteOrigenMultiNavAbierto = false;
      _clienteMultiNavViajeId = v.id;
    }
    final int total = _destinosOrdenadosMultiparadaCliente(v).length;
    final visitados =
        multiparadaLegsVisitadosDesdeViaje(v, totalLegs: total);
    final int fromServer = visitados.isNotEmpty
        ? visitados.length
        : v.multiparadaLegCompletadas.clamp(0, total);
    if (_multiLegCompletadas != fromServer) {
      _multiLegCompletadas = fromServer;
    }
  }

  void _marcarClienteNavOrientacionOk({bool multiparada = false}) {
    if (!mounted) return;
    setState(() {
      _clienteNavDestinoUsado = true;
      if (multiparada) {
        _clienteNavOrientacionLegDismissed = _multiLegCompletadas;
      }
    });
  }

  String? _mensajeOrientacionCliente(
    Viaje v,
    String estadoBase, {
    required bool mostrarCodigoCliente,
  }) {
    final bool multiparada = _clienteNavegacionMultiparadaActiva(v, estadoBase);
    final bool mostrarNavDestino = estadoBase == EstadosViaje.enCurso &&
        !multiparada &&
        (_isValidCoord(v.latDestino, v.lonDestino) || _simCasa);
    return viajeFlujoOrientacionMensajeCliente(
      estadoBase: estadoBase,
      codigoVerificado: v.codigoVerificado,
      mostrarCodigoCliente: mostrarCodigoCliente,
      mostrarNavDestino: mostrarNavDestino,
      clienteNavDestinoUsado: _clienteNavDestinoUsado,
      multiparadaActiva: multiparada,
      multiparadaCompleta: _multiparadaRutaCompletaCliente(v),
      multiparadaLegHechos: _multiLegCompletadas,
      clienteNavOrientacionLegDismissed: _clienteNavOrientacionLegDismissed,
      tieneTaxista: v.uidTaxista.isNotEmpty,
    );
  }

  Future<void> _navegarPuntoMultiparadaCliente(
    Viaje v, {
    required int? legIndex,
    required double lat,
    required double lon,
    required String label,
    required String tituloSheet,
    required int pasoEnTotal,
    required String tipoLeg,
  }) async {
    if (!mounted) return;
    if (!NavegacionExternaLauncher.coordsValidas(lat, lon)) {
      _avisarDestinoSinCoordenadas();
      return;
    }
    if (legIndex != null) {
    _marcarClienteNavOrientacionOk(multiparada: true);
    }
    await showNavegacionWazeMapsSheet(
      context,
      title: tituloSheet,
      addressLine: pasoEnTotal > 0
          ? '$label\n($pasoEnTotal · $tipoLeg)'
          : label,
      tieneCoords: true,
      gpsCoordinatesLine: 'GPS: ${_fmtCoord(lat)}, ${_fmtCoord(lon)}',
      footerHint:
          'Waze o Maps abren este punto. El conductor confirma cada parada en su app.',
      onWaze: () => unawaited(_openWazeTo(lat, lon)),
      onMaps: () => unawaited(_openGoogleMapsTo(lat, lon, label: label)),
    );
    if (!mounted) return;
    setState(() {
      if (legIndex == null) {
        _clienteOrigenMultiNavAbierto = true;
      } else {
        _clienteMultiNavLegIndices.add(legIndex);
      }
    });
  }

  List<MultiparadaNavegacionTarjetaModel> _tarjetasNavegacionMultiparadaCliente(
    Viaje v,
  ) {
    final legs = _destinosOrdenadosMultiparadaCliente(v);
    final visitados =
        multiparadaLegsVisitadosDesdeViaje(v, totalLegs: legs.length);
    final tarjetas = <MultiparadaNavegacionTarjetaModel>[];

    final origen = ViajeNavegacionResolver.origen(v);
    if (origen != null &&
        ViajeNavegacionResolver.coordsValidas(origen.lat, origen.lon)) {
      tarjetas.add(
        MultiparadaNavegacionTarjetaModel(
          titulo: 'Recogida',
          subtitulo: origen.label,
          accion: _clienteOrigenMultiNavAbierto
              ? 'Abierto en Waze/Maps'
              : 'Waze o Maps · Recogida',
          acento: const Color(0xFF0F766E),
          icono: Icons.flag_circle_rounded,
          navegadoEnSesion: _clienteOrigenMultiNavAbierto,
          onTap: () => unawaited(
            _navegarPuntoMultiparadaCliente(
              v,
              legIndex: null,
              lat: origen.lat,
              lon: origen.lon,
              label: origen.label,
              tituloSheet: 'Navegar a la recogida',
              pasoEnTotal: 0,
              tipoLeg: 'origen',
            ),
          ),
        ),
      );
    }

    for (var i = 0; i < legs.length; i++) {
      final leg = legs[i];
      if (!NavegacionExternaLauncher.coordsValidas(leg.lat, leg.lon)) continue;
      final bool visitado = visitados.contains(i);
      final bool navegado = _clienteMultiNavLegIndices.contains(i);
      tarjetas.add(
        MultiparadaNavegacionTarjetaModel(
          titulo: leg.esFinal ? 'Destino final' : 'Parada ${i + 1}',
          subtitulo: leg.label,
          accion: visitado
              ? 'Visitada (conductor confirmó)'
              : navegado
                  ? 'Abierto en Waze/Maps'
                  : 'Tocá para Waze o Maps',
          acento: kMultiparadaNavegacionAcentos[
              i % kMultiparadaNavegacionAcentos.length],
          icono:
              leg.esFinal ? Icons.flag_rounded : Icons.location_on_rounded,
          legIndex: i,
          visitado: visitado,
          navegadoEnSesion: navegado,
          onTap: visitado
              ? null
              : () => unawaited(
                    _navegarPuntoMultiparadaCliente(
                      v,
                      legIndex: i,
                      lat: leg.lat,
                      lon: leg.lon,
                      label: leg.label,
                      tituloSheet: leg.esFinal
                          ? 'Navegar al destino final'
                          : 'Navegar a la parada',
                      pasoEnTotal: i + 1,
                      tipoLeg:
                          leg.esFinal ? 'destino final' : 'parada ${i + 1}',
                    ),
                  ),
        ),
      );
    }
    return tarjetas;
  }

  Future<void> _abrirGoogleMapsRutaMultiRestanteCliente(Viaje v) async {
    final List<({double lat, double lon, String label, bool esFinal})> legs =
        _destinosOrdenadosMultiparadaCliente(v);
    if (legs.isEmpty || !mounted) return;
    final visitados =
        multiparadaLegsVisitadosDesdeViaje(v, totalLegs: legs.length);
    final List<({double lat, double lon, String label, bool esFinal})>
        remaining = <({double lat, double lon, String label, bool esFinal})>[];
    for (var i = 0; i < legs.length; i++) {
      if (!visitados.contains(i)) remaining.add(legs[i]);
    }
    if (remaining.isEmpty) return;

    final origenRes = ViajeNavegacionResolver.origen(v);
    if (!_isValidCoord(v.latCliente, v.lonCliente) && origenRes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Sin coordenadas de origen para la ruta.')),
      );
      return;
    }

    final double origenLat = origenRes?.lat ?? v.latCliente;
    final double origenLon = origenRes?.lon ?? v.lonCliente;

    final double dLat = remaining.last.lat;
    final double dLon = remaining.last.lon;
    if (!_isValidCoord(dLat, dLon)) {
      _avisarDestinoSinCoordenadas();
      return;
    }
    final List<({double lat, double lon})> paradas =
        <({double lat, double lon})>[];
    if (remaining.length > 1) {
      for (var i = 0; i < remaining.length - 1; i++) {
        paradas.add((lat: remaining[i].lat, lon: remaining[i].lon));
      }
    }

    await showNavegacionWazeMapsSheet(
      context,
      title: 'Ruta con paradas restantes',
      addressLine: '${v.origen} → ${paradas.length} parada(s) → ${v.destino}',
      tieneCoords: true,
      footerHint:
          'Google Maps: ruta completa. Waze: solo el último pin (usa las tarjetas parada a parada).',
      onWaze: () => unawaited(_openWazeTo(dLat, dLon)),
      onMaps: () => unawaited(
        NavegacionExternaLauncher.abrirGoogleMapsRutaConParadas(
          origenLat: origenLat,
          origenLon: origenLon,
          destinoLat: dLat,
          destinoLon: dLon,
          paradas: paradas,
        ),
      ),
    );
  }

  Widget _bloqueNavegacionMultiparadaCliente(Viaje v) {
    final List<({double lat, double lon, String label, bool esFinal})> legs =
        _destinosOrdenadosMultiparadaCliente(v);
    if (legs.isEmpty) return const SizedBox.shrink();

    final int total = legs.length;
    final visitados =
        multiparadaLegsVisitadosDesdeViaje(v, totalLegs: total);
    final int hechos = visitados.length.clamp(0, total);
    final bool completa = hechos >= total || v.multiparadaCompleta;

    return MultiparadaNavegacionTarjetasPanelColapsable(
      tituloProgreso: completa
          ? 'Tu ruta: todos los destinos ($hechos/$total)'
          : 'Tu ruta: $hechos de $total visitados',
      subtituloHint:
          'Seguí la ruta en Waze o Maps. El conductor confirma cada parada con ✓ en su app.',
      tarjetas: _tarjetasNavegacionMultiparadaCliente(v),
      accionesInferiores: completa
          ? const <Widget>[]
          : <Widget>[
              const SizedBox(height: 4),
          OutlinedButton.icon(
            onPressed: () =>
                unawaited(_abrirGoogleMapsRutaMultiRestanteCliente(v)),
            icon: const Icon(Icons.map, size: 20),
            label: const Text('Ver ruta completa restante (Google Maps)'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.lightBlueAccent,
              side: BorderSide(
                    color: Colors.lightBlueAccent.withValues(alpha: 0.5),
                  ),
              minimumSize: const Size(double.infinity, 46),
            ),
          ),
      ],
    );
  }

  bool _mostrarRutaHaciaDestinoCliente(Viaje v) {
    final estado = _normEstadoViaje(v);
    if (estado == EstadosViaje.enCurso) return true;
    // Al subir: ruta real taxista→destino (aunque el PIN no esté verificado aún).
    if (estado == EstadosViaje.aBordo &&
        _isValidCoord(v.latDestino, v.lonDestino)) {
      return true;
    }
    return false;
  }

  // Rutas / mapa
  void _scheduleDrawRoute(Viaje v) {
    _routeDebounce?.cancel();
    _routeDebounce =
        Timer(const Duration(milliseconds: 350), () => _drawRoutesForState(v));
  }

  Future<void> _drawRoutesForState(Viaje v) async {
    if (!mounted) return;

    final String estado = EstadosViaje.normalizar(
      v.estado.isNotEmpty
          ? v.estado
          : (v.completado
              ? EstadosViaje.completado
              : (v.aceptado ? EstadosViaje.enCurso : EstadosViaje.pendiente)),
    );

    // Conservar polylines actuales hasta tener la nueva (evita mapa en blanco).
    final Map<PolylineId, Polyline> beforePolys =
        Map<PolylineId, Polyline>.from(_polylines);
    final Map<PolylineId, Polyline> nextPolys = <PolylineId, Polyline>{};

    if ((estado == EstadosViaje.aceptado ||
            estado == EstadosViaje.enCaminoPickup) &&
        _isValidCoord(v.latCliente, v.lonCliente)) {
      final LatLng? origenPickup = _origenRutaLiveParaViaje(v);
      if (origenPickup != null) {
      await _drawRoute(
          origenPickup,
        _latLng(v.latCliente, v.lonCliente),
        id: 'pickup',
          into: nextPolys,
        );
      }
    }

    // Ruta del viaje (origen → destino) visible desde que el cliente confirma,
    // y mientras el taxista se acerca al pickup. No sustituye la ruta en curso.
    final bool previewOrigenDestino = !_mostrarRutaHaciaDestinoCliente(v) &&
        _isValidCoord(v.latCliente, v.lonCliente) &&
        _isValidCoord(v.latDestino, v.lonDestino) &&
        (estado == EstadosViaje.pendiente ||
            estado == EstadosViaje.pendientePago ||
            estado == 'pendiente_admin' ||
            estado == EstadosViaje.aceptado ||
            estado == EstadosViaje.enCaminoPickup);
    if (previewOrigenDestino) {
      await _drawRoute(
        _latLng(v.latCliente, v.lonCliente),
        _latLng(v.latDestino, v.lonDestino),
        id: 'preview_viaje',
        into: nextPolys,
      );
    }

    if (_mostrarRutaHaciaDestinoCliente(v) &&
        _isValidCoord(v.latDestino, v.lonDestino)) {
      final bool faseDestino = estado == EstadosViaje.enCurso ||
          estado == EstadosViaje.aBordo;
      final bool multiEnCurso = _esViajeMultiparada(v) &&
          faseDestino &&
          !_multiparadaRutaCompletaCliente(v);
      if (multiEnCurso) {
        final leg = _destinoMultiActualCliente(v);
        final LatLng? origenLeg = _origenRutaLiveParaViaje(v) ??
            (_isValidCoord(v.latCliente, v.lonCliente)
                ? _latLng(v.latCliente, v.lonCliente)
                : null);
        if (leg != null &&
            origenLeg != null &&
            _isValidCoord(leg.lat, leg.lon)) {
          await _drawRoute(
            origenLeg,
            _latLng(leg.lat, leg.lon),
            id: 'ruta_leg_actual',
            into: nextPolys,
          );
        }
      } else {
        final LatLng? origenRuta = _origenRutaLiveParaViaje(v) ??
            (_isValidCoord(v.latCliente, v.lonCliente)
                ? _latLng(v.latCliente, v.lonCliente)
                : null);
        if (origenRuta != null) {
        final List<({double lat, double lon})>? vias =
            _coordsWaypointsValidos(v);
        await _drawRoute(
            origenRuta,
          _latLng(v.latDestino, v.lonDestino),
          id: 'ruta',
          viaIntermediate: vias,
          into: nextPolys,
        );
        }
      }
    }

    if (!mounted) return;
    if (nextPolys.isNotEmpty) {
      _polylines
        ..clear()
        ..addAll(nextPolys);
    }

    bool changed = beforePolys.length != _polylines.length;
    if (!changed) {
      for (final MapEntry<PolylineId, Polyline> e in _polylines.entries) {
        final Polyline? p0 = beforePolys[e.key];
        if (p0 == null || p0.points.length != e.value.points.length) {
          changed = true;
          break;
        }
      }
    }
    if (!changed) {
      for (final PolylineId id in beforePolys.keys) {
        if (!_polylines.containsKey(id)) {
          changed = true;
          break;
        }
      }
    }
    if (changed) {
      setState(() {});
    }
  }

  Future<void> _fitBoundsFor(Viaje v) async {
    final GoogleMapController? mapRef = _map;
    if (mapRef == null) return;

    final String est = EstadosViaje.normalizar(
      v.estado.isNotEmpty
          ? v.estado
          : (v.completado
              ? EstadosViaje.completado
              : (v.aceptado ? EstadosViaje.enCurso : EstadosViaje.pendiente)),
    );
    if (_clienteDebeUsarCamaraNavegacion(v, est)) {
      _maybeAnimarCamaraAlTaxista(v, est);
      return;
    }

    final bool incluirDestinoEnCuadro = _mostrarRutaHaciaDestinoCliente(v) ||
        v.uidTaxista.trim().isEmpty;
    final List<LatLng> pts = <LatLng>[
      if (_isValidCoord(v.latTaxista, v.lonTaxista))
        _latLng(v.latTaxista, v.lonTaxista),
    ];
    if (incluirDestinoEnCuadro && _esViajeMultiparada(v)) {
      for (final ({double lat, double lon}) p
          in ViajeNavegacionResolver.coordsRutaCompletaParaMapa(v)) {
        if (_isValidCoord(p.lat, p.lon)) {
          pts.add(LatLng(p.lat, p.lon));
        }
      }
    } else {
      if (_isValidCoord(v.latCliente, v.lonCliente)) {
        pts.add(_latLng(v.latCliente, v.lonCliente));
      }
      if (incluirDestinoEnCuadro) {
        pts.addAll(
          _paradasIntermediasResueltas(v)
              .where((p) => _isValidCoord(p.lat, p.lon))
              .map((p) => LatLng(p.lat, p.lon)),
        );
        final dest = ViajeNavegacionResolver.destino(v);
        if (dest != null && _isValidCoord(dest.lat, dest.lon)) {
          pts.add(LatLng(dest.lat, dest.lon));
        } else if (_isValidCoord(v.latDestino, v.lonDestino)) {
          pts.add(_latLng(v.latDestino, v.lonDestino));
        }
      }
    }
    if (pts.isEmpty) return;

    double minLat = pts.first.latitude, maxLat = pts.first.latitude;
    double minLng = pts.first.longitude, maxLng = pts.first.longitude;
    for (final LatLng p in pts) {
      minLat = p.latitude < minLat ? p.latitude : minLat;
      maxLat = p.latitude > maxLat ? p.latitude : maxLat;
      minLng = p.longitude < minLng ? p.longitude : minLng;
      maxLng = p.longitude > maxLng ? p.longitude : maxLng;
    }
    final LatLngBounds bounds = LatLngBounds(
      southwest: LatLng(minLat, minLng),
      northeast: LatLng(maxLat, maxLng),
    );

    final String estFit = EstadosViaje.normalizar(
      v.estado.isNotEmpty
          ? v.estado
          : (v.completado
              ? EstadosViaje.completado
              : (v.aceptado ? EstadosViaje.enCurso : EstadosViaje.pendiente)),
    );
    final bool fasePickupCam = (estFit == EstadosViaje.aceptado ||
            estFit == EstadosViaje.enCaminoPickup) &&
        _isValidCoord(v.latTaxista, v.lonTaxista) &&
        _isValidCoord(v.latCliente, v.lonCliente);
    final double edgePad =
        ClienteViajeSheetPolicy.mapFitBoundsPaddingPx(context);

    try {
      _programmaticCameraDepth++;
      await RaiMapPresentation.fitBounds(
        mapRef,
        bounds,
        padding: edgePad,
        maxZoom: RaiMapPresentation.maxZoomTrip,
      );
    } catch (_) {
      if (_programmaticCameraDepth > 0) _programmaticCameraDepth--;
      await Future.delayed(const Duration(milliseconds: 200));
      if (!mounted) return;
      final GoogleMapController? mapRef2 = _map;
      if (mapRef2 != null) {
        try {
          _programmaticCameraDepth++;
          await RaiMapPresentation.fitBounds(
            mapRef2,
            bounds,
            padding: edgePad,
            maxZoom: RaiMapPresentation.maxZoomTrip,
          );
        } catch (_) {
          if (_programmaticCameraDepth > 0) _programmaticCameraDepth--;
        }
      }
    }
  }

  /// Para rutas con paradas: firma estable para redibujar si cambian coords en Firestore.
  String _firmaWaypointsViaje(Viaje v) {
    final List<({double lat, double lon, String label})> paradas =
        _paradasIntermediasResueltas(v);
    if (paradas.isEmpty) return '';
    final StringBuffer b = StringBuffer();
    for (final ({double lat, double lon, String label}) p in paradas) {
      b.write('${p.lat.toStringAsFixed(5)},${p.lon.toStringAsFixed(5)};');
    }
    return b.toString();
  }

  double? _coordDoubleMap(dynamic x) {
    if (x is num) return x.toDouble();
    if (x is String) return double.tryParse(x);
    return null;
  }

  List<({double lat, double lon})>? _coordsWaypointsValidos(Viaje v) {
    final List<({double lat, double lon, String label})> paradas =
        _paradasIntermediasResueltas(v);
    if (paradas.isEmpty) return null;
    return paradas.map((p) => (lat: p.lat, lon: p.lon)).toList(growable: false);
  }

  Future<void> _drawRoute(
    LatLng a,
    LatLng b, {
    required String id,
    Color color = const Color(0xFF0A0A0A),
    int width = 18,
    List<({double lat, double lon})>? viaIntermediate,
    Map<PolylineId, Polyline>? into,
  }) async {
    final Map<PolylineId, Polyline> target = into ?? _polylines;
    try {
      final dynamic dir = await DirectionsService.drivingDistanceKm(
        originLat: a.latitude,
        originLon: a.longitude,
        destLat: b.latitude,
        destLon: b.longitude,
        waypoints: (viaIntermediate != null && viaIntermediate.isNotEmpty)
            ? viaIntermediate
            : null,
        withTraffic: true,
        region: 'do',
      );

      List<LatLng> pts = const <LatLng>[];
      try {
        if (dir?.path is List<LatLng>) {
          pts = dir.path as List<LatLng>;
        } else if (dir?.polylinePoints is List) {
          final List<dynamic> raw = dir.polylinePoints as List;
          final List<LatLng> parsed = <LatLng>[];
          for (final dynamic e in raw) {
            try {
              if (e is Map) {
                final double la = (e['lat'] as num).toDouble();
                final double lo = ((e['lng'] ?? e['lon']) as num).toDouble();
                parsed.add(LatLng(la, lo));
              } else {
                final double la = (e.lat as num).toDouble();
                final double lo = (e.lng ?? e.lon as num).toDouble();
                parsed.add(LatLng(la, lo));
              }
            } catch (_) {}
          }
          pts = parsed;
        }
      } catch (_) {}

      final List<LatLng> path = pts.isNotEmpty ? pts : [a, b];
      // Cinta negra gruesa (glow + núcleo) — misma estética en cliente y taxista.
      target[PolylineId('${id}_glow')] = Polyline(
        polylineId: PolylineId('${id}_glow'),
        width: 30,
        points: path,
        geodesic: true,
        color: const Color(0xB3000000),
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      );
      target[PolylineId(id)] = Polyline(
        polylineId: PolylineId(id),
        width: width.clamp(16, 22),
        points: path,
        geodesic: true,
        color: const Color(0xFF0A0A0A),
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      );
    } catch (_) {
      final List<LatLng> path = [a, b];
      target[PolylineId('${id}_glow')] = Polyline(
        polylineId: PolylineId('${id}_glow'),
        width: 30,
        points: path,
        geodesic: true,
        color: const Color(0xB3000000),
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      );
      target[PolylineId(id)] = Polyline(
        polylineId: PolylineId(id),
        width: width.clamp(16, 22),
        points: path,
        geodesic: true,
        color: color,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      );
    }
  }

  // Cancelación
  Future<int> _segundosRestantesBorradoDesdeServidor(String viajeId) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> ds = await FirebaseFirestore
          .instance
          .collection('viajes')
          .doc(viajeId)
          .get();
      if (!ds.exists) return 0;
      final Map<String, dynamic> d = ds.data() ?? {};
      Timestamp? baseTs;

      final dynamic creadoEn = d['creadoEn'];
      final dynamic createdAt = d['createdAt'];
      final dynamic fechaCreacion = d['fechaCreacion'];
      final dynamic aceptadoEn = d['aceptadoEn'];

      if (creadoEn is Timestamp) {
        baseTs = creadoEn;
      } else if (createdAt is Timestamp) {
        baseTs = createdAt;
      } else if (fechaCreacion is Timestamp) {
        baseTs = fechaCreacion;
      } else if (aceptadoEn is Timestamp) {
        baseTs = aceptadoEn;
      }

      if (baseTs == null) return 0;
      final DateTime limite = baseTs.toDate().add(const Duration(seconds: 60));
      final int rest = limite.difference(DateTime.now()).inSeconds;
      return rest > 0 ? rest : 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _limpiarActivoDelUsuario(String uid) async {
    try {
      await FirebaseFirestore.instance.collection('usuarios').doc(uid).set({
        'viajeActivoId': '',
        'siguienteViajeId': '',
        'updatedAt': FieldValue.serverTimestamp(),
        'actualizadoEn': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  /// Tras un fallo (p. ej. permiso al limpiar `usuarios/`), el viaje ya pudo quedar `cancelado` en `viajes/`.
  Future<bool> _viajeQuedoCanceladoEnServidor(String viajeId) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> ds = await FirebaseFirestore
          .instance
          .collection('viajes')
          .doc(viajeId)
          .get();
      if (!ds.exists) return true;
      final String est =
          EstadosViaje.normalizar((ds.data()?['estado'] ?? '').toString());
      return est == EstadosViaje.cancelado || est == EstadosViaje.rechazado;
    } catch (_) {
      return false;
    }
  }

  void _limpiarCacheCierreViaje() {
    _lastNonEmptyViajeActivoId = '';
    _viajeCierreDocSnap = null;
    _viajeCierreFetchKey = null;
    _lastViajeUiCache = null;
  }

  /// Viaje borrado en consola / `viajeActivoId` huérfano: no quedarse en carga infinita.
  Future<bool> _confirmarViajeAusenteEnServidor(String viajeId) async {
    final String? uid = FirebaseAuth.instance.currentUser?.uid;
    return ActiveTripService.confirmarViajeAusenteEnFirestore(
      viajeId,
      uid: uid,
    );
  }

  Future<void> _salirTrasViajeDesaparecido({
    required String viajeId,
    required String uid,
    String origen = 'viajeEliminado',
  }) async {
    final String id = viajeId.trim();
    if (id.isNotEmpty && _salidaCierreIniciadaParaViajeId == id) return;

    if (id.isNotEmpty) {
      final bool ausente = await _confirmarViajeAusenteEnServidor(id);
      if (!ausente || !mounted) return;
    }

    if (id.isNotEmpty) _salidaCierreIniciadaParaViajeId = id;

    print('[VIAJE_ACTIVO] cliente $origen: viaje ausente ($id) → inicio');
    await ActiveTripService.liberarClienteTrasViajeEliminado(
      id,
      uid: uid.trim(),
    );
    _stopClienteUbicacionEnViaje();
    _limpiarCacheCierreViaje();

    if (!mounted) return;
    try {
      await _irAlInicioSeguro(
        forzarLimpiarViajeActivo: true,
        omitirSnackViajeEliminado: true,
      );
      if (mounted) {
        NavigationService.snackViajeYaNoDisponible(context: context);
      }
    } catch (_) {}
  }

  Future<void> _cargarDocCierreViajePerdido({
    required String uid,
    required String viajeId,
  }) async {
    final String lost = viajeId.trim();
    if (lost.isEmpty) return;
    try {
      final DocumentSnapshot<Map<String, dynamic>> d = await FirebaseFirestore
          .instance
          .collection('viajes')
          .doc(lost)
          .get()
          .timeout(const Duration(seconds: 8));
      if (!mounted) return;
      setState(() => _viajeCierreDocSnap = d);
      if (!d.exists) {
        unawaited(_salirTrasViajeDesaparecido(
          viajeId: lost,
          uid: uid,
          origen: 'cierreFetchInexistente',
        ));
      }
    } catch (e) {
      print('[VIAJE_ACTIVO] cliente cierre fetch error: $e');
      if (!mounted) return;
      setState(() => _viajeCierreFetchKey = null);
      // Sin red: no echar al inicio; el stream o un reintento lo resolverá.
    }
  }

  Future<void> _irAlInicioSeguro({
    bool forzarLimpiarViajeActivo = false,
    bool omitirSnackViajeEliminado = false,
  }) async {
    if (_yendoAlInicio) return;
    if (!mounted) return;
    setState(() => _yendoAlInicio = true);
    _disposeDocWatch();
    _stopClienteUbicacionEnViaje();
    ActiveTripService.cancelarMantenimientoOverlayViaje();
    try {
      String viajeId = _lastNonEmptyViajeActivoId.trim();
      if (viajeId.isEmpty) {
        viajeId = ActiveTripService.viajeOperativoClienteConocido;
      }
      final String? uid = FirebaseAuth.instance.currentUser?.uid;

      if (!forzarLimpiarViajeActivo &&
          uid != null &&
          uid.trim().isNotEmpty &&
          viajeId.isNotEmpty) {
        final bool operativo =
            await ActiveTripService.viajeDocSigueOperativoParaCliente(
          viajeId,
          uid.trim(),
        );
        if (operativo) {
          forzarLimpiarViajeActivo = false;
        }
      }

      if (!forzarLimpiarViajeActivo && uid != null && uid.trim().isNotEmpty) {
        if (ActiveTripService.debeForzarInicioClienteShell) {
          await NavigationService.irAlInicioCliente(
            context: context,
            viajeId: viajeId.isNotEmpty ? viajeId : null,
            forzarLimpiarViajeActivo: false,
          ).timeout(const Duration(seconds: 12));
          _lastNonEmptyViajeActivoId = '';
          return;
        }

        final String? reparado =
            await ActiveTripService.repararViajeActivoClienteSiHuerfano(
          uid.trim(),
          viajeIdHint: viajeId.isNotEmpty ? viajeId : null,
        );
        if (reparado != null && reparado.isNotEmpty) {
          ActiveTripService.cancelarForzarInicioClienteShellForzado();
          ActiveTripService.mantenerOverlayViajeEnShell(
            NavigationService.kOverlayClienteViajeActivo,
          );
          ActiveTripService.notificarRebuildShell();
          if (mounted) {
            setState(() => _yendoAlInicio = false);
          }
          return;
        }
      }

      await NavigationService.irAlInicioCliente(
        context: context,
        viajeId: viajeId.isNotEmpty ? viajeId : null,
        forzarLimpiarViajeActivo: forzarLimpiarViajeActivo,
        omitirGuardOperativo: false,
      ).timeout(const Duration(seconds: 12));
      _lastNonEmptyViajeActivoId = '';
      if (forzarLimpiarViajeActivo && !omitirSnackViajeEliminado) {
        NavigationService.snackViajeYaNoDisponible(context: context);
      }
    } catch (e) {
      print('[VIAJE_ACTIVO] _irAlInicioSeguro error: $e');
    } finally {
      if (mounted) {
        setState(() => _yendoAlInicio = false);
      }
    }
  }

  String _hintViajeClienteSalida() {
    final String ultimo = _lastNonEmptyViajeActivoId.trim();
    if (ultimo.isNotEmpty) return ultimo;
    return ActiveTripService.viajeOperativoClienteConocido.trim();
  }

  /// Atrás / «Volver a RAI» en pantalla vacía → inicio; con viaje operativo → aviso (no cancela).
  void _manejarEscapeClienteEnCurso() {
    if (_yendoAlInicio) return;
    if (_hintViajeClienteSalida().isEmpty) {
      unawaited(_irAlInicioSeguro(forzarLimpiarViajeActivo: true));
      return;
    }
    _avisoViajeSigueActivo();
  }

  void _avisoViajeSigueActivo() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Tu viaje sigue activo. Si no ves el mapa, abre «Mis viajes → Viaje en curso».',
        ),
        duration: Duration(seconds: 4),
        backgroundColor: Color(0xFF1B5E20),
      ),
    );
  }

  Widget _botonVolverARaiEnPanel(Viaje v) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _yendoAlInicio ? null : _avisoViajeSigueActivo,
            icon: const Icon(Icons.home_work_rounded, size: 20),
            label: Text(
              _yendoAlInicio ? 'Volviendo a RAI…' : 'Volver a RAI',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white70,
              side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 4),
          child: Text(
            'Tu viaje sigue activo. Usa «Mis viajes → Viaje en curso» si necesitas volver al mapa.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.45),
              fontSize: 12,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }

  void _programarSalidaAutomaticaSinViaje({bool forzarLimpiar = false}) {
    if (_salidaAutoSinViajeDisparada || _yendoAlInicio) return;
    if (ActiveTripService.debeForzarInicioClienteShell) {
      return;
    }
    if (!forzarLimpiar &&
        (ActiveTripService.clienteBlindajeEntradaViajeEnCurso ||
            ActiveTripService.debeMantenerOverlayViajeEnShell ||
            ActiveTripService.viajeOperativoClienteConocido.isNotEmpty)) {
      return;
    }
    _salidaAutoSinViajeDisparada = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        _ejecutarSalidaAutomaticaSinViaje(forzarLimpiarInicial: forzarLimpiar),
      );
    });
  }

  /// Solo limpia `viajeActivoId` si el servidor confirma que no hay viaje operativo.
  Future<void> _ejecutarSalidaAutomaticaSinViaje({
    bool forzarLimpiarInicial = false,
  }) async {
    if (!mounted) return;
    final String? uid = FirebaseAuth.instance.currentUser?.uid;
    String hint = _lastNonEmptyViajeActivoId.trim();
    if (hint.isEmpty) {
      hint = ActiveTripService.viajeOperativoClienteConocido;
    }
    if (hint.isEmpty) {
      hint = ActiveTripService.viajeIdPausaVoluntariaCliente;
    }

    bool forzarLimpiar = forzarLimpiarInicial;
    final String u = uid?.trim() ?? '';

    if (u.isNotEmpty) {
      if (hint.isNotEmpty) {
        final bool operativo =
            await ActiveTripService.viajeDocSigueOperativoParaCliente(hint, u);
        if (operativo) {
          forzarLimpiar = false;
        }
      }
      if (!forzarLimpiar) {
        final String? reparado =
            await ActiveTripService.repararViajeActivoClienteSiHuerfano(
          u,
          viajeIdHint: hint.isNotEmpty ? hint : null,
        );
        if (reparado != null && reparado.isNotEmpty) {
          if (!mounted) return;
          _salidaAutoSinViajeDisparada = false;
          ActiveTripService.mantenerOverlayViajeEnShell(
            NavigationService.kOverlayClienteViajeActivo,
          );
          ActiveTripService.notificarRebuildShell();
          return;
        }
      }
    }

    if (!mounted) return;
    try {
      await _irAlInicioSeguro(forzarLimpiarViajeActivo: forzarLimpiar);
    } finally {
      if (mounted) {
        _salidaAutoSinViajeDisparada = false;
      }
    }
  }

  Widget _cargaViajeConEscape({
    required String mensaje,
    required String viajeId,
    VoidCallback? onReintentar,
  }) {
    return _ClienteCargaViajeGate(
      mensaje: mensaje,
      onVolverInicio: () {
        if (!mounted) return;
        NavigationService.retomarViajeActivoCliente();
      },
      onReintentar: onReintentar ??
          () {
            if (!mounted) return;
            setState(() => _lastViajeUiCache = null);
          },
    );
  }

  Widget _bodyViajeSincronizacionLimitada({
    required String viajeId,
    String mensaje = 'Conectando con tu viaje…',
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Colors.greenAccent,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              mensaje,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Text(
              'Tu solicitud sigue activa. Si tarda mucho, reintenta o vuelve al inicio '
              '(no cancela el viaje).',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.45),
                fontSize: 13,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  if (!mounted) return;
                  setState(() => _lastViajeUiCache = null);
                },
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Reintentar'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _yendoAlInicio
                    ? null
                    : () => NavigationService.retomarViajeActivoCliente(),
                icon: const Icon(Icons.home_rounded, size: 18),
                label: const Text('Volver al inicio'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bodySinViajeActivo({required String mensaje}) {
    final String hint = _lastNonEmptyViajeActivoId.trim().isNotEmpty
        ? _lastNonEmptyViajeActivoId.trim()
        : ActiveTripService.viajeOperativoClienteConocido;
    final String? uid = FirebaseAuth.instance.currentUser?.uid;
    if (ActiveTripService.debeForzarInicioClienteShell) {
      // Pausa voluntaria: el shell ya muestra inicio + banner; no cancelar la pausa.
      return const SizedBox.shrink();
    }
    return FutureBuilder<String?>(
      future: uid == null || uid.isEmpty
          ? Future<String?>.value(null)
          : ActiveTripService.repararViajeActivoClienteSiHuerfano(
              uid,
              viajeIdHint: hint.isNotEmpty ? hint : null,
            ),
      builder: (BuildContext context, AsyncSnapshot<String?> snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return _cargaLinealOscura(mensaje: 'Sincronizando tu viaje…');
        }

        final String? viajeRecuperado = snap.data;
        if (viajeRecuperado != null && viajeRecuperado.isNotEmpty) {
          if (ActiveTripService.flujoPostViajeClienteActivo) {
            return _bodySinViajeActivo(
              mensaje: 'Preparando resumen del viaje…',
            );
          }
          if (ActiveTripService.debeForzarInicioClienteShell) {
            return const SizedBox.shrink();
          }
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            ActiveTripService.cancelarForzarInicioClienteShellForzado();
            ActiveTripService.mantenerOverlayViajeEnShell(
              NavigationService.kOverlayClienteViajeActivo,
            );
            ActiveTripService.notificarRebuildShell();
          });
          return _cargaLinealOscura(mensaje: 'Retomando tu viaje…');
        }

        if (hint.isEmpty) {
          if (ActiveTripService.debeMantenerOverlayViajeEnShell ||
              ActiveTripService.clienteBlindajeEntradaViajeEnCurso) {
            return _cargaLinealOscura(
              mensaje: 'Sincronizando tu viaje Bola…',
            );
          }
          _programarSalidaAutomaticaSinViaje(forzarLimpiar: true);
        } else {
          return _cargaViajeConEscape(
            mensaje: 'Conectando con tu viaje…',
            viajeId: hint,
          );
        }

        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  mensaje,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
                ),
                if (hint.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Si tu conductor sigue esperando, retoma el viaje. '
                    'No se cancela solo por volver al inicio.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.45),
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                if (hint.isNotEmpty)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _yendoAlInicio
                          ? null
                          : NavigationService.retomarViajeActivoCliente,
                      icon: const Icon(Icons.local_taxi_rounded, size: 20),
                      label: const Text('Retomar viaje'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        textStyle: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                if (hint.isNotEmpty) const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _yendoAlInicio
                        ? null
                        : (hint.isEmpty
                            ? () => unawaited(
                                  _irAlInicioSeguro(
                                      forzarLimpiarViajeActivo: true,
                                    ),
                                )
                            : _manejarEscapeClienteEnCurso),
                    icon: _yendoAlInicio
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white70,
                            ),
                          )
                        : const Icon(Icons.home_work_rounded, size: 20),
                    label: Text(
                      _yendoAlInicio ? 'Volviendo…' : 'Volver a RAI',
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white70,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _abrirFlujoPostViaje({
    required String viajeId,
    required String uid,
    Map<String, dynamic>? viajeDataSemilla,
  }) async {
    if (await CorporativoTaxistaService.debeOcultarEnAppClientePorId(
      viajeId,
      semilla: viajeDataSemilla,
    )) {
      await ClientePostViajeReopenGuard.markCompleted(
        viajeId: viajeId,
        uidCliente: uid.trim().isEmpty ? null : uid,
      );
      return;
    }

    if (_postViajeFlujoIniciadoParaViajeId == viajeId) return;
    if (ClientePostViajeReopenGuard.shouldSuppress(
      viajeId,
      viajeData: viajeDataSemilla,
    )) {
      return;
    }
    if (await ClientePostViajeReopenGuard.shouldSuppressAsync(
      viajeId,
      viajeData: viajeDataSemilla,
    )) {
      return;
    }

    _postViajeRequiereAccionManual = false;
    _postViajeManualViajeId = null;
    _postViajeManualSemilla = null;

    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();

    var facturaMostrada = false;
    try {
      ClientePostViajeReopenGuard.markOpened(viajeId);
      // Factura primero (navigator raíz): no depende del overlay del shell.
      final bool facturaAbierta =
      await PostViajeClienteNav.abrirFacturaYFlujo(
        context: context,
        viajeId: viajeId,
        viajeDataSemilla: viajeDataSemilla,
      );
      if (!facturaAbierta) {
        throw StateError('No se pudo abrir la factura (app en segundo plano).');
      }
      facturaMostrada = true;
      _postViajeFlujoIniciadoParaViajeId = viajeId;
      final String? uidCierre = uid.trim().isNotEmpty ? uid : null;
      await ClientePostViajeReopenGuard.markCompleted(
        viajeId: viajeId,
        uidCliente: uidCierre,
      );
    } catch (e, st) {
      debugPrint('[PostViaje] navegación post-viaje falló: $e\n$st');
      ActiveTripService.cerrarFlujoPostViajeCliente();
      ClientePostViajeReopenGuard.clearOpened(viajeId);
      _postViajeFlujoIniciadoParaViajeId = '';
      _navPostViajeParaId = null;
      _postViajeRequiereAccionManual = true;
      _postViajeManualViajeId = viajeId;
      _postViajeManualSemilla = viajeDataSemilla != null
          ? Map<String, dynamic>.from(viajeDataSemilla)
          : null;
      if (mounted) setState(() {});
    } finally {
      ActiveTripService.cancelarMantenimientoOverlayViaje();
      if (facturaMostrada) {
      try {
        await ActiveTripService.prepararSalidaClienteAlInicio(
          uid: uid,
          viajeId: viajeId,
          forzarLimpieza: true,
        ).timeout(
          const Duration(seconds: 12),
          onTimeout: () {},
        );
      } catch (_) {}
      if (mounted) setState(_limpiarCacheCierreViaje);
      }
    }
  }

  Future<void> _reintentarPostViajeManual() async {
    final String viajeId = (_postViajeManualViajeId ?? '').trim();
    if (viajeId.isEmpty || _abriendoFlujoPostViaje) return;
    final String? uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) return;
    _postViajeRequiereAccionManual = false;
    _navPostViajeParaId = viajeId;
    _abriendoFlujoPostViaje = true;
    try {
      await _abrirFlujoPostViaje(
        viajeId: viajeId,
        uid: uid,
        viajeDataSemilla: _postViajeManualSemilla,
      );
    } finally {
      _abriendoFlujoPostViaje = false;
    }
  }

  bool _viajeClienteCompletadoParaPostViaje(Map<String, dynamic> d) {
    if (d['completado'] == true) return true;
    final String st = EstadosViaje.normalizar((d['estado'] ?? '').toString());
    return st == EstadosViaje.completado;
  }

  bool _viajeClienteCanceladoORechazado(Map<String, dynamic> d) {
    final String st = EstadosViaje.normalizar((d['estado'] ?? '').toString());
    if (st == EstadosViaje.cancelado || st == EstadosViaje.rechazado) {
      return true;
    }
    // Legado: taxista cancelaba republicando a pendiente — igual es cierre.
    final String canceladoPor = (d['canceladoPor'] ?? '').toString().trim();
    if (canceladoPor == 'taxista' || canceladoPor == 'taxista_forzado') {
      return st == EstadosViaje.pendiente || st == 'pendiente_admin';
    }
    return false;
  }

  Widget _pantallaTransicionCierre({
    required String mensaje,
    bool mostrarBotonInicio = false,
  }) {
    if (mostrarBotonInicio) {
      _programarSalidaAutomaticaSinViaje();
    }
    return ColoredBox(
      color: const Color(0xFF0A0A0A),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!mostrarBotonInicio)
                  const SizedBox(
                    width: 40,
                    height: 40,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.greenAccent,
                    ),
                  ),
                if (!mostrarBotonInicio) const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    mensaje,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 14,
                      height: 1.35,
                    ),
                  ),
                ),
                if (mostrarBotonInicio) ...[
                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _yendoAlInicio
                            ? null
                            : () => unawaited(
                                  _irAlInicioSeguro(
                                      forzarLimpiarViajeActivo: true),
                                ),
                        icon: _yendoAlInicio
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.home_rounded, size: 20),
                        label: Text(
                          _yendoAlInicio ? 'Volviendo…' : 'Volver al inicio',
                        ),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          textStyle: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ),
                ],
                if (_postViajeRequiereAccionManual &&
                    (_postViajeManualViajeId ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _abriendoFlujoPostViaje
                            ? null
                            : () => unawaited(_reintentarPostViajeManual()),
                        icon: const Icon(Icons.receipt_long_rounded),
                        label: const Text('Ver recibo del viaje'),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _yendoAlInicio
                            ? null
                            : () => unawaited(
                                  _irAlInicioSeguro(
                                      forzarLimpiarViajeActivo: true),
                                ),
                        icon: const Icon(Icons.home_rounded),
                        label: const Text('Volver al inicio'),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Una sola salida al inicio tras cancelación (evita pestañeo por streams).
  Future<void> _iniciarSalidaTrasCancelacion({
    required String viajeId,
    required Map<String, dynamic> data,
    required String origen,
  }) async {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    if (_salidaCierreIniciadaParaViajeId == id) return;
    _salidaCierreIniciadaParaViajeId = id;

    print('[VIAJE_ACTIVO] cliente $origen: salida única tras cancelación $id');
    ActiveTripService.liberarClienteTrasCancelacionOViajeTerminal(id);
    _stopClienteUbicacionEnViaje();
    _limpiarCacheCierreViaje();

    final String canceladoPor = (data['canceladoPor'] ?? '').toString().trim();
    final bool porConductor =
        canceladoPor == 'taxista' || canceladoPor == 'taxista_forzado';
    final String estN =
        EstadosViaje.normalizar((data['estado'] ?? '').toString());
    final String uid = FirebaseAuth.instance.currentUser?.uid ?? '';

    // Limpieza en paralelo; no bloquear la navegación.
    unawaited(() async {
      if (uid.isNotEmpty) {
        try {
          await FirebaseFirestore.instance.collection('usuarios').doc(uid).set({
            'viajeActivoId': '',
            'siguienteViajeId': '',
            'updatedAt': FieldValue.serverTimestamp(),
            'actualizadoEn': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true)).timeout(const Duration(seconds: 6));
        } catch (_) {}
      }
      if (porConductor &&
          (estN == EstadosViaje.pendiente || estN == 'pendiente_admin')) {
        try {
          await FirebaseFirestore.instance.collection('viajes').doc(id).set({
            'estado': EstadosViaje.cancelado,
            'aceptado': false,
            'rechazado': true,
            'activo': false,
            'republicado': false,
            'uidTaxista': '',
            'taxistaId': '',
            'canceladoPor': 'taxista',
            'updatedAt': FieldValue.serverTimestamp(),
            'actualizadoEn': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true)).timeout(const Duration(seconds: 6));
        } catch (_) {}
      }
    }());

    if (!mounted) return;
    if (porConductor && !_snackCancelConductorMostrado) {
      _snackCancelConductorMostrado = true;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El conductor canceló el viaje.'),
          backgroundColor: Color(0xFFB45309),
          duration: Duration(seconds: 3),
        ),
      );
    }

    if (!mounted) return;
    try {
      await _irAlInicioSeguro(forzarLimpiarViajeActivo: true);
    } catch (_) {}
  }

  bool _viajeClienteSigueOperativoEnPantalla(Map<String, dynamic> data) {
    if (_viajeClienteCompletadoParaPostViaje(data)) return false;
    if (_viajeClienteCanceladoORechazado(data)) return false;
    final String st =
        EstadosViaje.normalizar((data['estado'] ?? '').toString());
    if (EstadosViaje.esAceptado(st) ||
        EstadosViaje.esEnCaminoPickup(st) ||
        EstadosViaje.esAbordo(st) ||
        EstadosViaje.esEnCurso(st)) {
      return true;
    }
    final String tid =
        (data['uidTaxista'] ?? data['taxistaId'] ?? '').toString().trim();
    // Claim en curso: el taxista ya está, el estado puede ir un snapshot atrasado.
    return tid.isNotEmpty;
  }

  void _manejarViajeCerradoSiCorresponde({
    required String viajeId,
    required String uid,
    required Map<String, dynamic> data,
    required String origen,
  }) {
    if (_viajeIdCanceladoPorCliente == viajeId) {
      return;
    }
    // Aceptación / pickup / a bordo / en curso: permanecer en viaje en curso.
    if (_viajeClienteSigueOperativoEnPantalla(data)) {
      return;
    }
    if (!_viajeClienteCompletadoParaPostViaje(data) &&
        !_viajeClienteCanceladoORechazado(data)) {
      return;
    }
    if (_viajeClienteCompletadoParaPostViaje(data)) {
      ActiveTripService.marcarFlujoPostViajeCliente(viajeId);
      print('[VIAJE_ACTIVO] cliente $origen: viaje completado → post-viaje');
      _programarFlujoPostViaje(
        viajeId: viajeId,
        uid: uid,
        viajeDataSemilla: Map<String, dynamic>.from(data),
      );
      return;
    }
    if (_viajeClienteCanceladoORechazado(data)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_iniciarSalidaTrasCancelacion(
          viajeId: viajeId,
          data: data,
          origen: origen,
        ));
      });
    }
  }

  Future<void> _salirTrasCancelacionExitosa() async {
    if (!mounted) return;
    final String vidCancelado = (_viajeIdCanceladoPorCliente ?? '').trim();
    if (vidCancelado.isNotEmpty) {
      ActiveTripService.liberarClienteTrasCancelacionOViajeTerminal(
        vidCancelado,
      );
    }
    setState(() {
      _cancelandoViajeCliente = false;
      _limpiarCacheCierreViaje();
    });
    final ScaffoldMessengerState? messenger =
        ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      const SnackBar(
        content: Text('Viaje cancelado correctamente.'),
        backgroundColor: Color(0xFF166534),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!mounted) return;
    await _irAlInicioSeguro(forzarLimpiarViajeActivo: true);
    _viajeIdCanceladoPorCliente = null;
  }

  Future<bool> _cancelacionYaAplicadaEnServidor(String viajeId) async {
    return _viajeQuedoCanceladoEnServidor(viajeId);
  }

  void _programarFlujoPostViaje({
    required String viajeId,
    required String uid,
    Map<String, dynamic>? viajeDataSemilla,
  }) {
    if (_abriendoFlujoPostViaje) return;
    if (_navPostViajeParaId == viajeId && !_postViajeRequiereAccionManual) {
      return;
    }
    if (ClientePostViajeReopenGuard.shouldSuppress(
      viajeId,
      viajeData: viajeDataSemilla,
    )) {
      return;
    }
    _navPostViajeParaId = viajeId;
    _abriendoFlujoPostViaje = true;
    _postViajeTimeoutTimer?.cancel();
    _postViajeTimeoutTimer = Timer(const Duration(seconds: 18), () {
      if (!mounted) return;
      if (_postViajeFlujoIniciadoParaViajeId == viajeId) return;
      if (_postViajeRequiereAccionManual) return;
      ActiveTripService.cerrarFlujoPostViajeCliente();
      _postViajeRequiereAccionManual = true;
      _postViajeManualViajeId = viajeId;
      _postViajeManualSemilla = viajeDataSemilla != null
          ? Map<String, dynamic>.from(viajeDataSemilla)
          : null;
      setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (!mounted) return;
        await _abrirFlujoPostViaje(
          viajeId: viajeId,
          uid: uid,
          viajeDataSemilla: viajeDataSemilla,
        );
      } finally {
        _postViajeTimeoutTimer?.cancel();
        _abriendoFlujoPostViaje = false;
      }
    });
  }

  String _uidTaxistaDelViaje(Viaje v, [Map<String, dynamic>? data]) {
    final String a = v.uidTaxista.trim();
    if (a.isNotEmpty) return a;
    final String b = v.taxistaId.trim();
    if (b.isNotEmpty) return b;
    if (data == null) return '';
    return (data['uidTaxista'] ?? data['taxistaId'] ?? '').toString().trim();
  }

  /// Pago AZUL: solo después de abordar (código verificado o en ruta).
  bool _mostrarSelectorMetodoPagoCliente(
    Viaje v,
    String estadoBase,
    Map<String, dynamic> data,
  ) {
    if (_uidTaxistaDelViaje(v, data).isEmpty) return false;
    if (EstadosViaje.esTerminal(estadoBase)) return false;
    if (MetodoPagoViaje.tarjetaPagadoVerificado(data)) return false;
    return EstadosViaje.esAceptado(estadoBase) ||
        EstadosViaje.esEnCaminoPickup(estadoBase) ||
        EstadosViaje.esAbordo(estadoBase) ||
        EstadosViaje.esEnCurso(estadoBase);
  }

  /// Pago AZUL: solo después de abordar (código verificado o en ruta).
  bool _mostrarPagoTarjetaCliente(
    Viaje v,
    String estadoBase,
    Map<String, dynamic> data, {
    required bool codigoVerificado,
  }) {
    if (!MetodoPagoViaje.esTarjeta(_metodoPagoViaje(v, data))) return false;
    if (_uidTaxistaDelViaje(v, data).isEmpty) return false;
    if (EstadosViaje.esTerminal(estadoBase)) return false;
    if (MetodoPagoViaje.tarjetaPagadoVerificado(data)) return false;
    if (codigoVerificado) return true;
    return EstadosViaje.esAbordo(estadoBase) ||
        EstadosViaje.esEnCurso(estadoBase);
  }

  /// Aviso previo: conductor asignado pero cliente aún no subió.
  bool _mostrarAvisoTarjetaPreAbordo(
    Viaje v,
    String estadoBase,
    Map<String, dynamic> data,
  ) {
    if (!MetodoPagoViaje.esTarjeta(_metodoPagoViaje(v, data))) return false;
    if (_uidTaxistaDelViaje(v, data).isEmpty) return false;
    if (EstadosViaje.esTerminal(estadoBase)) return false;
    if (MetodoPagoViaje.tarjetaPagadoVerificado(data)) return false;
    if (EstadosViaje.esAbordo(estadoBase) ||
        EstadosViaje.esEnCurso(estadoBase)) {
      return false;
    }
    return EstadosViaje.esAceptado(estadoBase) ||
        EstadosViaje.esEnCaminoPickup(estadoBase);
  }

  bool _mostrarTarjetaPagadaCliente(
    Viaje v,
    String estadoBase,
    Map<String, dynamic> data,
  ) {
    if (!MetodoPagoViaje.esTarjeta(_metodoPagoViaje(v, data))) return false;
    if (EstadosViaje.esTerminal(estadoBase)) return false;
    return MetodoPagoViaje.tarjetaPagadoVerificado(data);
  }

  bool _mostrarPagoEfectivoCliente(
    Viaje v,
    String estadoBase,
    Map<String, dynamic> data, {
    required bool codigoVerificado,
  }) {
    final String metodo = _metodoPagoViaje(v, data);
    if (!MetodoPagoViaje.esEfectivo(metodo)) return false;
    if (_uidTaxistaDelViaje(v, data).isEmpty) return false;
    if (EstadosViaje.esTerminal(estadoBase)) return false;
    if (!MetodoPagoViaje.cambioDesdeTarjetaAEfectivo(data)) return false;
    return codigoVerificado ||
        EstadosViaje.esAbordo(estadoBase) ||
        EstadosViaje.esEnCurso(estadoBase);
  }

  String _metodoPagoViaje(Viaje v, Map<String, dynamic> data) {
    return ClienteMetodoPagoViajeUi.resolver(
      viajeId: v.id,
      metodoRemoto: (data['metodoPago'] ?? v.metodoPago).toString(),
    );
  }

  double _tarifaBaseViaje(Viaje v, Map<String, dynamic> data) {
    final p = data['precio'];
    if (p is num && p.isFinite && p > 0) return p.toDouble();
    return v.precio;
  }

  /// Total mostrado al cliente (tarjeta = tarifa + cargo servicio).
  double _montoTotalClienteMostrado(Viaje v, Map<String, dynamic> data) {
    final base = _tarifaBaseViaje(v, data);
    final cat = MetodoPagoViaje.asientoCategoria(_metodoPagoViaje(v, data));
    return CalculadoraCostosService.totalPasajero(base, cat);
  }

  /// El selector ya guardó la elección en [ClienteMetodoPagoViajeUi]; aquí solo
  /// se repinta el sheet (datos de transferencia, avisos de tarjeta, etc.).
  void _aplicarMetodoPagoUiOptimista(String categoria) {
    if (!mounted) return;
    setState(() {});
  }

  Widget _wrapSelectorMetodoPago({
    required Viaje v,
    required Map<String, dynamic> data,
    required String estadoEfectivo,
  }) {
    if (!_mostrarSelectorMetodoPagoCliente(v, estadoEfectivo, data)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        type: MaterialType.transparency,
      child: ViajeMetodoPagoSelector(
        viajeId: v.id,
        metodoPagoActual: (data['metodoPago'] ?? v.metodoPago).toString(),
          tarifaBaseRd: _tarifaBaseViaje(v, data),
        fondoOscuro: true,
        onMetodoSeleccionado: _aplicarMetodoPagoUiOptimista,
        ),
      ),
    );
  }

  List<Widget> _buildClienteBloqueTransferenciaActivaWidgets({
    required Viaje v,
    required Map<String, dynamic> data,
    required String estadoEfectivo,
  }) {
    if (!_mostrarDatosTransferenciaCliente(v, estadoEfectivo, data)) {
      return const <Widget>[];
    }
    return <Widget>[
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF10231A),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Colors.greenAccent.withValues(alpha: 0.35),
            ),
          ),
          child: Text(
            EstadosViaje.esAbordo(estadoEfectivo) ||
                    EstadosViaje.esEnCurso(estadoEfectivo)
                ? 'Ya estás a bordo o en camino al destino. '
                    'Transferí a la cuenta del conductor abajo y conservá el comprobante. '
                    'Al cerrar el viaje verás la factura oficial.'
                : 'Conductor asignado. Transferí a la cuenta de abajo '
                    'cuando quieras; conservá el comprobante.',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 13,
              height: 1.35,
            ),
          ),
        ),
      ),
      _buildDatosBancarios(
        v,
        _uidTaxistaDelViaje(v, data),
        v.precio,
        data,
      ),
      const SizedBox(height: 12),
    ];
  }

  /// Cuenta del conductor: en cuanto hay taxista asignado y pago transferencia.
  bool _mostrarDatosTransferenciaCliente(
    Viaje v,
    String estadoBase,
    Map<String, dynamic> data,
  ) {
    if (!MetodoPagoViaje.esTransferencia(_metodoPagoViaje(v, data))) {
      return false;
    }
    if (_uidTaxistaDelViaje(v, data).isEmpty) return false;
    if (EstadosViaje.esTerminal(estadoBase)) return false;
    return EstadosViaje.esAceptado(estadoBase) ||
        EstadosViaje.esEnCaminoPickup(estadoBase) ||
        EstadosViaje.esAbordo(estadoBase) ||
        EstadosViaje.esEnCurso(estadoBase);
  }

  /// Sin conductor aún: aviso breve (sin números de cuenta).
  bool _mostrarAvisoTransferenciaPreAbordo(
    Viaje v,
    String estadoBase,
    Map<String, dynamic> data,
  ) {
    if (!MetodoPagoViaje.esTransferencia(_metodoPagoViaje(v, data))) {
      return false;
    }
    if (_uidTaxistaDelViaje(v, data).isNotEmpty) return false;
    if (EstadosViaje.esTerminal(estadoBase)) return false;
    return EstadosViaje.esPendiente(estadoBase) ||
        estadoBase.trim().toLowerCase() == 'pendiente_admin';
  }

  Future<void> _deleteOrCancelEstricto(Viaje v) async {
    if (_cancelandoViajeCliente) return;
    final String uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isEmpty) return;

    if (!EstadosViaje.estadoEsCancelableApp(v.estado)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              EstadosViaje.esEstadoSinCancelacionApp(v.estado)
                  ? EstadosViaje.mensajeNoCancelarViajeTrasAbordarApp
                  : 'No se puede cancelar este viaje en su estado actual.',
            ),
          ),
        );
      return;
    }

    final TextEditingController motivoCtrl = TextEditingController();
    String? errorMotivo;
    String? motivo;
    try {
      motivo = await showDialog<String>(
        context: context,
        barrierDismissible: true,
        builder: (BuildContext ctx) {
          final cs = Theme.of(ctx).colorScheme;
          final onSurface = cs.onSurface;
          return StatefulBuilder(
            builder:
                (BuildContext ctx, void Function(void Function()) setLocal) {
              return AlertDialog(
                backgroundColor: cs.surface,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20)),
                title: Row(
                  children: [
                    Icon(Icons.cancel_outlined,
                        color: Colors.redAccent.shade200, size: 26),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Cancelar viaje',
                        style: TextStyle(
                          color: onSurface,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Solo puedes cancelar antes de que el viaje esté a bordo o en ruta. '
                        'Si ya vas en marcha con el conductor, usa soporte ante una emergencia real.',
                        style: TextStyle(
                          color: onSurface.withValues(alpha: 0.88),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Si cancelas ahora:',
                        style: TextStyle(
                          color: onSurface.withValues(alpha: 0.9),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _cancelBullet(
                        'Si hay conductor asignado, recibirá la cancelación.',
                        onSurface,
                      ),
                      _cancelBullet(
                        'Las cancelaciones frecuentes o sin causa clara pueden revisarse y afectar el uso de la app.',
                        onSurface,
                      ),
                      _cancelBullet(
                        'En los primeros 60 s el pedido a veces se elimina; después queda registro de cancelación.',
                        onSurface,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Escribe el motivo (obligatorio, mínimo 12 caracteres):',
                        style: TextStyle(
                            color: onSurface.withValues(alpha: 0.85),
                            fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: motivoCtrl,
                        maxLines: 3,
                        style: TextStyle(color: onSurface),
                        decoration: InputDecoration(
                          hintText:
                              'Ej.: Cambio de planes / dirección incorrecta / demora…',
                          hintStyle: TextStyle(
                              color: onSurface.withValues(alpha: 0.45)),
                          filled: true,
                          fillColor: onSurface.withValues(alpha: 0.06),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12)),
                          errorText: errorMotivo,
                        ),
                        onChanged: (_) {
                          if (errorMotivo != null) {
                            setLocal(() => errorMotivo = null);
                          }
                        },
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop<String>(ctx),
                    style: TextButton.styleFrom(foregroundColor: cs.primary),
                    child: const Text('No, conservar viaje'),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.redAccent,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () {
                      final t = motivoCtrl.text.trim();
                      if (t.length < 12) {
                        setLocal(() => errorMotivo =
                            'Indica un motivo de al menos 12 caracteres.');
                        return;
                      }
                      Navigator.pop<String>(ctx, t);
                    },
                    child: const Text('Confirmar cancelación'),
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      // No liberar el controlador de inmediato: al cerrar el diálogo aún corre
      // su animación de salida y el TextField se reconstruye. Si se hace dispose
      // sincrónico, usa un controlador ya destruido y rompe la pantalla.
      // Se espera a que termine la transición de cierre.
      Future<void>.delayed(
        const Duration(milliseconds: 500),
        motivoCtrl.dispose,
      );
    }

    if (motivo == null || motivo.isEmpty) {
      return;
    }

    if (mounted) {
      setState(() {
        _cancelandoViajeCliente = true;
        _viajeIdCanceladoPorCliente = v.id;
      });
    }

    try {
      await _runWithBlocking(() async {
        // Siempre cancelar vía CF/repo (delete de viajes está denegado en rules).
        await ViajesRepo.cancelarPorCliente(
          viajeId: v.id,
          uidCliente: uid,
          motivo: motivo,
        );

        await _limpiarActivoDelUsuario(uid);
      });
    } on FirebaseException catch (e) {
      if (await _cancelacionYaAplicadaEnServidor(v.id)) {
        await _salirTrasCancelacionExitosa();
        return;
      }
      if (!mounted) return;
      final String detalle = errorAuthEs(e);
      _viajeIdCanceladoPorCliente = null;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              e.code == 'permission-denied'
                  ? 'No se pudo cancelar: permiso denegado. Si acabas de entrar, vuelve a iniciar sesión o prueba otra red.'
                  : 'No se pudo cancelar: $detalle',
            ),
          ),
        );
      if (mounted) setState(() => _cancelandoViajeCliente = false);
      return;
    } on TimeoutException catch (e) {
      if (await _cancelacionYaAplicadaEnServidor(v.id)) {
        await _salirTrasCancelacionExitosa();
        return;
      }
      if (!mounted) return;
      _viajeIdCanceladoPorCliente = null;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
              content: Text(e.message ?? 'La cancelación tardó demasiado.')),
        );
      if (mounted) setState(() => _cancelandoViajeCliente = false);
      return;
    } catch (e) {
      final String lower = e.toString().toLowerCase();
      if ((lower.contains('permission-denied') ||
              lower.contains('permission_denied') ||
              lower.contains('ya está cerrado') ||
              lower.contains('cerrado')) &&
          await _cancelacionYaAplicadaEnServidor(v.id)) {
        await _salirTrasCancelacionExitosa();
        return;
      }
      if (!mounted) return;
      _viajeIdCanceladoPorCliente = null;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('No se pudo cancelar el viaje: $e')),
        );
      if (mounted) setState(() => _cancelandoViajeCliente = false);
      return;
    }

    await _salirTrasCancelacionExitosa();
  }

  bool _clienteEsperandoChoferEnSheet({
    required Viaje v,
    required String estadoBase,
    Map<String, dynamic>? data,
  }) {
    if (v.esTurismo) {
      final Map<String, dynamic> doc = data ??
          <String, dynamic>{
            'tipoServicio': v.tipoServicio,
            'estado': estadoBase,
            'uidTaxista': v.uidTaxista,
            'taxistaId': v.uidTaxista,
            'aceptado': v.aceptado,
            'completado': false,
            'esAhora': v.esAhora,
            'programado': v.programado,
          };
      return AsignacionTurismoRepo.viajeTurismoEsperandoChofer(doc);
    }
    return v.uidTaxista.isEmpty &&
        (estadoBase == EstadosViaje.pendiente ||
            estadoBase == EstadosViaje.pendientePago ||
            estadoBase == 'pendiente_admin');
  }

  // Watch viaje doc
  void _stopTurismoReasignacionTimer() {
    _turismoReasignacionTimer?.cancel();
    _turismoReasignacionTimer = null;
    _turismoReasignacionViajeId = '';
  }

  void _syncTurismoReasignacion(String viajeId, Map<String, dynamic> d) {
    if (!AsignacionTurismoRepo.viajeTurismoEsperandoChofer(d)) {
      _stopTurismoReasignacionTimer();
      return;
    }
    if (!AsignacionTurismoRepo.estadoPermiteAutoAsignacionTurismo(d)) {
      _stopTurismoReasignacionTimer();
      return;
    }
    if (_turismoReasignacionTimer != null &&
        _turismoReasignacionViajeId == viajeId) {
      return;
    }
    _stopTurismoReasignacionTimer();
    _turismoReasignacionViajeId = viajeId;
    unawaited(_intentarTurismoReasignacionSilenciosa(viajeId));
    _turismoReasignacionTimer = Timer.periodic(
      const Duration(seconds: 35),
      (_) => unawaited(_intentarTurismoReasignacionSilenciosa(viajeId)),
    );
  }

  Future<void> _intentarTurismoReasignacionSilenciosa(String viajeId) async {
    if (_turismoReasignacionEnCurso || !mounted) return;
    _turismoReasignacionEnCurso = true;
    try {
      await AsignacionTurismoRepo.intentarAsignacionAutomatica(
        viajeId: viajeId,
        radioKm: 55,
      );
    } catch (_) {
      // El stream del viaje reflejará nueva asignación o pool turístico.
    } finally {
      _turismoReasignacionEnCurso = false;
    }
  }

  void _intentarRedirigirEsperaTurismo(
    String viajeId,
    Map<String, dynamic> data,
  ) {
    if (!ClientePantallaViajeActivo.debeMostrarEsperaTurismo(data)) {
      if (_turismoRedirEsperaViajeId == viajeId) {
        _turismoRedirEsperaViajeId = null;
      }
      return;
    }
    if (_turismoRedirEsperaViajeId == viajeId || _turismoRedirEsperaEnCurso) {
      return;
    }
    _turismoRedirEsperaViajeId = viajeId;
    _stopTurismoReasignacionTimer();

    if (widget.delegarEsperaTurismoAlRouter) {
      return;
    }

    _turismoRedirEsperaEnCurso = true;
    final NavigatorState? navRoot = Navigator.of(context, rootNavigator: true);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        await NavigationService.clearAndGoPage(
          preNav: navRoot,
          page: const ClientePantallaViajeActivo(),
        );
      } finally {
        if (mounted) _turismoRedirEsperaEnCurso = false;
      }
    });
  }


  /// Si el conductor cancela: una sola salida (sin bucle de streams).
  void _avisarSiConductorCancelo(
    Map<String, dynamic> d,
    String estN,
    String viajeIdWatch,
  ) {
    final String canceladoPor = (d['canceladoPor'] ?? '').toString().trim();
    if (canceladoPor != 'taxista' && canceladoPor != 'taxista_forzado') return;

    final dynamic ts = d['canceladoTaxistaEn'];
    DateTime? cancelTs;
    if (ts is Timestamp) cancelTs = ts.toDate();
    if (ts is DateTime) cancelTs = ts;
    if (cancelTs == null) return;

    final bool reciente =
        DateTime.now().difference(cancelTs) < const Duration(minutes: 5);
    final bool yaAvisado = _cancelacionTaxistaAvisada == cancelTs;
    if (!reciente || yaAvisado) return;
    _cancelacionTaxistaAvisada = cancelTs;

    final bool salirYa = estN == EstadosViaje.cancelado ||
        estN == EstadosViaje.pendiente ||
        estN == 'pendiente_admin' ||
        estN == EstadosViaje.rechazado;
    if (!salirYa || !mounted) return;

    final String viajeId = viajeIdWatch.trim();
    if (viajeId.isEmpty) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_iniciarSalidaTrasCancelacion(
        viajeId: viajeId,
        data: d,
        origen: 'watchDocCancelTaxista',
      ));
    });
  }

  List<Widget> _buildClientePantallaAbordoWidgets({
    required Viaje v,
    required Map<String, dynamic> data,
    required String estadoEfectivo,
    required String codigoVerificacion,
    required bool codigoVerificado,
    required bool mostrarCodigoCliente,
  }) {
    return <Widget>[
      const ClienteViajeProgresoStepper(pasoActivo: 3),
      const SizedBox(height: 14),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: <Color>[Color(0xFF1A2E1A), Color(0xFF0F1A12)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.greenAccent.withValues(alpha: 0.45)),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.airline_seat_recline_normal_rounded,
                    color: Colors.greenAccent, size: 24),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Ya estás a bordo',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 8),
            Text(
              'Dicta el código de 6 dígitos a tu conductor. Él lo ingresa en su '
              'app para iniciar el viaje. Abajo eliges cómo pagar.',
              style:
                  TextStyle(color: Colors.white70, height: 1.4, fontSize: 13.5),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      _buildCodigoVerificacionClienteSection(
          codigoVerificacion: codigoVerificacion,
          codigoVerificado: codigoVerificado,
          estadoBase: estadoEfectivo,
          mostrarCodigo: mostrarCodigoCliente,
          esMotor: v.esMotor,
  viajeIdParaActualizar: v.id,
      ),
      _viajeSheetDivider('Forma de pago'),
      _wrapSelectorMetodoPago(
        v: v,
        data: data,
        estadoEfectivo: estadoEfectivo,
      ),
      ..._buildClienteBloqueTransferenciaActivaWidgets(
        v: v,
        data: data,
        estadoEfectivo: estadoEfectivo,
      ),
      if (_mostrarPagoTarjetaCliente(
        v,
        estadoEfectivo,
        data,
        codigoVerificado: codigoVerificado,
      )) ...[
        RaiPagoTarjetaPanel(
          viajeId: v.id,
          viajeData: data,
          montoRd: _montoTotalClienteMostrado(v, data),
          fondoOscuro: true,
          role: 'cliente',
          modoViajeEnCurso: true,
        ),
        const SizedBox(height: 12),
      ] else if (MetodoPagoViaje.esTarjeta(_metodoPagoViaje(v, data))) ...[
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1F2E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.deepPurpleAccent.withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              PagoTarjetaClienteGate.bloqueado
                  ? 'Pago con tarjeta: por ahora usá efectivo o transferencia al conductor. '
                      'Cuando esté activo podrás pagar aquí antes de llegar al destino.'
                  : 'Pago con tarjeta: al verificar el código con el '
                      'conductor podrás pagar desde aquí antes de llegar al destino.',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        ),
      ],
      const SizedBox(height: 8),
      Row(
        children: <Widget>[
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _llamarConductorCliente(v),
              icon: const Icon(Icons.phone_rounded, size: 18),
              label: const Text('Llamar'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white70,
                side: BorderSide(color: Colors.white.withValues(alpha: 0.22)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _whatsAppConductorCliente(v),
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
              label: const Text('WhatsApp'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white70,
                side: BorderSide(color: Colors.white.withValues(alpha: 0.22)),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
    ];
  }

  /// Pago durante pickup (conductor en camino): PIN + forma de pago.
  List<Widget> _buildClienteSeccionPagoPickupWidgets({
    required Viaje v,
    required Map<String, dynamic> data,
    required String estadoEfectivo,
    required String codigoVerificacion,
    required bool codigoVerificado,
    required bool mostrarCodigoCliente,
  }) {
    return <Widget>[
      _viajeSheetDivider('Forma de pago'),
      _wrapSelectorMetodoPago(
        v: v,
        data: data,
        estadoEfectivo: estadoEfectivo,
      ),
      if (_mostrarAvisoTarjetaPreAbordo(v, estadoEfectivo, data))
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1F2E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.deepPurpleAccent.withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              PagoTarjetaClienteGate.bloqueado
                  ? 'Pago con tarjeta: al subir al vehículo verás el código. '
                      'Por ahora elegí efectivo o transferencia al conductor.'
                  : 'Pago con tarjeta: al subir al vehículo verás el código y podrás '
                      'pagar con AZUL desde esta pantalla.',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        ),
      if (_mostrarAvisoTransferenciaPreAbordo(v, estadoEfectivo, data))
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1F2E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.amberAccent.withValues(alpha: 0.35),
              ),
            ),
            child: const Text(
              'Pago por transferencia: al subir verás la cuenta del conductor '
              'para transferirle directamente.',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        ),
      ..._buildClienteBloqueTransferenciaActivaWidgets(
        v: v,
        data: data,
        estadoEfectivo: estadoEfectivo,
      ),
    ];
  }

  List<Widget> _buildClienteSeccionPinYPagoWidgets({
    required Viaje v,
    required Map<String, dynamic> data,
    required String estadoEfectivo,
    required String codigoVerificacion,
    required bool codigoVerificado,
    required bool mostrarCodigoCliente,
    required bool incluirTarjetaConductor,
  }) {
    return <Widget>[
      if (incluirTarjetaConductor) ...[
        _buildDriverCard(v, soloDatosConductor: true),
        const SizedBox(height: 16),
      ],
      _buildCodigoVerificacionClienteSection(
          codigoVerificacion: codigoVerificacion,
          codigoVerificado: codigoVerificado,
          estadoBase: estadoEfectivo,
          mostrarCodigo: mostrarCodigoCliente,
          esMotor: v.esMotor,
  viajeIdParaActualizar: v.id,
      ),
      _wrapSelectorMetodoPago(
        v: v,
        data: data,
        estadoEfectivo: estadoEfectivo,
      ),
      if (_mostrarAvisoTarjetaPreAbordo(v, estadoEfectivo, data))
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1F2E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.deepPurpleAccent.withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              PagoTarjetaClienteGate.bloqueado
                  ? 'Pago con tarjeta: cuando subas al vehículo verás el código. '
                      'Por ahora usá efectivo o transferencia al conductor.'
                  : 'Pago con tarjeta: cuando subas al vehículo y verifiques el código '
                      'con el conductor, verás el botón para pagar desde la app.',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        ),
      if (_mostrarAvisoTransferenciaPreAbordo(v, estadoEfectivo, data))
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1F2E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.amberAccent.withValues(alpha: 0.35),
              ),
            ),
            child: const Text(
              'Pago por transferencia: en cuanto se asigne un conductor '
              'verás aquí su cuenta bancaria para transferirle directamente.',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        ),
      ..._buildClienteBloqueTransferenciaActivaWidgets(
        v: v,
        data: data,
        estadoEfectivo: estadoEfectivo,
      ),
      if (_mostrarPagoTarjetaCliente(
        v,
        estadoEfectivo,
        data,
        codigoVerificado: codigoVerificado,
      )) ...[
        const SizedBox(height: 12),
        RaiPagoTarjetaPanel(
          viajeId: v.id,
          viajeData: data,
          montoRd: _montoTotalClienteMostrado(v, data),
          fondoOscuro: true,
          role: 'cliente',
          modoViajeEnCurso: true,
        ),
        const SizedBox(height: 16),
      ] else if (_mostrarTarjetaPagadaCliente(v, estadoEfectivo, data)) ...[
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF10231A),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Colors.greenAccent.withValues(alpha: 0.45),
            ),
          ),
          child: const Row(
            children: [
              Icon(Icons.check_circle_outline, color: Colors.greenAccent),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Pago con tarjeta confirmado. '
                  'Al finalizar el viaje verás tu recibo.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ] else if (_mostrarPagoEfectivoCliente(
        v,
        estadoEfectivo,
        data,
        codigoVerificado: codigoVerificado,
      )) ...[
        const SizedBox(height: 12),
        EfectivoPagoClienteBanner(
          montoRd: v.precio,
          desdeTarjeta: true,
        ),
        const SizedBox(height: 16),
      ],
    ];
  }


  /// Ida y vuelta: el cliente pagó el regreso, así que tiene que ver en qué
  /// tramo va y que el chofer está obligado a devolverlo.
  Widget _bannerIdaYVuelta(Viaje v) {
    if (!v.idaYVuelta) return const SizedBox.shrink();
    if (!EstadosViaje.esEnCurso(_normEstadoViaje(v))) {
      return const SizedBox.shrink();
    }
    final bool volviendo = v.regresoEnCurso;
    if (!volviendo && !v.regresoPendiente) return const SizedBox.shrink();

    final Color color =
        volviendo ? Colors.lightBlueAccent : Colors.amberAccent;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              volviendo ? Icons.u_turn_left_rounded : Icons.swap_horiz_rounded,
              color: color,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                volviendo
                    ? 'De regreso a ${v.origen}. Este viaje incluye la vuelta.'
                    : 'Viaje ida y vuelta: el regreso ya está pagado. '
                        'Tu chofer te lleva de vuelta cuando estés listo.',
                style: TextStyle(
                  color: color,
                  fontSize: 13,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Widget de paradas
  Widget _buildParadasWidget(Viaje v) {
    final List<({double lat, double lon, String label})> paradas =
        _paradasIntermediasResueltas(v);
    if (paradas.isEmpty) {
      return const SizedBox.shrink();
    }

    final int hechos = v.multiparadaLegCompletadas.clamp(0, paradas.length + 1);
    final bool rutaEnCurso = EstadosViaje.esEnCurso(_normEstadoViaje(v));

    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.route, size: 16, color: Colors.blueAccent),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  '📍 Ruta con paradas:',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: Colors.blueAccent,
                      fontWeight: FontWeight.bold,
                      fontSize: 14),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 8, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.flag_circle, size: 14, color: Colors.green),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Origen: ${v.origen}',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          ...paradas.asMap().entries.map((entry) {
            final int index = entry.key + 1;
            final String label = entry.value.label;
            final int legIndex = entry.key;
            final bool visitada = hechos > legIndex;
            final bool actual = rutaEnCurso && hechos == legIndex;
            return Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 4, top: 2),
              child: Row(
                children: [
                  Icon(
                    visitada
                        ? Icons.check_circle
                        : (actual
                            ? Icons.radio_button_checked
                            : Icons.flag_circle),
                    size: 14,
                    color: visitada
                        ? Colors.greenAccent
                        : (actual ? Colors.orangeAccent : Colors.orange),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Parada $index: $label',
                      style: TextStyle(
                        color: actual ? Colors.white : Colors.white70,
                        fontSize: 13,
                        fontWeight:
                            actual ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
          Padding(
            padding: const EdgeInsets.only(left: 8, top: 2),
            child: Row(
              children: [
                Icon(
                  hechos >= paradas.length + 1 || v.multiparadaCompleta
                      ? Icons.check_circle
                      : (rutaEnCurso && hechos == paradas.length
                          ? Icons.radio_button_checked
                          : Icons.flag_circle),
                  size: 14,
                  color: hechos >= paradas.length + 1 || v.multiparadaCompleta
                      ? Colors.greenAccent
                      : (rutaEnCurso && hechos == paradas.length
                          ? Colors.orangeAccent
                          : Colors.red),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Destino: ${v.destino}',
                    style: TextStyle(
                      color: rutaEnCurso && hechos == paradas.length
                          ? Colors.white
                          : Colors.white70,
                      fontSize: 13,
                      fontWeight: rutaEnCurso && hechos == paradas.length
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _runWithBlocking(Future<void> Function() task) async {
    if (!mounted) return;
    final barrier = Theme.of(context).brightness == Brightness.dark
        ? Colors.black54
        : Colors.black26;
    BuildContext? loaderContext;
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      barrierColor: barrier,
      builder: (BuildContext dialogContext) {
        loaderContext = dialogContext;
        final ColorScheme cs = Theme.of(dialogContext).colorScheme;
        return PopScope(
          canPop: false,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 36),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      color: cs.primary,
                      backgroundColor:
                          cs.surfaceContainerHighest.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Cancelando viaje…',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.88),
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    try {
      await task().timeout(
        const Duration(seconds: 25),
        onTimeout: () => throw TimeoutException(
          'Tiempo de espera agotado. Verifica tu conexión e inténtalo de nuevo.',
        ),
      );
    } finally {
      final BuildContext? lc = loaderContext;
      if (lc != null && lc.mounted) {
        try {
          final NavigatorState nav = Navigator.of(lc, rootNavigator: true);
          if (nav.mounted) {
            nav.pop();
          }
        } catch (_) {
          if (mounted) {
            try {
              Navigator.of(context, rootNavigator: true).maybePop();
            } catch (_) {}
          }
        }
      }
    }
  }

  String _labelEstado(String e) {
    if (e.trim().toLowerCase() == 'pendiente_admin') {
      return 'Solicitud enviada';
    }
    final String s = EstadosViaje.normalizar(e);
    if (s == EstadosViaje.pendiente) return 'Pendiente';
    if (s == EstadosViaje.aceptado) return 'Aceptado';
    if (s == EstadosViaje.enCaminoPickup) return 'Conductor en camino';
    if (s == EstadosViaje.aBordo) return 'A bordo';
    if (s == EstadosViaje.enCurso) return 'En curso';
    if (s == EstadosViaje.completado) return 'Completado';
    if (s == EstadosViaje.cancelado) return 'Cancelado';
    return e;
  }

  int _etapaActualViajeCliente(String estadoBase) {
    if (EstadosViaje.esCompletado(estadoBase)) return 4;
    if (EstadosViaje.esEnCurso(estadoBase)) return 3;
    if (EstadosViaje.esAbordo(estadoBase)) return 2;
    if (EstadosViaje.esEnCaminoPickup(estadoBase) ||
        EstadosViaje.esAceptado(estadoBase)) {
      return 1;
    }
    return 0;
  }

  Widget _progresoOperativoCliente(String estadoBase) {
    final int etapa = _etapaActualViajeCliente(estadoBase);
    const List<String> labels = <String>[
      'Aceptado',
      'Pickup',
      'A bordo',
      'En ruta',
      'Finalizado',
    ];
    final ColorScheme cs = Theme.of(context).colorScheme;
    final double progress = (etapa + 1) / labels.length;

    // La tarjeta de información del viaje usa panel oscuro: neutros claros para contraste.
    // El brillo animado usa el ColorScheme (se adapta al tema claro/oscuro de la app).
    final Color tituloProgreso = Colors.white.withValues(alpha: 0.58);
    final Color trackColor = Colors.white.withValues(alpha: 0.12);
    final Color chipBgIdle = Colors.white.withValues(alpha: 0.08);
    final Color chipBorderIdle = Colors.white.withValues(alpha: 0.24);
    final Color textoChipPendiente = Colors.white.withValues(alpha: 0.68);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'PROGRESO DEL VIAJE',
          style: TextStyle(
              color: tituloProgreso, fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            height: 10,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: trackColor),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedBuilder(
                    animation: _progresoBrilloCtrl,
                    builder: (BuildContext context, Widget? child) {
                      final double t = _progresoBrilloCtrl.value;
                      final double sweep = -1.15 + 2.5 * t;
                      return FractionallySizedBox(
                        widthFactor: progress.clamp(0.0, 1.0),
                        alignment: Alignment.centerLeft,
                        child: Container(
                          height: 10,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment(sweep, 0),
                              end: Alignment(sweep + 0.9, 0),
                              colors: <Color>[
                                cs.primary.withValues(alpha: 0.55),
                                Color.lerp(cs.primary, cs.tertiary, 0.45)!,
                                const Color(0xFF69F0AE),
                                Color.lerp(cs.tertiary, cs.primary, 0.35)!,
                                cs.primary.withValues(alpha: 0.75),
                              ],
                              stops: const <double>[0.0, 0.28, 0.48, 0.72, 1.0],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: List<Widget>.generate(labels.length, (int i) {
            final bool done = i <= etapa;
            final bool activo = i == etapa;
            return AnimatedBuilder(
              animation: _progresoBrilloCtrl,
              builder: (BuildContext context, Widget? child) {
                final double t = _progresoBrilloCtrl.value;
                final double pulse = activo
                    ? (0.45 + 0.55 * (0.5 + 0.5 * math.sin(t * math.pi * 2)))
                    : 0.0;
                final Color fillDone = Color.lerp(
                  cs.primary.withValues(alpha: 0.22),
                  cs.tertiary.withValues(alpha: 0.28),
                  0.5 + 0.5 * math.sin(t * math.pi * 2),
                )!;
                final Color borderDone =
                    Color.lerp(cs.primary, cs.tertiary, t)!;
                final Color textoDone = Color.lerp(
                    cs.primary,
                    const Color(0xFF69F0AE),
                    0.35 + 0.25 * math.sin(t * math.pi * 2))!;
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: done ? fillDone : chipBgIdle,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: done
                          ? borderDone.withValues(alpha: 0.75 + 0.2 * pulse)
                          : chipBorderIdle,
                      width: activo ? 1.4 : 1,
                    ),
                    boxShadow: activo
                        ? <BoxShadow>[
                            BoxShadow(
                              color: cs.primary
                                  .withValues(alpha: 0.12 + 0.22 * pulse),
                              blurRadius: 10 + 6 * pulse,
                              spreadRadius: 0.5 * pulse,
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      color: done ? textoDone : textoChipPendiente,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                );
              },
            );
          }),
        ),
      ],
    );
  }

  Widget _cancelBullet(String text, Color onSurface) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '• ',
            style: TextStyle(
              color: onSurface.withValues(alpha: 0.45),
              height: 1.35,
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: onSurface.withValues(alpha: 0.72),
                height: 1.35,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String? _pasajerosDesdeExtras(Viaje v) {
    final Map<String, dynamic>? ex = v.extras;
    if (ex == null) return null;
    final dynamic p =
        ex['pasajeros'] ?? ex['numPasajeros'] ?? ex['pasajeros_count'];
    if (p == null) return null;
    final String t = p.toString().trim();
    return t.isEmpty ? null : t;
  }

  Widget _buildTripInfoCard(
    Viaje v,
    String estadoBase, {
    Map<String, dynamic>? data,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('ORIGEN',
                        style: TextStyle(color: Colors.white54, fontSize: 12)),
                    const SizedBox(height: 4),
                    RaiViajeEnCursoUi.ellipsizedText(
                      v.origen,
                      maxLines: 3,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.greenAccent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: Colors.greenAccent),
                  ),
                  child: Text(
                    _labelEstado(estadoBase),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Colors.greenAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.arrow_downward, size: 16, color: Colors.white54),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('DESTINO',
                        style: TextStyle(color: Colors.white54, fontSize: 12)),
                    const SizedBox(height: 4),
                    Text(v.destino,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w500)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('FECHA',
                      style: TextStyle(color: Colors.white54, fontSize: 12)),
                  const SizedBox(height: 4),
                  Text(_safeFecha(v.fechaHora),
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 14)),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text('TOTAL',
                      style: TextStyle(color: Colors.white54, fontSize: 12)),
                  const SizedBox(height: 4),
                  Text(
                      _safeMoney(
                        data != null
                            ? _montoTotalClienteMostrado(v, data)
                            : CalculadoraCostosService.totalPasajero(
                                v.precio,
                                MetodoPagoViaje.asientoCategoria(v.metodoPago),
                              ),
                      ),
                      style: const TextStyle(
                          color: Colors.greenAccent,
                          fontSize: 18,
                          fontWeight: FontWeight.bold)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text('MÉTODO DE PAGO',
              style: TextStyle(color: Colors.white54, fontSize: 12)),
          const SizedBox(height: 4),
          Text(
            v.metodoPago.trim().isEmpty ? '—' : v.metodoPago,
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
          const SizedBox(height: 12),
          _progresoOperativoCliente(estadoBase),
          if (_pasajerosDesdeExtras(v) != null) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.people_outline,
                    color: Colors.white54, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Pasajeros: ${_pasajerosDesdeExtras(v)}',
                    style: const TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// ETA aproximada hacia el punto de recogida (solo lectura; ~28 km/h urbano RD).
  String _lineaEtaPickupCliente(Viaje v, String estadoBase) {
    if (!_isValidCoord(v.latTaxista, v.lonTaxista) ||
        !_isValidCoord(v.latCliente, v.lonCliente)) {
      return 'Ubicación del conductor actualizándose…';
    }
    final double km = DistanciaService.calcularDistancia(
      v.latTaxista,
      v.lonTaxista,
      v.latCliente,
      v.lonCliente,
    );
    if (estadoBase == EstadosViaje.aceptado ||
        estadoBase == EstadosViaje.enCaminoPickup) {
      // En pruebas reales (o cuando ya está al frente), evita texto ambiguo.
      if (km <= 0.03) {
        return 'Tu conductor ya llegó a tu ubicación';
      }
      final int min = (km / 28.0 * 60).clamp(1, 180).round();
      final String distTxt =
          km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';
      return 'Llega en ~$min min · te queda $distTxt';
    }
    if (estadoBase == EstadosViaje.aBordo) {
      return 'A bordo · confirma el código con tu conductor si aplica';
    }
    if (estadoBase == EstadosViaje.enCurso) {
      return 'Viaje en marcha hacia tu destino';
    }
    return 'Conductor asignado';
  }

  Widget _buildDriverCard(Viaje v, {bool soloDatosConductor = false}) {
    final ColorScheme csRoot = Theme.of(context).colorScheme;
    if (v.uidTaxista.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: csRoot.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: csRoot.outlineVariant),
        ),
        child: Center(
          child: Text(
            'Buscando conductor...',
            style: TextStyle(color: csRoot.onSurfaceVariant, fontSize: 16),
          ),
        ),
      );
    }

    final DocumentReference<Map<String, dynamic>> taxistaRef =
        FirebaseFirestore.instance.collection('usuarios').doc(v.uidTaxista);

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: taxistaRef.snapshots().distinct(),
      builder: (context, snap) {
        final Map<String, dynamic> tx = (snap.hasData && snap.data!.exists)
            ? (snap.data!.data() ?? const {})
            : const {};

        final String nombre = v.nombreTaxista.isNotEmpty
            ? v.nombreTaxista
            : (tx['nombre'] ?? tx['displayName'] ?? '').toString();

        final String telFromViaje =
            v.telefonoTaxista.isNotEmpty ? v.telefonoTaxista : v.telefono;
        String tel = telefonoConductorCombinado(
          viajeData: <String, dynamic>{
            'telefonoTaxista': telFromViaje,
            'telefono': v.telefono,
          },
          perfilTaxista: tx,
        );

        final String tipo = _s(v.tipoVehiculo).trim().isNotEmpty
            ? _s(v.tipoVehiculo).trim()
            : _s(tx['tipoVehiculo']).trim();
        final String marca = _s((v as dynamic).marca).trim().isNotEmpty
            ? _s((v as dynamic).marca).trim()
            : _s(tx['marca']).trim().isNotEmpty
                ? _s(tx['marca']).trim()
                : _s(tx['vehiculoMarca']).trim();
        final String modelo = _s((v as dynamic).modelo).trim().isNotEmpty
            ? _s((v as dynamic).modelo).trim()
            : _s(tx['modelo']).trim().isNotEmpty
                ? _s(tx['modelo']).trim()
                : _s(tx['vehiculoModelo']).trim();
        final String color = _s((v as dynamic).color).trim().isNotEmpty
            ? _s((v as dynamic).color).trim()
            : _s(tx['color']).trim().isNotEmpty
                ? _s(tx['color']).trim()
                : _s(tx['vehiculoColor']).trim();
        final String placa = _s((v as dynamic).placa).trim().isNotEmpty
            ? _s((v as dynamic).placa).trim()
            : _s(tx['placa']).trim();

        final String vehiculoLinea = <String>[
          if (tipo.isNotEmpty) tipo,
          if (marca.isNotEmpty) marca,
          if (modelo.isNotEmpty) modelo,
        ].join(' · ');

        final ColorScheme cs = Theme.of(context).colorScheme;
        final String estCard = EstadosViaje.normalizar(v.estado);

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                cs.surfaceContainerHighest,
                Color.lerp(
                    cs.surfaceContainerHighest, cs.primaryContainer, 0.08)!,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.9)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 16,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: cs.surfaceContainerHigh,
                        backgroundImage: tx['fotoUrl'] != null &&
                                tx['fotoUrl'].toString().isNotEmpty
                            ? NetworkImage(tx['fotoUrl'].toString())
                            : null,
                        child: tx['fotoUrl'] == null ||
                                tx['fotoUrl'].toString().isEmpty
                            ? Icon(Icons.person,
                                color: cs.onSurfaceVariant, size: 30)
                            : null,
                      ),
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: const Color(0xFF00E676),
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: cs.surfaceContainerHighest, width: 2),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                nombre.isEmpty ? 'Tu conductor' : nombre,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: cs.onSurface,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: cs.primary.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.bolt, size: 14, color: cs.primary),
                                  const SizedBox(width: 4),
                                  Text(
                                    'En vivo',
                                    style: TextStyle(
                                      color: cs.primary,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          vehiculoLinea.isEmpty ? 'Vehículo' : vehiculoLinea,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: cs.onSurfaceVariant, fontSize: 14),
                        ),
                        if (color.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Color $color',
                            style: TextStyle(
                                color:
                                    cs.onSurfaceVariant.withValues(alpha: 0.85),
                                fontSize: 12),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (placa.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(14),
                    border:
                        Border.all(color: cs.primary.withValues(alpha: 0.45)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.directions_car_filled,
                          color: cs.primary, size: 26),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'PLACAS',
                              style: TextStyle(
                                fontSize: 10,
                                letterSpacing: 1.2,
                                color: cs.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              placa.toUpperCase(),
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 3,
                                color: cs.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (!soloDatosConductor) ...[
                const SizedBox(height: 12),
                AnimatedBuilder(
                  animation: _progresoBrilloCtrl,
                  builder: (BuildContext context, Widget? _) {
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: _isValidCoord(v.latTaxista, v.lonTaxista)
                          ? () => _centrarEnTaxista(v)
                          : null,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: Color.lerp(
                            const Color(0xFF0E1F16),
                            const Color(0xFF152B1F),
                            _progresoBrilloCtrl.value,
                          ),
                          border: Border.all(
                              color:
                                  Colors.greenAccent.withValues(alpha: 0.28)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.route_rounded,
                                color: Colors.greenAccent.shade200, size: 22),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _lineaEtaPickupCliente(v, estCard),
                                key: ValueKey<String>(
                                  '${v.latTaxista}_${v.lonTaxista}_${v.latCliente}_${v.lonCliente}_$estCard',
                                ),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: _actionButton(
                        context,
                        icon: Icons.phone,
                        label: 'Llamar',
                        onPressed: () async {
                          final String tc = await _digitosTelefonoConductor(v);
                          if (tc.isEmpty) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Número del conductor no disponible aún. Usa el chat o espera unos segundos.',
                                ),
                              ),
                            );
                            return;
                          }
                          unawaited(ViajeComunicacionRepo
                              .notificarIntentoComunicacion(
                            viajeId: v.id,
                            tipo: 'llamada',
                          ));
                          await telefonoLaunchUri(telefonoUriLlamada(tc));
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _actionButton(
                        context,
                        icon: Icons.chat_bubble_outline,
                        label: 'WhatsApp',
                        onPressed: () async {
                          final String tc = await _digitosWhatsAppConductor(v);
                          if (tc.isEmpty) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Número del conductor no disponible aún. Usa el chat o espera unos segundos.',
                                ),
                              ),
                            );
                            return;
                          }
                          unawaited(ViajeComunicacionRepo
                              .notificarIntentoComunicacion(
                            viajeId: v.id,
                            tipo: 'whatsapp',
                          ));
                          const String waMsg = 'Hola, soy tu cliente de RAI.';
                          if (await telefonoLaunchUri(
                            telefonoUriWhatsAppApp(tc, waMsg),
                          )) {
                            return;
                          }
                          await telefonoLaunchUri(
                            telefonoUriWhatsAppWeb(tc, waMsg),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _actionButton(
                        context,
                        icon: Icons.chat,
                        label: 'Chat',
                        onPressed: () {
                          final String uidTx = _uidTaxistaDelViaje(v);
                          final String miUid =
                              FirebaseAuth.instance.currentUser?.uid ?? '';
                          unawaited(ChatViajeNav.abrir(
                            context: context,
                            miUid: miUid,
                            otroUid: uidTx,
                                otroNombre: nombre,
                                viajeId: v.id,
                          ));
                        },
                      ),
                    ),
                  ],
                ),
                if (v.uidTaxista.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ViajeChatMensajesEnVivo(
                    viajeId: v.id,
                    miUid: FirebaseAuth.instance.currentUser?.uid ?? '',
                    otroUid: v.uidTaxista,
                    otroNombre: nombre,
                  ),
                ],
                const SizedBox(height: 10),
                if (_isValidCoord(v.latTaxista, v.lonTaxista)) ...[
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _centrarEnTaxista(v),
                      icon: Icon(Icons.navigation, color: cs.primary),
                      label: Text(
                        'Ver conductor en tiempo real',
                        style: TextStyle(color: cs.primary),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: cs.primary),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          unawaited(_openGoogleMapsVerUbicacionConductor(
                        v.latTaxista,
                        v.lonTaxista,
                      )),
                      icon:
                          Icon(Icons.map_outlined, color: cs.onSurfaceVariant),
                      label: Text(
                        'Ver ubicación en Google Maps',
                        style: TextStyle(
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: cs.outlineVariant),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _actionButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
  }) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        splashColor: cs.primary.withValues(alpha: 0.12),
        highlightColor: cs.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(
            border: Border.all(color: cs.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Icon(icon,
                  color: onPressed == null
                      ? cs.onSurface.withValues(alpha: 0.38)
                      : cs.primary,
                  size: 20),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: onPressed == null
                      ? cs.onSurface.withValues(alpha: 0.38)
                      : cs.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<String?> _subirComprobanteTransferencia({
    required String viajeId,
  }) async {
    final User? u = FirebaseAuth.instance.currentUser;
    if (u == null) return null;
    final XFile? file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );
    if (file == null) return null;

    final Uint8List bytes = await file.readAsBytes();
    final String path =
        'comprobantes/${u.uid}/$viajeId/transfer_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final ref = FirebaseStorage.instance.ref(path);
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    return ref.getDownloadURL();
  }

  Future<void> _reportarTransferencia({
    required Viaje v,
  }) async {
    if (_subiendoComprobanteTransfer) return;
    setState(() => _subiendoComprobanteTransfer = true);
    try {
      final String? comprobanteUrl =
          await _subirComprobanteTransferencia(viajeId: v.id);
      if (comprobanteUrl == null || comprobanteUrl.isEmpty) return;
      await ViajesRepo.marcarTransferenciaReportadaCliente(
        viajeId: v.id,
        comprobanteUrl: comprobanteUrl,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Comprobante enviado. Admin lo validara en breve.'),
          backgroundColor: Colors.green,
        ),
      );
    } on FirebaseException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error (${e.code}): ${e.message ?? ''}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo subir comprobante: $e')),
      );
    } finally {
      if (mounted) setState(() => _subiendoComprobanteTransfer = false);
    }
  }

  Future<void> _abrirWhatsAppPago({
    required Viaje v,
  }) async {
    final String telClean = await _digitosWhatsAppConductor(v);
    if (telClean.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('El taxista no tiene WhatsApp configurado.')),
      );
      return;
    }
    final String waMsg =
        'Hola, ya realice la transferencia del viaje #${v.id.substring(0, 6).toUpperCase()} y subi el comprobante en la app.';
    if (await telefonoLaunchUri(telefonoUriWhatsAppApp(telClean, waMsg))) {
      return;
    }
    await telefonoLaunchUri(telefonoUriWhatsAppWeb(telClean, waMsg));
  }

  // Datos bancarios del conductor (snapshot en viaje al finalizar + perfil en vivo).
  Widget _buildDatosBancarios(
      Viaje v, String taxistaId, double monto, Map<String, dynamic> viajeData) {
    return TransferenciaRecaudoUi.panel(
      viajeData: viajeData,
      uidTaxista: taxistaId,
      montoRd: monto,
      fondoOscuro: true,
      tituloConductor: 'DATOS PARA TRANSFERENCIA AL CONDUCTOR',
      tituloRai: 'PAGAR A RAI (TRANSFERENCIA)',
      footer: Builder(
        builder: (_) {
          final String estadoPago =
              (viajeData['estadoPago'] ?? '').toString().trim().toLowerCase();
          final String paymentStatus = (viajeData['payment']?['status'] ?? '')
              .toString()
              .trim()
              .toLowerCase();
          final String comprobante =
              (viajeData['comprobanteTransferenciaUrl'] ?? '').toString();
          final String motivoRechazo =
              (viajeData['motivoRechazoTransferencia'] ?? '').toString().trim();
          final bool confirmada = viajeData['transferenciaConfirmada'] == true;
          if (confirmada || estadoPago == 'verificado') {
            return const Text(
              'Transferencia validada por Administracion.',
              style: TextStyle(
                color: Colors.greenAccent,
                fontWeight: FontWeight.w700,
              ),
            );
          }
          if (estadoPago == 'pagado' ||
              paymentStatus == 'pending_admin_confirmation') {
            return const Text(
              'Comprobante enviado. Pendiente de validacion.',
              style: TextStyle(
                color: Colors.amberAccent,
                fontWeight: FontWeight.w700,
              ),
            );
          }
          if (paymentStatus == 'bank_transfer_rejected') {
            return Column(
              children: [
                Text(
                  motivoRechazo.isEmpty
                      ? 'Transferencia rechazada por administración. Revisa el comprobante y vuelve a enviarlo.'
                      : 'Transferencia rechazada: $motivoRechazo',
                  style: const TextStyle(
                    color: Colors.redAccent,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: _subiendoComprobanteTransfer
                      ? null
                      : () => _reportarTransferencia(v: v),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reenviar comprobante'),
                ),
              ],
            );
          }
          return SizedBox(
            width: double.infinity,
            child: Column(
              children: [
                ElevatedButton.icon(
                  onPressed: _subiendoComprobanteTransfer
                      ? null
                      : () => _reportarTransferencia(v: v),
                  icon: const Icon(Icons.upload_file),
                  label: Text(
                    _subiendoComprobanteTransfer
                        ? 'Subiendo comprobante...'
                        : (comprobante.isNotEmpty
                            ? 'Reenviar comprobante'
                            : 'Subir comprobante de transferencia'),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _abrirWhatsAppPago(v: v),
                  icon: const Icon(Icons.chat),
                  label: const Text('Avisar por WhatsApp al taxista'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final User? u = FirebaseAuth.instance.currentUser;

return PopScope(
  canPop: false,
  onPopInvokedWithResult: (bool didPop, Object? result) {
    if (didPop ||
        _yendoAlInicio ||
        _suprimirPopScopeAutomatico ||
        ActiveTripService.retomarClienteEnCurso ||
        ActiveTripService.pausaClienteBloqueadaPorRetomar()) {
      return;
    }
    print('[VIAJE_ACTIVO] PopScope back → escape cliente en curso');
    _manejarEscapeClienteEnCurso();
  },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: RaiAppBar(
          title: 'Mi viaje en curso',
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white70),
          onPressed: _yendoAlInicio ? null : _manejarEscapeClienteEnCurso,
        ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white70),
              onPressed: () => setState(() {}),
            ),
          ],
        ),
        body: (u == null)
            ? const Center(
                child: Text('Inicia sesión para ver tu viaje.',
                    style: TextStyle(color: Colors.white70)),
              )
            : StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('usuarios')
                    .doc(u.uid)
                    .snapshots()
                    .distinct(),
                builder: (context, userSnap) {
                final bool usuarioStreamFallo = userSnap.hasError;
                if (!usuarioStreamFallo) {
                  if (userSnap.connectionState == ConnectionState.waiting &&
                      !userSnap.hasData) {
                    return _cargaLinealOscura();
                  }
                  if (!userSnap.hasData || !userSnap.data!.exists) {
                    return _bodySinViajeActivo(
                        mensaje: 'No tienes viaje activo.');
                  }
                } else if (userSnap.connectionState ==
                    ConnectionState.waiting) {
                  return _cargaLinealOscura(
                    mensaje: 'Conectando con tu viaje…',
                  );
                  }

                  final Map<String, dynamic> userData =
                    userSnap.hasData && userSnap.data!.exists
                        ? (userSnap.data!.data() ?? <String, dynamic>{})
                        : <String, dynamic>{};
                  final String viajeIdUsuario =
                      (userData['viajeActivoId'] ?? '').toString().trim();
                  String viajeIdSeguimiento = viajeIdUsuario;
                  if (viajeIdSeguimiento.isEmpty) {
                    viajeIdSeguimiento = _lastNonEmptyViajeActivoId.trim();
                  }
                if (viajeIdSeguimiento.isEmpty) {
                  viajeIdSeguimiento =
                      ActiveTripService.viajeOperativoClienteConocido;
                }
                if (viajeIdSeguimiento.isEmpty) {
                  viajeIdSeguimiento =
                      ActiveTripService.viajeIdPausaVoluntariaCliente;
                  }

                  if (viajeIdSeguimiento.isEmpty) {
                    _disposeDocWatch();
                    _stopClienteUbicacionEnViaje();
                  if (ActiveTripService.viajeOperativoClienteConocido.isNotEmpty) {
                    return _cargaLinealOscura(
                      mensaje: 'Conectando con tu viaje…',
                    );
                  }
                    return _bodySinViajeActivo(
                      mensaje: 'No tienes viaje activo en este momento.',
                    );
                  }

                  // Si `viajeActivoId` se borró por error pero el viaje sigue (p. ej. taxista
                  // marcó abordo), seguimos escuchando Firestore en tiempo real y reparamos el enlace.
                  if (viajeIdUsuario.isEmpty) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      unawaited(
                        ActiveTripService.repararViajeActivoClienteSiHuerfano(
                          u.uid,
                          viajeIdHint: viajeIdSeguimiento,
                        ),
                      );
                    });
                  }

                  if (_viajeCierreDocSnap != null &&
                      _viajeCierreDocSnap!.id != viajeIdSeguimiento) {
                    _viajeCierreDocSnap = null;
                    _viajeCierreFetchKey = null;
                  }
                  if (_lastNonEmptyViajeActivoId.isNotEmpty &&
                      _lastNonEmptyViajeActivoId != viajeIdSeguimiento) {
                    _navPostViajeParaId = null;
                    _lastViajeUiCache = null;
                  }
                  _lastNonEmptyViajeActivoId = viajeIdSeguimiento;

                  return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                    stream: FirebaseFirestore.instance
                        .collection('viajes')
                        .doc(viajeIdSeguimiento)
                        .snapshots(includeMetadataChanges: true),
                    builder: (context, vSnap) {
                      if (ActiveTripService.flujoPostViajeClienteBloquea(
                        viajeIdSeguimiento,
                        ) &&
                        _postViajeFlujoIniciadoParaViajeId ==
                            viajeIdSeguimiento) {
                        return const SizedBox.shrink();
                      }
                      // Mantener el último frame del viaje (mapa) si el stream reconecta.
                      if (vSnap.connectionState == ConnectionState.waiting &&
                          !vSnap.hasData) {
                      final bool tieneDatosLocales =
                          _lastViajeUiCache != null ||
                              (_viajeDatosOfflineId == viajeIdSeguimiento &&
                                  _viajeDatosOffline != null) ||
                              (_syncPulseViajeId == viajeIdSeguimiento &&
                                  _syncPulseViajeData != null);
                      if (!tieneDatosLocales) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          unawaited(_bootstrapViajeClienteAlAbrir());
                        });
                        return _cargaViajeConEscape(
                            mensaje: 'Conectando con tu viaje…',
                          viajeId: viajeIdSeguimiento,
                          );
                        }
                      }

                      if (vSnap.hasData &&
                          vSnap.data != null &&
                          !vSnap.data!.exists) {
                        _lastViajeUiCache = null;
                        WidgetsBinding.instance.addPostFrameCallback((_) async {
                          if (!mounted) return;
                        bool ausente = false;
                          try {
                            final DocumentSnapshot<Map<String, dynamic>>
                                server = await FirebaseFirestore.instance
                                    .collection('viajes')
                                    .doc(viajeIdSeguimiento)
                                    .get(const GetOptions(
                                        source: Source.server));
                          ausente = !server.exists;
                          } catch (_) {
                          ausente = await ActiveTripService
                              .confirmarViajeAusenteEnFirestore(
                            viajeIdSeguimiento,
                            uid: u.uid,
                          );
                        }
                        if (!mounted || !ausente) return;
                          unawaited(_salirTrasViajeDesaparecido(
                            viajeId: viajeIdSeguimiento,
                            uid: u.uid,
                            origen: 'streamViajeEliminado',
                          ));
                        });
                        return _pantallaTransicionCierre(
                          mensaje:
                              'El viaje ya no está disponible. Volviendo al inicio…',
                          mostrarBotonInicio: true,
                        );
                      }

                      if ((vSnap.hasError || !vSnap.hasData) &&
                        _lastViajeUiCache == null &&
                        !(_viajeDatosOfflineId == viajeIdSeguimiento &&
                            _viajeDatosOffline != null) &&
                        !(_syncPulseViajeId == viajeIdSeguimiento &&
                            _syncPulseViajeData != null)) {
                      if (ActiveTripService.viajeClienteDescartadoEnSesion(
                        viajeIdSeguimiento,
                      )) {
                        return _bodySinViajeActivo(
                          mensaje: 'No tienes viaje activo en este momento.',
                        );
                      }
                      if (vSnap.hasError &&
                          _esPermisoDenegadoFirestore(vSnap.error)) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          unawaited(_bootstrapViajeClienteAlAbrir());
                        });
                      }
                      final bool tieneDatosLocales =
                          (_viajeDatosOfflineId == viajeIdSeguimiento &&
                              _viajeDatosOffline != null) ||
                          (_syncPulseViajeId == viajeIdSeguimiento &&
                              _syncPulseViajeData != null);
                      if (!tieneDatosLocales) {
                        if (vSnap.hasError &&
                            _esPermisoDenegadoFirestore(vSnap.error)) {
                          return _bodyViajeSincronizacionLimitada(
                            viajeId: viajeIdSeguimiento,
                            mensaje: 'Sincronizando tu viaje…',
                          );
                        }
                        return _cargaViajeConEscape(
                          mensaje: 'Conectando con tu viaje…',
                          viajeId: viajeIdSeguimiento,
                        );
                      }
                      }

                      final DocumentSnapshot<Map<String, dynamic>>?
                          docViajeRaw = (vSnap.hasData &&
                                  vSnap.data != null &&
                                  vSnap.data!.exists)
                              ? vSnap.data
                              : _lastViajeUiCache;
                    final bool usarDatosOffline =
                        (docViajeRaw == null || !docViajeRaw.exists) &&
                            _viajeDatosOfflineId == viajeIdSeguimiento &&
                            _viajeDatosOffline != null;
                    final bool usarPulso =
                        (docViajeRaw == null || !docViajeRaw.exists) &&
                            !usarDatosOffline &&
                            _syncPulseViajeId == viajeIdSeguimiento &&
                            _syncPulseViajeData != null;
                    if ((docViajeRaw == null || !docViajeRaw.exists) &&
                        !usarDatosOffline &&
                        !usarPulso) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        unawaited(_bootstrapViajeClienteAlAbrir());
                      });
                      return _cargaViajeConEscape(
                        mensaje: 'Conectando con tu viaje…',
                        viajeId: viajeIdSeguimiento,
                      );
                    }
                    final String viajeDocId = (docViajeRaw != null &&
                            docViajeRaw.exists)
                        ? docViajeRaw.id
                        : viajeIdSeguimiento;
                    final Map<String, dynamic> streamDataBase =
                        Map<String, dynamic>.from(
                      docViajeRaw != null && docViajeRaw.exists
                          ? (docViajeRaw.data() ?? <String, dynamic>{})
                          : usarDatosOffline
                              ? _viajeDatosOffline!
                              : _syncPulseViajeData!,
                    );
                      if (_sheetFaseUiViajeId != null &&
                        _sheetFaseUiViajeId != viajeDocId) {
                        _sheetFaseUiViajeId = null;
                      _sheetAutoExpandFaseClave = null;
                      _sheetUltimoExpandSigProgramado = null;
                        _sheetFaseUiEsAbordo = false;
                      _sheetUsuarioPrefiereMapa = false;
                      _sheetExpandPendienteTarget = null;
                      _sheetPinAbordoExpandSig = null;
                        _pinAbordoLiveViajeId = null;
                      _snackPinAbordoLiveMostrado = null;
                      }
                      if (vSnap.hasData &&
                          vSnap.data != null &&
                          vSnap.data!.exists) {
                        _lastViajeUiCache = vSnap.data;
                      }

                    _startClienteViajeSyncPulse(viajeDocId);

                      final Map<String, dynamic> streamData =
                        Map<String, dynamic>.from(streamDataBase);
                      _maybeForzarPulseServidorPorStreamAtrasado(
                      viajeId: viajeDocId,
                        streamData: streamData,
                      );

                      final Map<String, dynamic> data =
                          _mergeViajeDataConPulsoServidor(
                      viajeDocId,
                        streamData,
                      );
                      _encolarAbordoPinEnVivoDesdeBuild(
                      viajeId: viajeDocId,
                        d: data,
                      );
                    _syncTurismoReasignacion(viajeDocId, data);

                      final Viaje v;
                      try {
                        v = Viaje.fromMap(
                        viajeDocId,
                          Map<String, dynamic>.from(data),
                        );
                      } catch (e, st) {
                        debugPrint(
                          '[VIAJE_ACTIVO] cliente Viaje.fromMap: $e\n$st',
                        );
                        return _ClienteCargaViajeGate(
                          mensaje: 'Cargando datos del viaje…',
                          onVolverInicio: () => unawaited(
                            _irAlInicioSeguro(forzarLimpiarViajeActivo: true),
                          ),
                          onReintentar: () {
                            if (!mounted) return;
                            setState(() {
                              _lastViajeUiCache = null;
                            });
                          },
                        );
                      }

                      final String uidClienteViaje =
                          ViajesRepo.uidClienteDesdeDocViaje(data);
                      if (uidClienteViaje.isNotEmpty &&
                          uidClienteViaje != u.uid) {
                        WidgetsBinding.instance.addPostFrameCallback((_) async {
                          ActiveTripService.prepararSalidaClientePostViaje(
                            viajeId: viajeIdSeguimiento,
                          );
                          await _limpiarActivoDelUsuario(u.uid);
                        });
                        return _bodySinViajeActivo(
                          mensaje: 'No tienes viaje activo en este momento.',
                        );
                      }

                      _watchViajeDoc(v.id);

                      if (_multiNavLoadedForViajeId != v.id) {
                        _multiNavLoadedForViajeId = v.id;
                        _clienteNavDestinoUsado = false;
                        _clienteNavOrientacionLegDismissed = -1;
                        _syncMultiLegClienteDesdeViaje(v);
                      } else {
                        _syncMultiLegClienteDesdeViaje(v);
                      }

                      final String estadoBase = EstadosViaje.normalizar(
                        v.estado.isNotEmpty
                            ? v.estado
                            : (v.completado
                                ? EstadosViaje.completado
                                : (v.aceptado
                                    ? EstadosViaje.aceptado
                                    : EstadosViaje.pendiente)),
                      );
                      final String estadoEfectivo =
                          _estadoEfectivoFlujoCliente(v, data);

                      if (_viajeClienteCompletadoParaPostViaje(data)) {
                        _stopClienteViajeSyncPulse();
                        _stopClienteUbicacionEnViaje();
                        _programarFlujoPostViaje(
                          viajeId: v.id,
                          uid: u.uid,
                          viajeDataSemilla: Map<String, dynamic>.from(data),
                        );
                        return _pantallaTransicionCierre(
                        mensaje: _postViajeRequiereAccionManual
                            ? 'No se pudo abrir el recibo. Tocá el botón de abajo.'
                            : 'Preparando resumen del viaje…',
                        );
                      }
                      if (_viajeClienteCanceladoORechazado(data)) {
                        _stopClienteUbicacionEnViaje();
                        if (_viajeIdCanceladoPorCliente != v.id) {
                          _manejarViajeCerradoSiCorresponde(
                            viajeId: v.id,
                            uid: u.uid,
                            data: data,
                            origen: 'streamViaje',
                          );
                        }
                        return _pantallaTransicionCierre(
                          mensaje: 'Viaje cancelado. Volviendo al inicio…',
                          mostrarBotonInicio: true,
                        );
                      }

                      // Viaje propio, no terminal: libera el candado post-viaje
                      // si venía de un viaje anterior (shell y PIN de abordaje).
                      ActiveTripService.registrarViajeOperativoCliente(v.id);
                    ActiveTripService.mantenerOverlayViajeEnShell(
                      NavigationService.kOverlayClienteViajeActivo,
                    );

                      // Ubicación del cliente en Firestore en tiempo real durante el viaje activo.
                      _ensureClienteUbicacionEnViaje(v.id);

                      // Pool de conductores: solo viajes normales/motor en espera (turismo va por ADM)
                      final bool esperandoTaxista = !v.esTurismo &&
                          v.uidTaxista.isEmpty &&
                          (estadoBase == EstadosViaje.pendiente ||
                              estadoBase == EstadosViaje.pendientePago);

                      // Iniciar o detener escucha de conductores según corresponda.
                      // Nunca setState síncrono aquí: al aceptar el taxista se corta
                      // el pool y antes crasheaba con ErrorWidget.
                      if (esperandoTaxista &&
                          _nearbyDriversSession == null &&
                          _isValidCoord(v.latCliente, v.lonCliente)) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) {
                            _startListeningDrivers(
                              v.latCliente,
                              v.lonCliente,
                              tipoServicioViaje: v.tipoServicio,
                            );
                          }
                        });
                      } else if (!esperandoTaxista &&
                          _nearbyDriversSession != null) {
                        _stopListeningDrivers(deferSetState: true);
                      }

                    final bool trackingTaxistaAsignado = v.uidTaxista.isNotEmpty &&
                        (estadoBase == EstadosViaje.aceptado ||
                            estadoBase == EstadosViaje.enCaminoPickup ||
                            estadoBase == EstadosViaje.enCurso);
                    if (trackingTaxistaAsignado) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) _ensureAssignedDriverLiveLocation(v);
                      });
                    } else if (v.uidTaxista.isEmpty) {
                      _stopAssignedDriverLiveLocation();
                      }

                      final bool faseRecogidaTaxista =
                          RaiMapVehicleIcons.faseRecogidaDesdeEstado(
                              estadoEfectivo);
                    if (_uidTaxistaAsignado(v).isNotEmpty) {
                      if (_assignedDriverLivePos != null &&
                          _uidTaxistaAsignado(v) ==
                              (_assignedDriverLocUid ?? '')) {
                        _syncTaxistaAnimadorDesdePosicion(
                          _assignedDriverLivePos!,
                          headingGps: _assignedDriverLiveHeading,
                        );
                      } else if (_isValidCoord(v.latTaxista, v.lonTaxista)) {
                        _syncTaxistaAnimador(v);
                      }
                    }
                    final LatLng? posTaxistaMapa =
                        v.uidTaxista.isNotEmpty ? _posTaxistaParaMapa(v) : null;
                      final BitmapDescriptor? iconoTaxistaAsignado =
                        posTaxistaMapa != null
                              ? RaiMapVehicleIcons.iconoVistaCliente(
                                  esMiConductor: true,
                                  faseRecogida: faseRecogidaTaxista,
                                )
                              : null;
                    _viajeCamaraFollowCache = v;

                      final Set<Marker> markers = <Marker>{
                        ...() {
                          if (_esViajeMultiparada(v)) {
                            final List<Marker> multi = <Marker>[];
                            final ({double lat, double lon, String label})?
                                origenRes = ViajeNavegacionResolver.origen(v);
                            if (origenRes != null &&
                                _isValidCoord(origenRes.lat, origenRes.lon)) {
                              multi.add(
                                Marker(
                                  markerId: const MarkerId('pickup'),
                                  position:
                                      LatLng(origenRes.lat, origenRes.lon),
                                  infoWindow: InfoWindow(
                                    title: 'ORIGEN · Recogida',
                                    snippet: origenRes.label.trim().isEmpty
                                        ? (v.origen.trim().isEmpty
                                            ? 'Punto de recogida'
                                            : v.origen)
                                        : origenRes.label,
                                  ),
                                  icon: BitmapDescriptor.defaultMarkerWithHue(
                                    BitmapDescriptor.hueAzure,
                                  ),
                                  zIndexInt: 5,
                                ),
                              );
                            }
                            final legs = ViajeNavegacionResolver.legs(v);
                            for (var i = 0; i < legs.length; i++) {
                              final leg = legs[i];
                              if (!_isValidCoord(leg.lat, leg.lon)) continue;
                              final n = i + 1;
                              multi.add(
                                Marker(
                                  markerId: MarkerId('parada_$n'),
                                  position: LatLng(leg.lat, leg.lon),
                                  infoWindow: InfoWindow(
                                    title: leg.esFinal
                                        ? 'DESTINO FINAL'
                                        : 'PARADA $n',
                                    snippet: leg.label,
                                  ),
                                  icon:
                                      BitmapDescriptor.defaultMarkerWithHue(
                                    leg.esFinal
                                        ? BitmapDescriptor.hueGreen
                                        : BitmapDescriptor.hueOrange,
                                  ),
                                  zIndexInt: leg.esFinal ? 6 : 4,
                                ),
                              );
                            }
                            return multi;
                          }
                          return <Marker>[
                            if (_isValidCoord(v.latDestino, v.lonDestino))
                              Marker(
                                markerId: const MarkerId('destino'),
                                position: _latLng(v.latDestino, v.lonDestino),
                                infoWindow: InfoWindow(
                                  title: 'DESTINO',
                                  snippet: v.destino.trim().isEmpty
                                      ? 'Punto de llegada'
                                      : v.destino,
                                ),
                                icon: BitmapDescriptor.defaultMarkerWithHue(
                                    BitmapDescriptor.hueGreen),
                                zIndexInt: 6,
                              ),
                            if (_isValidCoord(v.latCliente, v.lonCliente))
                              Marker(
                                markerId: const MarkerId('pickup'),
                                position: _latLng(v.latCliente, v.lonCliente),
                                infoWindow: InfoWindow(
                                  title: 'ORIGEN · Recogida',
                                  snippet: v.origen.trim().isEmpty
                                      ? 'Punto de recogida'
                                      : v.origen,
                                ),
                                icon: BitmapDescriptor.defaultMarkerWithHue(
                                    BitmapDescriptor.hueAzure),
                                zIndexInt: 5,
                              ),
                            ..._paradasIntermediasResueltas(v)
                                .asMap()
                                .entries
                                .map(
                              (
                                MapEntry<int,
                                        ({double lat, double lon, String label})>
                                    e,
                              ) {
                                return Marker(
                                  markerId: MarkerId('parada_${e.key}'),
                                  position:
                                      LatLng(e.value.lat, e.value.lon),
                                  infoWindow: InfoWindow(
                                    title: 'PARADA ${e.key + 1}',
                                    snippet: e.value.label,
                                  ),
                                  icon:
                                      BitmapDescriptor.defaultMarkerWithHue(
                                    BitmapDescriptor.hueOrange,
                                  ),
                                  zIndexInt: 4,
                                );
                              },
                            ),
                          ];
                        }(),
                        if (posTaxistaMapa != null &&
                            _uidTaxistaAsignado(v).isNotEmpty)
                          Marker(
                            markerId: const MarkerId('taxista'),
                            position: posTaxistaMapa,
                            infoWindow: InfoWindow(
                              title: faseRecogidaTaxista
                                  ? 'Tu conductor viene hacia ti'
                                  : 'Tu conductor',
                            ),
                            icon: iconoTaxistaAsignado ??
                                BitmapDescriptor.defaultMarkerWithHue(
                                  _taxistaHueByEstado(estadoBase),
                                ),
                            rotation: iconoTaxistaAsignado != null
                                ? RaiMapVehicleIcons.rotationTaxiCliente(
                                    _bearingTaxistaAnimado(),
                                  )
                                : 0,
                            flat: iconoTaxistaAsignado != null,
                            anchor: iconoTaxistaAsignado != null
                                ? const Offset(0.5, 0.5)
                                : const Offset(0.5, 1.0),
                            zIndexInt: 10,
                          ),
                      };
                      final Set<Circle> circles = <Circle>{
                        if (_isValidCoord(v.latCliente, v.lonCliente))
                          Circle(
                            circleId: const CircleId('halo_origen'),
                            center: _latLng(v.latCliente, v.lonCliente),
                            radius: 55,
                            fillColor: const Color(0x4400B0FF),
                            strokeColor: const Color(0xFF00B0FF),
                            strokeWidth: 3,
                            zIndex: 1,
                          ),
                        if (_isValidCoord(v.latDestino, v.lonDestino))
                          Circle(
                            circleId: const CircleId('halo_destino'),
                            center: _latLng(v.latDestino, v.lonDestino),
                            radius: 55,
                            fillColor: const Color(0x4400C853),
                            strokeColor: const Color(0xFF00C853),
                            strokeWidth: 3,
                            zIndex: 1,
                          ),
                      };

                      final List<DocumentSnapshot<Map<String, dynamic>>>
                          driversSortedMapa = esperandoTaxista &&
                                  _isValidCoord(v.latCliente, v.lonCliente)
                              ? _conductoresCercaPickup(v)
                              : const <DocumentSnapshot<
                                  Map<String, dynamic>>>[];
                      final List<DocumentSnapshot<Map<String, dynamic>>>
                          driversEnMapaPool = esperandoTaxista
                              ? _driversList
                              : const <DocumentSnapshot<
                                  Map<String, dynamic>>>[];

                      if (esperandoTaxista) {
                        for (final DocumentSnapshot<Map<String, dynamic>> doc
                            in driversEnMapaPool) {
                          final Map<String, dynamic>? docData = doc.data();
                          final GeoPoint? location =
                              _geoPointSeguro(docData?['location']);
                          if (location != null &&
                              _isValidCoord(
                                  location.latitude, location.longitude)) {
                            final double? heading = (docData?['heading'] is num)
                                ? (docData!['heading'] as num).toDouble()
                                : null;
                            final bool enViaje = (docData?['viajeId'] ?? '')
                                .toString()
                                .trim()
                                .isNotEmpty;
                            final LatLng pos = _poolDriverAnim
                                    .displayPositions[doc.id] ??
                                LatLng(location.latitude, location.longitude);
                            final double poolHeading =
                                _poolDriverAnim.bearingFor(
                              doc.id,
                              fallback: heading ?? 0,
                            );
                            final BitmapDescriptor? iconoPool =
                                RaiMapVehicleIcons.iconoPoolMapa(
                              ocupado: enViaje,
                            );
                            markers.add(
                              Marker(
                                markerId: MarkerId('pool_${doc.id}'),
                                position: pos,
                                icon: iconoPool ??
                                    BitmapDescriptor.defaultMarkerWithHue(
                                      enViaje
                                          ? BitmapDescriptor.hueOrange
                                          : BitmapDescriptor.hueGreen,
                                    ),
                                rotation: iconoPool != null
                                    ? RaiMapVehicleIcons.rotationTaxiCliente(
                                        poolHeading,
                                      )
                                    : 0,
                                flat: iconoPool != null,
                                anchor: iconoPool != null
                                    ? const Offset(0.5, 0.5)
                                    : const Offset(0.5, 1.0),
                                infoWindow: InfoWindow(
                                  title: enViaje ? 'Ocupado' : 'Disponible',
                                ),
                                zIndexInt: enViaje ? 1 : 2,
                              ),
                            );
                          }
                        }
                      }

                    // Banner / FABs: conductor yendo al pickup o en viaje al destino.
                      final bool pulsoTaxistaEnMapa = v.uidTaxista.isNotEmpty &&
                        _tienePosTaxistaParaMapa(v) &&
                          (estadoBase == EstadosViaje.aceptado ||
                              estadoBase == EstadosViaje.enCaminoPickup ||
                              estadoBase == EstadosViaje.enCurso);
                    final Set<Polyline> polylinesMapa =
                        _polylinesConPickupEnVivo(v, posTaxistaMapa);

                      final LatLng initialTarget =
                          _isValidCoord(v.latCliente, v.lonCliente)
                              ? _latLng(v.latCliente, v.lonCliente)
                              : (_isValidCoord(v.latDestino, v.lonDestino)
                                  ? _latLng(v.latDestino, v.lonDestino)
                                  : const LatLng(18.4861, -69.9312));

                      // No incluir GPS del taxista: cada ping redibujaba Directions y vaciaba el mapa.
                      // Redibuja al aceptar (aparece tid) o al cambiar estado / origen-destino.
                      final String tidRuta =
                          (v.uidTaxista.isNotEmpty ? v.uidTaxista : v.taxistaId)
                              .trim();
                      final String routeKey =
                          '${v.id}|${EstadosViaje.normalizar(v.estado)}|'
                          '${v.latCliente.toStringAsFixed(4)},${v.lonCliente.toStringAsFixed(4)}|'
                          '${v.latDestino.toStringAsFixed(4)},${v.lonDestino.toStringAsFixed(4)}|'
                          '${tidRuta.isEmpty ? '0' : '1'}|'
                          '${_firmaWaypointsViaje(v)}|'
                          '${v.multiparadaLegCompletadas}|${v.multiparadaCompleta}';
                      if (routeKey != _lastRouteKey) {
                        _lastRouteKey = routeKey;
                        _routeLiveGpsSig = '';
                        _scheduleDrawRoute(v);
                        final LatLng? live = _assignedDriverLivePos;
                        if (live != null &&
                            _uidTaxistaAsignado(v) ==
                                (_assignedDriverLocUid ?? '')) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (!mounted) return;
                            _maybeRefreshRutaLiveDesdeGpsLive(v, live);
                            if (_seguirTaxistaCamara) {
                              _maybeAnimarCamaraAlTaxista(v, estadoBase);
                            }
                          });
                        }
                      }

                      // Encuadre automático: NO incluir cada ping del taxista (provoca zoom in/out
                      // compitiendo con «Seguir conductor» y parpadeo). El movimiento del conductor
                      // se refleja en marcador + [_maybeAnimarCamaraAlTaxista]; «Centrar ambos» sigue
                      // disponible para ver pickup+conductor en una vista.
                      final String boundsKey =
                          '${v.id}|$estadoBase|${v.latCliente},${v.lonCliente}|'
                          '${v.latDestino},${v.lonDestino}|'
                          '${_firmaWaypointsViaje(v)}';
                      if (_map != null && boundsKey != _lastBoundsKey) {
                        _lastBoundsKey = boundsKey;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (_clienteDebeUsarCamaraNavegacion(v, estadoBase)) {
                            if (!_seguirTaxistaCamara) {
                              setState(() => _seguirTaxistaCamara = true);
                            }
                            _maybeAnimarCamaraAlTaxista(v, estadoBase);
                          } else {
                            unawaited(_fitBoundsFor(v));
                          }
                        });
                      }

                      final bool cancelarHabilitado =
                          EstadosViaje.clientePuedeCancelarViajeDesdeApp(
                              estadoEfectivo);
                      final String codigoVerificacion =
                          _codigoVerificacionDesdeDoc(v, data);
                      final bool codigoVerificado =
                          _codigoVerificadoEnDoc(v, data);
                      final bool mostrarCodigoCliente =
  (_pinAbordoLiveViajeId == v.id && !codigoVerificado) ||
                              _clienteDebeMostrarCodigoVerificacion(
                                v,
                                estadoBase,
                                codigoVerificacion,
                                data,
  ) ||
  (_clienteAbordoEnViajeDoc(data, v) && !codigoVerificado);
                      _solicitarEnsureCodigoSiFalta(
                          v, codigoVerificacion, data);
                      final String? orientacionFlujo =
                          _mensajeOrientacionCliente(
                        v,
                        estadoEfectivo,
                        mostrarCodigoCliente: mostrarCodigoCliente,
                      );

                      final bool esperandoConductor =
                          _clienteEsperandoChoferEnSheet(
                        v: v,
                        estadoBase: estadoBase,
                        data: data,
                      );
                      final bool esperandoChoferTurismo = v.esTurismo &&
                          esperandoConductor;
                      final bool panelConductorAsignado =
                          v.uidTaxista.isNotEmpty &&
                              !EstadosViaje.esTerminal(estadoEfectivo);
                      final bool fasePickupConductor = panelConductorAsignado &&
                          !codigoVerificado &&
                          (estadoEfectivo == EstadosViaje.aceptado ||
                              estadoEfectivo == EstadosViaje.enCaminoPickup);
                      final bool faseEnRuta = panelConductorAsignado &&
                          codigoVerificado &&
                          EstadosViaje.esEnCurso(estadoEfectivo);
                      final bool faseAbordoPin = panelConductorAsignado &&
                          (EstadosViaje.esAbordo(estadoEfectivo) ||
                              _clienteAbordoEnViajeDoc(data, v) ||
                              _pinAbordoLiveViajeId == v.id) &&
                          !codigoVerificado;
                    _faseAbordoPinUiCache = faseAbordoPin;
                    final bool mostrarBotonTocaPin =
                        panelConductorAsignado &&
                            !codigoVerificado &&
                            (fasePickupConductor || faseAbordoPin);
                    final bool mostrarBotonTocaPinGrande =
                        mostrarBotonTocaPin &&
                            (fasePickupConductor || !mostrarCodigoCliente);
                    final bool mostrarBotonTocaPinEnMapa =
                        mostrarBotonTocaPin && !mostrarCodigoCliente;
                    _ajustarSyncPulseParaFaseAbordoPin(
                      viajeId: v.id,
                      esperandoPinAbordo: faseAbordoPin,
                      codigoVerificado: codigoVerificado,
                    );
                      final DateTime inicioEsperaBusqueda =
                          ViajeEsperaTiempoResolver.inicioBusqueda(data);
                      final DateTime inicioCaminoConductor =
                          ViajeEsperaTiempoResolver.inicioConductor(data);
                    final bool pinAbordoActivo = faseAbordoPin &&
                        mostrarCodigoCliente &&
                        !codigoVerificado;
                      final double sheetInitial = faseAbordoPin
                          ? ClienteViajeSheetPolicy.kAbordoSheetInicial
                          : ClienteViajeSheetPolicy.kInicialFase;
                    final double minSize = _esViajeMultiparada(v)
                        ? ClienteViajeSheetPolicy.kMinMultiparada
                        : ClienteViajeSheetPolicy.kMinNormal;
                    final double sheetMinChild = minSize;

                    if (faseAbordoPin && !codigoVerificado) {
                      prepararSheetPinAbordoVisible(
                        viajeId: v.id,
                        pin: codigoVerificacion,
                      );
                    }

                      final List<double> sheetSnapSizes = esperandoConductor
  ? ClienteViajeSheetPolicy.snapSizes(
      minSize: sheetMinChild,
      hitos: <double>[
        0.34,
        0.42,
        0.48,
                              ClienteViajeSheetPolicy.kEsperaConductor,
        0.64,
        0.74,
        0.84,
        0.92,
        ClienteViajeSheetPolicy.kMax,
      ],
    )
                          : fasePickupConductor
      ? ClienteViajeSheetPolicy.snapSizes(
          minSize: minSize,
          hitos: <double>[
            0.32,
                                      0.40,
                                  ClienteViajeSheetPolicy.kPickupCompact,
            0.55,
            0.64,
            0.74,
            0.84,
            0.92,
            ClienteViajeSheetPolicy.kMax,
          ],
        )
                              : faseAbordoPin
          ? ClienteViajeSheetPolicy.snapSizes(
              minSize: sheetMinChild,
              hitos: <double>[
                0.28,
                0.38,
                ClienteViajeSheetPolicy.kAbordoSheetInicial,
                ClienteViajeSheetPolicy.kContenidoExpandido,
                ClienteViajeSheetPolicy.kMax,
              ],
            )
          : ClienteViajeSheetPolicy.snapSizes(
              minSize: minSize,
              hitos: <double>[
                0.30,
                0.36,
                0.44,
                                      ClienteViajeSheetPolicy.kInicialFase,
                0.58,
                0.66,
                0.74,
                0.84,
                0.92,
                ClienteViajeSheetPolicy.kMax,
              ],
            );
                      _sheetSnapSizesActuales = sheetSnapSizes;

                      final String mapWorkSig =
                          '${v.id}|$estadoEfectivo|'
                          '${v.latTaxista.toStringAsFixed(4)},'
                          '${v.lonTaxista.toStringAsFixed(4)}';
                      if (_streamMapWorkSig != mapWorkSig) {
                        _streamMapWorkSig = mapWorkSig;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted) return;
                          _maybeAnimarCamaraAlTaxista(v, estadoEfectivo);
                          _schedulePickupEtaRefresh(v, estadoEfectivo);
                        });
                      }

                    final String? faseClaveSheet = _claveFaseSheetCliente(
                      viajeId: v.id,
                      faseAbordoPin: faseAbordoPin,
                      codigoVerificado: codigoVerificado,
                      faseEnRuta: faseEnRuta,
                      fasePickup: fasePickupConductor,
                      esperandoConductor: esperandoConductor,
                    );
                    final String expandSig =
                        '${faseClaveSheet ?? 'na'}|$codigoVerificado';
                    if (faseClaveSheet != null &&
                        _sheetUltimoExpandSigProgramado != expandSig) {
                      _sheetUltimoExpandSigProgramado = expandSig;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted) return;
                        if (_sheetUsuarioInteractuandoAhora()) return;
                        if (_usuarioAcabaDeAjustarSheet()) return;
                        _maybeAutoExpandirSheetPorFaseCliente(
                          v: v,
                          estadoBase: estadoEfectivo,
                          faseAbordoPin: faseAbordoPin,
                          codigoVerificado: codigoVerificado,
                          faseEnRuta: faseEnRuta,
                          fasePickupConductor: fasePickupConductor,
                          esperandoConductor: esperandoConductor,
                        );
                      });
                    }

                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (!mounted || _yendoAlInicio) return;
                      if (ActiveTripService.debeForzarInicioClienteShell) {
                        return;
                      }
                        if (ActiveTripService.flujoPostViajeClienteBloquea(
                              v.id,
                            ) ||
                            _viajeClienteCompletadoParaPostViaje(data)) {
                          return;
                        }
                        if (_clienteAbordoEnViajeDoc(data, v) &&
                            !codigoVerificado) {
                        ActiveTripService.cancelarForzarInicioClienteShellForzado();
                          ActiveTripService.mantenerOverlayViajeEnShell(
                            NavigationService.kOverlayClienteViajeActivo,
                          );
                        }
                      });

                      // ===== DETECCIÓN DE CERCANÍA (solo fase pickup; en `en_curso` el cliente en
                      // Firestore puede quedar congelado si la app pasajero no está en primer plano
                      // → la distancia taxista-cliente salta y el banner parpadea). =====
                      if ((estadoEfectivo == EstadosViaje.aceptado ||
                              estadoEfectivo == EstadosViaje.enCaminoPickup) &&
                          !codigoVerificado &&
                          _isValidCoord(v.latTaxista, v.lonTaxista) &&
                          _isValidCoord(v.latCliente, v.lonCliente)) {
                        final double distanciaTaxista =
                            DistanciaService.calcularDistancia(
                          v.latTaxista,
                          v.lonTaxista,
                          v.latCliente,
                          v.lonCliente,
                        );
                        final bool cerca = _debugConductorCercaPickup ||
                            distanciaTaxista < 0.2; // 200 metros
                        if (_lastPickupProximity != cerca) {
                          _lastPickupProximity = cerca;
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (!mounted) return;
                            if (cerca && !_mostrarMensajeCercania) {
                              setState(() => _mostrarMensajeCercania = true);
                              _mensajeCercaniaTimer?.cancel();
                              _mensajeCercaniaTimer =
                                  Timer(const Duration(seconds: 10), () {
                                if (mounted) {
                                  setState(
                                      () => _mostrarMensajeCercania = false);
                                }
                              });
                            } else if (!cerca && _mostrarMensajeCercania) {
                              setState(() => _mostrarMensajeCercania = false);
                              _mensajeCercaniaTimer?.cancel();
                            }
                          _intentarRecuperarSheetTrasEvento();
                          });
                        }
                      }

                      final ClienteViajeFaseNavegacion faseNav =
                          ClienteViajeFaseNavegacionResolver.resolve(
                        esperandoConductor: esperandoConductor,
                        fasePickupConductor: fasePickupConductor,
                        faseAbordoPin: faseAbordoPin,
                        faseEnRuta: faseEnRuta,
                      );
                      final ClienteViajeFaseNavegacionUi faseUi =
                          ClienteViajeFaseNavegacionUi.para(faseNav);
                      final String sheetContentSig =
                          '${v.id}|$estadoEfectivo|$estadoBase|ab:$faseAbordoPin|'
                          'cv:$codigoVerificado|mc:$mostrarCodigoCliente|'
                          'pca:$panelConductorAsignado|pick:$fasePickupConductor|'
                          'fn:${faseNav.name}|'
                          'ec:$esperandoConductor|enr:$faseEnRuta|'
                          'mp:${_metodoPagoViaje(v, data)}|'
                          'pin:${codigoVerificacion.length}|ch:$cancelarHabilitado|'
                          'pemin:$_pickupEtaMinimizado';

                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          Positioned.fill(
                            child: ValueListenableBuilder<bool>(
                              valueListenable: _sheetBloqueaMapaPuntero,
                              builder: (context, bloquearMapa, child) {
                                return IgnorePointer(
                                  ignoring: bloquearMapa,
                                  child: child,
                                );
                              },
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                RepaintBoundary(
                                  child: (!_mapaPermitido ||
                                          _mapaDesactivadoPorError)
                                      ? ColoredBox(
                                          color: const Color(0xFF0A0A0A),
                                          child: Center(
                                            child: Padding(
                                              padding: const EdgeInsets.all(24),
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    _mapaDesactivadoPorError
                                                        ? 'Mapa no disponible ahora.\nAbajo tienes llamar, WhatsApp y chat con tu conductor.'
                                                        : 'Cargando mapa…',
                                                    textAlign: TextAlign.center,
                                                    style: const TextStyle(
                                                      color: Colors.white54,
                                                      height: 1.35,
                                                    ),
                                                  ),
                                                  if (_mapaDesactivadoPorError) ...[
                                                    const SizedBox(height: 16),
                                                    FilledButton.icon(
                                                      onPressed:
                                                          _reintentarMapaViajeManual,
                                                      icon:
                                                          const Icon(Icons.map),
                                                      label: const Text(
                                                          'Reintentar mapa'),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ),
                                        )
                                      : (kIsWeb
                                          ? MapaTiempoReal(
                                              key: ValueKey<String>(
                                                  'osm-viaje-${v.id}'),
                                              googleMapPadding:
                                                  ClienteViajeSheetPolicy
                                                      .googlePaddingForViajeCliente(
                                                    context,
                                                    reservarHeroAbordoPin:
                                                        faseAbordoPin &&
                                                            v.uidTaxista
                                                                .isNotEmpty,
                                                  ),
                                              initialZoom: ClienteViajeSheetPolicy
                                                  .kMapInitialZoom,
                                              origen: _isValidCoord(
                                                      v.latCliente,
                                                      v.lonCliente)
                                                  ? _latLng(v.latCliente,
                                                      v.lonCliente)
                                                  : null,
                                              destino: _isValidCoord(
                                                      v.latDestino,
                                                      v.lonDestino)
                                                  ? _latLng(v.latDestino,
                                                      v.lonDestino)
                                                  : null,
                                              ubicacionTaxista:
                                                  _ubicacionTaxistaGpsSinAnimar(
                                                v,
                                              ),
                                              puntoNavegacion:
                                                  _puntoNavegacionMapaCliente(
                                                v,
                                                estadoBase,
                                              ),
                                              mostrarOrigen: false,
                                              mostrarDestino: false,
                                              mostrarTaxista: kIsWeb &&
                                                  _uidTaxistaAsignado(v)
                                                      .isNotEmpty &&
                                                  _ubicacionTaxistaGpsSinAnimar(
                                                        v,
                                                      ) !=
                                                      null,
                                              esCliente: true,
                                              esTaxista: false,
                                              estiloCalleAnchaBlanca: true,
                                              overlayMarkers: Set<Marker>.from(
                                                markers,
                                              )..removeWhere(
                                                  (Marker m) =>
                                                      m.markerId.value ==
                                                      'taxista',
                                                ),
                                            overlayPolylines: polylinesMapa,
                                            onUserInteractWithMap: () =>
                                                _colapsarSheetPorMapaEnFase(
                                                  minChildSize: sheetMinChild,
                                                  restaurarTarget: sheetInitial,
                                                ),
                                            onUserMapGestureEnd: () =>
                                                _expandirSheetTrasMapaCliente(),
                                            )
                                          : GoogleMap(
                                              key: ValueKey<String>(
                                                  'gmap-${v.id}'),
                                              padding: ClienteViajeSheetPolicy
                                                  .googlePaddingForViajeCliente(
                                                context,
                                                reservarHeroAbordoPin:
                                                    faseAbordoPin &&
                                                        v.uidTaxista.isNotEmpty,
                                              ),
                                              initialCameraPosition:
                                                  CameraPosition(
                                                      target: initialTarget,
                                                zoom: ClienteViajeSheetPolicy
                                                    .kMapInitialZoom,
                                              ),
                                              onMapCreated:
                                                  (GoogleMapController c) {
                                                _map = c;
                                                WidgetsBinding.instance
                                                    .addPostFrameCallback(
                                                        (_) async {
                                                  final GoogleMapController?
                                                      mapRef = _map;
                                                  if (!mounted ||
                                                      mapRef == null) return;
                                                  try {
                                                    _programmaticCameraDepth++;
                                                    await mapRef.animateCamera(
                                                      CameraUpdate.newLatLngZoom(
                                                                initialTarget,
                                                        ClienteViajeSheetPolicy
                                                            .kMapInitialZoom,
                                                      ),
                                                    );
                                                  } catch (_) {
                                                    if (_programmaticCameraDepth >
                                                        0) {
                                                      _programmaticCameraDepth--;
                                                    }
                                                  }
                                                  final String bk =
                                                      '${v.id}|$estadoBase|${v.latCliente},${v.lonCliente}|'
                                                      '${v.latDestino},${v.lonDestino}|'
                                                      '${_firmaWaypointsViaje(v)}';
                                                  if (_clienteDebeUsarCamaraNavegacion(
                                                    v,
                                                    estadoBase,
                                                  )) {
                                                    _maybeAnimarCamaraAlTaxista(
                                                      v,
                                                      estadoBase,
                                                    );
                                                  } else if (_lastBoundsKey != bk) {
                                                    _lastBoundsKey = bk;
                                                    await _fitBoundsFor(v);
                                                  }
                                                });
                                              },
                                              tiltGesturesEnabled: true,
                                              onCameraMoveStarted: () {
                                                _mapGestureEndDebounce
                                                    ?.cancel();
                                                if (_seguirTaxistaCamara) {
                                                  setState(() =>
                                                      _seguirTaxistaCamara =
                                                          false);
                                                }
                                              },
                                              onCameraIdle: () {
                                                if (_programmaticCameraDepth >
                                                    0) {
                                                  _programmaticCameraDepth--;
                                                  return;
                                                }
                                                if (!_sheetMapaGestoActivo) {
                                                  return;
                                                }
                                                _mapGestureEndDebounce
                                                    ?.cancel();
                                                _mapGestureEndDebounce = Timer(
                                                  const Duration(
                                                    milliseconds: 320,
                                                  ),
                                                  () {
                                                    if (mounted) {
                                                      _expandirSheetTrasMapaCliente();
                                                    }
                                                  },
                                                );
                                              },
                                              onTap: (_) {
                                                if (_programmaticCameraDepth >
                                                    0) {
                                                  return;
                                                }
                                                _colapsarSheetPorMapaEnFase(
                                                  minChildSize: sheetMinChild,
                                                  restaurarTarget: sheetInitial,
                                                );
                                                _mapGestureEndDebounce
                                                    ?.cancel();
                                                _mapGestureEndDebounce = Timer(
                                                    const Duration(
                                                    milliseconds: 420,
                                                  ),
                                                    () {
                                                      if (mounted) {
                                                      _expandirSheetTrasMapaCliente();
                                                      }
                                                    },
                                                  );
                                              },
                                              myLocationEnabled: _myLoc,
                                              myLocationButtonEnabled: false,
                                              zoomControlsEnabled: true,
                                              markers: markers,
                                              circles: circles,
                                            polylines: polylinesMapa,
                                              compassEnabled: true,
                                              mapToolbarEnabled: false,
                                              trafficEnabled: true,
                                            )),
                                ),
                              // ===== Conductor asignado + ETA en vivo (arriba del mapa) =====
                              if (faseUi.pinHeroEnMapa &&
                                  panelConductorAsignado &&
                                  v.uidTaxista.isNotEmpty)
                                  Positioned(
                                    top: 0,
                                    left: 10,
                                    right: 10,
                                    child: SafeArea(
                                      bottom: false,
                                    child: ClienteAbordoPinHeroBar(
                                      uidTaxista: v.uidTaxista,
                                      nombreFallback: v.nombreTaxista,
                                      placaFallback: v.placa,
                                      codigoVerificacion: codigoVerificacion,
                                      pinCargando: _pinEnsureEnCurso,
                                      esMotor: v.esMotor,
                                      onLlamar: () => unawaited(
                                        _llamarConductorCliente(v),
                                      ),
                                      onChat: () =>
                                          _abrirChatConductorCliente(v),
                                      onWhatsApp: () => unawaited(
                                        _whatsAppConductorCliente(v),
                                      ),
                                    ),
                                  ),
                                ),
                              if (faseUi.chipConductorEnMapa &&
                                  panelConductorAsignado &&
                                  v.uidTaxista.isNotEmpty)
                                  Positioned(
                                    top: 0,
                                    left: 10,
                                    right: 10,
                                    child: SafeArea(
                                      bottom: false,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        ClienteConductorAsignadoTopChip(
                                          uidTaxista: v.uidTaxista,
                                          nombreFallback: v.nombreTaxista,
                                          placaFallback: v.placa,
                                          vehiculoFallback: v.tipoVehiculo,
                                          etaTitulo: estadoBase ==
                                                  EstadosViaje.enCurso
                                              ? 'Viaje en marcha · ubicación en tiempo real'
                                              : _pickupEtaTitulo,
                                          subtitulo: estadoBase ==
                                                  EstadosViaje.enCurso
                                              ? 'Seguí el carro en el mapa'
                                              : (_pickupEtaDetalle ??
                                                  'Tu conductor va hacia tu punto de recogida'),
                                          onTap: () => setState(
                                            () => _pickupEtaMinimizado =
                                                !_pickupEtaMinimizado,
                                          ),
                                          onLlamar: () =>
                                              unawaited(_llamarConductorCliente(v)),
                                          onChat: () =>
                                              _abrirChatConductorCliente(v),
                                        ),
                                        if (pulsoTaxistaEnMapa &&
                                            (!_pickupEtaMinimizado ||
                                                fasePickupConductor))
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(top: 8),
                                      child: Material(
                                        color: Colors.black
                                            .withValues(alpha: 0.88),
                                        elevation: 6,
                                        borderRadius: BorderRadius.circular(16),
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          onTap: () => setState(
                                            () => _pickupEtaMinimizado =
                                                !_pickupEtaMinimizado,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 12,
                                            ),
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                Row(
                                                  children: [
                                                    Expanded(
                                                        child: Text(
                                                          estadoBase ==
                                                                  EstadosViaje
                                                                      .enCurso
                                                          ? 'Rumbo a tu destino'
                                                          : (_pickupEtaDetalle ??
                                                              'Deslizá el panel inferior para ver todos los detalles.'),
                                                      style: const TextStyle(
                                                        color: Colors.white70,
                                                        fontSize: 13,
                                                        height: 1.35,
                                                        ),
                                                      ),
                                                    ),
                                                    Icon(
                                                      _pickupEtaMinimizado
                                                          ? Icons
                                                              .expand_more_rounded
                                                          : Icons
                                                              .expand_less_rounded,
                                                      color: Colors.white70,
                                                    ),
                                                  ],
                                                ),
                                                if (fasePickupConductor)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                            top: 10),
                                                    child:
                                                        ClienteViajeEsperaCronometro(
                                                      inicio:
                                                          inicioCaminoConductor,
                                                      modo:
                                                          ClienteViajeEsperaCronometroModo
                                                              .conductorEnCamino,
                                                      compacto: true,
                                                      mostrarEnVivo: false,
                                                    ),
                                                  ),
                                                if (!_pickupEtaMinimizado &&
                                                    (estadoBase ==
                                                            EstadosViaje
                                                                .enCurso ||
                                                        _pickupEtaDetalle !=
                                                            null ||
                                                        _pickupEtaTitulo ==
                                                            null))
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                            top: 8),
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        AnimatedSwitcher(
                                                          duration:
                                                              const Duration(
                                                                  milliseconds:
                                                                      260),
                                                          switchInCurve: Curves
                                                              .easeOutCubic,
                                                          switchOutCurve: Curves
                                                              .easeInCubic,
                                                          transitionBuilder:
                                                              (child,
                                                                  animation) {
                                                            return FadeTransition(
                                                              opacity:
                                                                  animation,
                                                              child: child,
                                                            );
                                                          },
                                                          child: Text(
                                                            estadoBase ==
                                                                    EstadosViaje
                                                                        .enCurso
                                                                ? 'Seguí la ubicación del conductor en el mapa; '
                                                                    'tocá «Seguir conductor» si soltaste el seguimiento.'
                                                                : (_pickupEtaDetalle ??
                                                                    'Deslizá el panel inferior para ver todos los detalles del viaje.'),
                                                            key: ValueKey<
                                                                String>(
                                                              estadoBase ==
                                                                      EstadosViaje
                                                                          .enCurso
                                                                  ? 'en-curso-detail'
                                                                  : (_pickupEtaDetalle ??
                                                                      'pickup-detail-default'),
                                                            ),
                                                            style:
                                                                const TextStyle(
                                                              color: Colors
                                                                  .white70,
                                                              fontSize: 13,
                                                              height: 1.35,
                                                            ),
                                                          ),
                                                        ),
                                                        if (_isValidCoord(
                                                            v.latTaxista,
                                                            v.lonTaxista))
                                                          Align(
                                                            alignment: Alignment
                                                                .centerLeft,
                                                            child:
                                                                TextButton.icon(
                                                              onPressed: () =>
                                                                  unawaited(
                                                                _openGoogleMapsVerUbicacionConductor(
                                                                  v.latTaxista,
                                                                  v.lonTaxista,
                                                                ),
                                                              ),
                                                              style: TextButton
                                                                  .styleFrom(
                                                                foregroundColor:
                                                                    const Color(
                                                                        0xFF49F18B),
                                                                padding: const EdgeInsets
                                                                    .symmetric(
                                                                    horizontal:
                                                                        0,
                                                                    vertical:
                                                                        6),
                                                                tapTargetSize:
                                                                    MaterialTapTargetSize
                                                                        .shrinkWrap,
                                                              ),
                                                              icon: const Icon(
                                                                  Icons
                                                                      .map_rounded,
                                                                  size: 18),
                                                              label: const Text(
                                                                'Navegar con mapa',
                                                                style:
                                                                    TextStyle(
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                      ],
                                  ),
                                  ),
                                ),
                              if (_tienePosTaxistaParaMapa(v) && !faseAbordoPin)
                                  Positioned(
                                  top: (panelConductorAsignado &&
                                          v.uidTaxista.isNotEmpty)
                                      ? 196
                                      : (pulsoTaxistaEnMapa ? 108 : 16),
                                    right: 16,
                                    child: FloatingActionButton.extended(
                                      onPressed: () => _centrarEnTaxista(v),
                                      icon: const Icon(Icons.my_location,
                                          color: Colors.white),
                                      label: const Text('Seguir conductor',
                                          style:
                                              TextStyle(color: Colors.white)),
                                      backgroundColor: Colors.black87,
                                      heroTag: null,
                                    ),
                                  ),
                                KeyedSubtree(
                                  key: ValueKey<String>(
                                    'pin-flotante-${v.id}-$mostrarCodigoCliente-$codigoVerificacion',
                                  ),
                                  child: _buildPinFlotanteEnMapa(
                                  viajeId: v.id,
                                    codigoVerificacion: codigoVerificacion,
                                  mostrar: mostrarCodigoCliente &&
                                      !panelConductorAsignado,
                                    cargando: _pinEnsureEnCurso,
                                    esMotor: v.esMotor,
                                  ),
                                ),
                              if (mostrarBotonTocaPinEnMapa &&
                                  !faseAbordoPin &&
                                  !faseUi.ocultarBotonTocaPinFlotanteEnMapa)
                                Positioned(
                                  left: 12,
                                  right: 12,
                                  bottom: MediaQuery.of(context).size.height *
                                      0.24,
                                  child: KeyedSubtree(
                                    key: ValueKey<String>(
                                      'toca-pin-mapa-${v.id}-$fasePickupConductor-$faseAbordoPin',
                                    ),
                                    child: _buildBotonTocaActualizarViajeFlotante(
                                      viajeId: v.id,
                                      enEsperaAbordo: fasePickupConductor,
                                    ),
                                  ),
                                ),
                              if (_tienePosTaxistaParaMapa(v) &&
                                    _seguirTaxistaCamara)
                                  Positioned(
                                  top: (panelConductorAsignado &&
                                          v.uidTaxista.isNotEmpty)
                                      ? 196
                                      : (pulsoTaxistaEnMapa ? 108 : 16),
                                    left: 16,
                                    child: AnimatedBuilder(
                                      animation: _radarCtrl,
                                      builder: (_, __) {
                                        final double t = _radarCtrl.value;
                                        final double pulso = 0.55 +
                                            (0.45 * math.sin(t * 2 * math.pi))
                                                .abs();
                                        return AnimatedContainer(
                                          duration:
                                              const Duration(milliseconds: 220),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 8,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF0D2B1A)
                                                .withValues(
                                              alpha: 0.78 + (0.18 * pulso),
                                            ),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            border: Border.all(
                                              color:
                                                  Colors.greenAccent.withValues(
                                                alpha: 0.55 + (0.4 * pulso),
                                              ),
                                              width: 1.1,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.greenAccent
                                                    .withValues(
                                                  alpha: 0.12 + (0.22 * pulso),
                                                ),
                                                blurRadius: 8 + (8 * pulso),
                                                offset: const Offset(0, 2),
                                              ),
                                            ],
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons
                                                    .fiber_manual_record_rounded,
                                                size: 12,
                                                color: Colors.greenAccent,
                                              ),
                                              SizedBox(width: 6),
                                              Text(
                                                'EN VIVO',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: 0.3,
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                              if (_isValidCoord(v.latTaxista, v.lonTaxista) &&
                                  !faseAbordoPin)
                                  Positioned(
                                    top: pulsoTaxistaEnMapa ? 164 : 72,
                                    right: 16,
                                    child: LayoutBuilder(
                                      builder: (context, constraints) {
                                        final bool narrow =
                                            MediaQuery.sizeOf(context).width <
                                                360;
                                        if (narrow) {
                                          return FloatingActionButton(
                                            onPressed: () =>
                                                _centrarClienteYTaxista(v),
                                            tooltip: 'Centrar ambos',
                                            backgroundColor: Colors.black54,
                                            heroTag: null,
                                            child: const Icon(
                                              Icons.center_focus_strong,
                                              color: Colors.white,
                                            ),
                                          );
                                        }
                                        return FloatingActionButton.extended(
                                          onPressed: () =>
                                              _centrarClienteYTaxista(v),
                                          icon: const Icon(
                                              Icons.center_focus_strong,
                                              color: Colors.white),
                                          label: const Text('Centrar ambos',
                                              style: TextStyle(
                                                  color: Colors.white)),
                                          backgroundColor: Colors.black54,
                                          heroTag: null,
                                        );
                                      },
                                    ),
                                  ),
                                // ===== MENSAJE DE CERCANÍA =====
                                if (_mostrarMensajeCercania)
                                  Positioned(
                                    top: pulsoTaxistaEnMapa ? 188 : 80,
                                    left: 16,
                                    right: 16,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 16, vertical: 12),
                                      decoration: BoxDecoration(
                                        color: Colors.greenAccent,
                                        borderRadius: BorderRadius.circular(30),
                                        boxShadow: const [
                                          BoxShadow(
                                            color: Color(0x42000000),
                                            blurRadius: 10,
                                            offset: Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: const Text(
                                        '🚕 Tu conductor está llegando',
                                        style: TextStyle(
                                          color: Colors.black,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ),
                                if (esperandoTaxista) _radarSearchingOverlay(),
                                if (esperandoTaxista)
                                  Positioned(
                                    top: 0,
                                    left: 10,
                                    right: 10,
                                    child: SafeArea(
                                      bottom: false,
                                      child: Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: ClienteViajeEsperaCronometro(
                                          inicio: inicioEsperaBusqueda,
                                          modo: ClienteViajeEsperaCronometroModo
                                              .busquedaConductor,
                                        ),
                                      ),
                                    ),
                                  ),
                                if (pulsoTaxistaEnMapa &&
                                    !faseUi.chipConductorEnMapa)
                                  Positioned(
                                    left: 12,
                                    right: 12,
                                    bottom: 10,
                                    child: Material(
                                      elevation: 8,
                                      borderRadius: BorderRadius.circular(14),
                                      color:
                                          Colors.black.withValues(alpha: 0.88),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14, vertical: 12),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.local_taxi,
                                                color: Colors.greenAccent,
                                                size: 22),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                _lineaEtaPickupCliente(
                                                    v, estadoBase),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 14,
                                                  height: 1.25,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                              if (!esperandoTaxista &&
                                  v.uidTaxista.isNotEmpty &&
                                  !faseUi.chipConductorEnMapa &&
                                  (FirebaseAuth.instance.currentUser?.uid ??
                                          '')
                                      .isNotEmpty)
                                ViajeChatMapaOverlay(
                                  viajeId: v.id,
                                  miUid: FirebaseAuth
                                      .instance.currentUser!.uid,
                                  otroUid: _uidTaxistaDelViaje(v, data),
                                  otroNombre: v.nombreTaxista.isNotEmpty
                                      ? v.nombreTaxista
                                      : 'Conductor',
                                  bottom: pulsoTaxistaEnMapa ? 78 : 12,
                                  ),
                              ],
                            ),
                          ),
                          ),
                          if (orientacionFlujo != null && !faseAbordoPin)
                            Positioned(
                              top: MediaQuery.paddingOf(context).top + 8,
                              left: 12,
                              right: 12,
                              child: ViajeFlujoOrientacionBanner(
                                mensaje: orientacionFlujo,
                              ),
                            ),
                          DraggableScrollableSheet(
                          key: ValueKey<String>('viaje-sheet-${v.id}'),
                            controller: _viajeSheetCtrl,
                          expand: true,
                          minChildSize: sheetMinChild,
                          maxChildSize: ClienteViajeSheetPolicy.kMax,
                            initialChildSize: sheetInitial,
                            snap: true,
                            snapAnimationDuration:
                                ClienteViajeSheetPolicy.kSnapDuration,
                            snapSizes: sheetSnapSizes,
                            builder: (sheetCtx, scrollController) {
                            _viajeSheetScrollCtrl = scrollController;
                              final double bottomInset =
                                  MediaQuery.viewPaddingOf(sheetCtx).bottom;
                              final double keyboardInset =
                                  MediaQuery.viewInsetsOf(sheetCtx).bottom;
                            return RepaintBoundary(
                              child: Theme(
                                data: Theme.of(sheetCtx).copyWith(
                                  splashFactory: NoSplash.splashFactory,
                                  highlightColor: Colors.transparent,
                                ),
                                child: Material(
                                  color: Colors.black,
                                  elevation: 12,
                                  shadowColor: Colors.black54,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(16),
                                  ),
                                  child: NotificationListener<
                                      DraggableScrollableNotification>(
                                onNotification:
                                    (DraggableScrollableNotification n) {
                                  if (n.extent != n.initialExtent) {
                                    _sheetUltimoGestUsuario = DateTime.now();
                                  }
                                  return false;
                                },
                                child: ClienteViajeSheetScrollHost(
                                contentSig: sheetContentSig,
                                scrollController: scrollController,
                                bottomInset: bottomInset,
                                keyboardInset: keyboardInset,
                                faseAbordoPin: faseAbordoPin,
                                onScrollDragStart: () {
                                  _sheetScrollArrastrando = true;
                                  _sheetPointerActivo = true;
                                  _sheetUltimoGestUsuario = DateTime.now();
                                },
                                onScrollDragEnd: () {
                                  _sheetScrollArrastrando = false;
                                },
                                handle: _viajeSheetHandleCliente(
                                  mostrarHintDeslizar:
                                      fasePickupConductor ||
                                          esperandoConductor ||
                                          faseEnRuta ||
                                          faseAbordoPin,
                                  minSize: sheetMinChild,
                                ),
                                childrenBuilder: () => <Widget>[
                                  if (faseUi.hintSheetSuperior != null) ...<Widget>[
                                    Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 8),
                                      child: Text(
                                        faseUi.hintSheetSuperior!,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Colors.white38,
                                          fontSize: 11.5,
                                          height: 1.35,
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (faseUi.accionesViajeAlInicioSheet) ...<Widget>[
                                    _buildClienteZonaAccionesSticky(
                                      v,
                                      estadoEfectivo,
                                      cancelarHabilitado,
                                      compacto: false,
                                      reforzarComunicacionEnSticky: false,
                                    ),
                                    _viajeSheetDivider(),
                                  ],

                                  if (faseAbordoPin) ...<Widget>[
                                    const Padding(
                                      padding: EdgeInsets.only(bottom: 10),
                                      child: Text(
                                        'Nombre, placa y PIN están fijos arriba del mapa. '
                                        'Acá elegís cómo pagar.',
                                        style: TextStyle(
                                          color: Colors.white54,
                                          fontSize: 12.5,
                                          height: 1.35,
                                        ),
                                      ),
                                    ),
                                    ..._buildClienteAbordoEssencialWidgets(
                                      v: v,
                                      data: data,
                                      estadoBase: estadoBase,
                                      codigoVerificado: codigoVerificado,
                                    ),
                                    const SizedBox(height: 10),
                                    _viajeSheetDivider('Seguridad'),
                                    EvidenciaSeguridadPinButton(
                                      viajeId: v.id,
                                    ),
                                    const SizedBox(height: 10),
                                    _viajeSheetDivider('Chat'),
                                    if ((FirebaseAuth
                                                .instance.currentUser?.uid ??
                                            '')
                                        .isNotEmpty &&
                                        v.uidTaxista.isNotEmpty)
                                      ViajeChatMensajesEnVivo(
                                        viajeId: v.id,
                                        miUid: FirebaseAuth
                                            .instance.currentUser!.uid,
                                        otroUid: _uidTaxistaDelViaje(v, data),
                                        otroNombre: v.nombreTaxista.isNotEmpty
                                            ? v.nombreTaxista
                                            : 'Conductor',
                                    ),
                                    const SizedBox(height: 8),
                                    _buildClienteZonaAccionesSticky(
                                      v,
                                      estadoEfectivo,
                                      cancelarHabilitado,
                                      compacto: true,
                                      reforzarComunicacionEnSticky:
                                          faseUi.reforzarComunicacionEnStickySheet,
                                      ocultarVolverARai:
                                          faseUi.ocultarVolverARaiEnSticky,
                                    ),
                                  ] else ...<Widget>[

                                  if (faseUi.pinVerificacionEnSheet &&
                                      mostrarCodigoCliente) ...[
                                    _buildCodigoVerificacionClienteSection(
                                      codigoVerificacion: codigoVerificacion,
                                      codigoVerificado: codigoVerificado,
                                      estadoBase: estadoBase,
                                      mostrarCodigo: mostrarCodigoCliente,
                                      esMotor: v.esMotor,
                                      viajeIdParaActualizar: v.id,
                                      integradoEnPanelConductor: true,
                                    ),
                                    const SizedBox(height: 12),
                                  ],

                                    // Mensaje solo para reservas futuras (no motor/taxi «ahora» en pool)
                                    if (estadoBase == EstadosViaje.pendiente &&
                                        v.uidTaxista.isEmpty &&
                                        v.programado &&
                                        !v.esAhora)
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        margin:
                                            const EdgeInsets.only(bottom: 16),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF1E1A0F),
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border: Border.all(
                                              color: Colors.orangeAccent
                                                  .withAlpha(120)),
                                        ),
                                        child: const Row(
                                          children: [
                                            Icon(Icons.schedule,
                                                color: Colors.orangeAccent),
                                            SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                'Tu viaje está programado. Te avisaremos cuando un taxista lo acepte.',
                                                style: TextStyle(
                                                    color: Colors.white,
                                                    fontWeight:
                                                        FontWeight.w700),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),

                                    if (esperandoTaxista)
                                      ClienteEsperaTaxistaPanel(
                                        viaje: v,
                                        esMotor: v.esMotor,
                                        conductoresCerca:
                                            driversSortedMapa.length,
                                        docsOrdenados: driversSortedMapa,
                                        fotoPorUid: _driverFotoPorUid,
                                        inicioEspera: inicioEsperaBusqueda,
                                      ),

                                    if (esperandoChoferTurismo)
                                      ClienteEsperaTurismoChoferPanel(
                                        viajeId: v.id,
                                        viajeData: data,
                                        inicioEspera: inicioEsperaBusqueda,
                                      ),

                                    _wrapSelectorMetodoPago(
                                      v: v,
                                      data: data,
                                      estadoEfectivo: estadoBase,
                                    ),

                                    if (faseUi.panelConductorEnSheet &&
                                        panelConductorAsignado)
                                      ClienteViajeConductorAsignadoPanel(
                                        viaje: v,
                                      estadoBase: estadoEfectivo,
                                        etaLinea: _lineaEtaPickupCliente(
                                          v,
                                        estadoEfectivo,
                                        ),
                                        etaTituloHttp: _pickupEtaTitulo,
                                        conductorCard: _buildDriverCard(
                                          v,
                                          soloDatosConductor: true,
                                        ),
                                      pinAbordo: mostrarCodigoCliente &&
                                              !faseAbordoPin
                                          ? _buildCodigoVerificacionClienteSection(
                                              codigoVerificacion:
                                                  codigoVerificacion,
                                              codigoVerificado:
                                                  codigoVerificado,
                                              estadoBase: estadoBase,
                                              mostrarCodigo:
                                                  mostrarCodigoCliente,
                                              esMotor: v.esMotor,
                                              viajeIdParaActualizar: v.id,
                                              integradoEnPanelConductor: true,
                                            )
                                          : null,
                                        onLlamar: () =>
                                            _llamarConductorCliente(v),
                                        onWhatsApp: () =>
                                            _whatsAppConductorCliente(v),
                                        onChat: () =>
                                            _abrirChatConductorCliente(v),
                                        onVerEnMapa: () => _centrarEnTaxista(v),
                                        onCentrarMapa: _isValidCoord(
                                                v.latTaxista, v.lonTaxista)
                                            ? () => _centrarClienteYTaxista(v)
                                            : null,
                                        inicioCamino: fasePickupConductor
                                            ? inicioCaminoConductor
                                            : null,
                                      ),
                                  if (mostrarBotonTocaPinGrande && fasePickupConductor) ...[
                                    const SizedBox(height: 10),
                                    _buildBotonTocaActualizarViaje(
                                      viajeId: v.id,
                                      enEsperaAbordo: true,
                                    ),
                                  ],
                                    if (v.uidTaxista.isNotEmpty &&
                                        !panelConductorAsignado &&
                                        _isValidCoord(
                                            v.latTaxista, v.lonTaxista))
                                      Container(
                                        margin:
                                            const EdgeInsets.only(bottom: 16),
                                        padding: const EdgeInsets.all(14),
                                        decoration: BoxDecoration(
                                          gradient: const LinearGradient(
                                            colors: [
                                              Color(0xFF0F3B27),
                                              Color(0xFF0B261A),
                                            ],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(18),
                                          border: Border.all(
                                            color: Colors.greenAccent
                                                .withValues(alpha: 0.45),
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const Row(
                                              children: [
                                                Icon(Icons.local_taxi_rounded,
                                                    color: Colors.greenAccent,
                                                    size: 22),
                                                SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    'Ahi viene tu taxi',
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      fontSize: 16,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              _lineaEtaPickupCliente(
                                                  v, estadoBase),
                                              style: const TextStyle(
                                                color: Colors.white70,
                                                height: 1.3,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),

                                    if (_mostrarAvisoTarjetaPreAbordo(
                                        v, estadoBase, data))
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 10),
                                        child: Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF1A1F2E),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            border: Border.all(
                                              color: Colors.deepPurpleAccent
                                                  .withValues(alpha: 0.35),
                                            ),
                                          ),
                                          child: Text(
                                            PagoTarjetaClienteGate.bloqueado
                                                ? 'Pago con tarjeta: cuando esté activo, al subir al vehículo y verificar el código '
                                                    'con el conductor verás el botón para pagar desde la app antes de llegar al destino.'
                                                : 'Pago con tarjeta: cuando subas al vehículo y verifiques el código '
                                                    'con el conductor, verás el botón para pagar desde la app antes de llegar al destino.',
                                            style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 13,
                                              height: 1.35,
                                            ),
                                          ),
                                        ),
                                      ),
                                    if (_mostrarAvisoTransferenciaPreAbordo(
                                        v, estadoBase, data))
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 10),
                                        child: Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF1A1F2E),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            border: Border.all(
                                              color: Colors.amberAccent
                                                  .withValues(alpha: 0.35),
                                            ),
                                          ),
                                          child: const Text(
                                            'Pago por transferencia: cuando subas al vehículo verás '
                                            'la cuenta del conductor para transferir. Al finalizar el viaje '
                                            'también recibirás el comprobante oficial con los mismos datos.',
                                            style: TextStyle(
                                              color: Colors.white70,
                                              fontSize: 13,
                                              height: 1.35,
                                            ),
                                          ),
                                        ),
                                      ),
                                    if (_mostrarDatosTransferenciaCliente(
                                        v, estadoBase, data)) ...[
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 10),
                                        child: Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF10231A),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            border: Border.all(
                                              color: Colors.greenAccent
                                                  .withValues(alpha: 0.35),
                                            ),
                                          ),
                                          child: const Text(
                                            'Ya estás a bordo o en camino al destino. '
                                            'Transferí a la cuenta del conductor abajo y conservá el comprobante. '
                                            'Al cerrar el viaje verás la factura oficial.',
                                            style: TextStyle(
                                              color: Colors.white70,
                                              fontSize: 13,
                                              height: 1.35,
                                            ),
                                          ),
                                        ),
                                      ),
                                      _buildDatosBancarios(
                                        v,
                                        _uidTaxistaDelViaje(v, data),
                                        v.precio,
                                        data,
                                      ),
                                      const SizedBox(height: 16),
                                    ],

                                    if (v.uidTaxista.isNotEmpty &&
                                        !panelConductorAsignado) ...[
                                      _buildDriverCard(v,
                                          soloDatosConductor: true),
                                      const SizedBox(height: 16),
                                            _buildCodigoVerificacionClienteSection(
                                          codigoVerificacion: codigoVerificacion,
                                          codigoVerificado: codigoVerificado,
                                          estadoBase: estadoBase,
                                          mostrarCodigo: mostrarCodigoCliente,
                                          esMotor: v.esMotor,
viajeIdParaActualizar: v.id,
                                      ),
                                    ],
                                    if (panelConductorAsignado) ...[
                                    if (mostrarBotonTocaPinGrande &&
                                        faseAbordoPin &&
                                        !mostrarCodigoCliente) ...[
                                      const SizedBox(height: 10),
                                      _buildBotonTocaActualizarViaje(
                                        viajeId: v.id,
                                        enEsperaAbordo: false,
                                      ),
                                    ],
                                    ],
                                    if (_mostrarPagoTarjetaCliente(
                                      v,
                                      estadoBase,
                                      data,
                                      codigoVerificado: codigoVerificado,
                                    )) ...[
                                      const SizedBox(height: 12),
                                      RaiPagoTarjetaPanel(
                                        viajeId: v.id,
                                        viajeData: data,
                                        montoRd: _montoTotalClienteMostrado(
                                          v,
                                          data,
                                        ),
                                        fondoOscuro: true,
                                        role: 'cliente',
                                        modoViajeEnCurso: true,
                                      ),
                                      const SizedBox(height: 16),
                                    ] else if (_mostrarTarjetaPagadaCliente(
                                        v, estadoBase, data)) ...[
                                      const SizedBox(height: 12),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF10231A),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: Colors.greenAccent
                                                .withValues(alpha: 0.45),
                                          ),
                                        ),
                                        child: const Row(
                                          children: [
                                            Icon(Icons.check_circle_outline,
                                                color: Colors.greenAccent),
                                            SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                'Pago con tarjeta confirmado. '
                                                'Al finalizar el viaje verás tu recibo.',
                                                style: TextStyle(
                                                  color: Colors.white70,
                                                  fontSize: 13,
                                                  height: 1.35,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                    ] else if (_mostrarPagoEfectivoCliente(
                                      v,
                                      estadoBase,
                                      data,
                                      codigoVerificado: codigoVerificado,
                                    )) ...[
                                      const SizedBox(height: 12),
                                      EfectivoPagoClienteBanner(
                                        montoRd: v.precio,
                                        desdeTarjeta: true,
                                      ),
                                      const SizedBox(height: 16),
                                    ],

                                    // En pickup flotante el conductor está en el mapa;
                                    // acá solo detalles del viaje y pago.
                                    if (faseUi.incluirTripInfoEnSheet)
                                      _buildTripInfoCard(
                                        v,
                                        estadoEfectivo,
                                        data: data,
                                      ),

                                    if (_simCasa) ...[
                                      const SizedBox(height: 12),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF3E2723),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: Colors.deepOrangeAccent
                                                .withValues(alpha: 0.6),
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const Text(
                                              '[SIM CASA] Prueba sin moverte',
                                              style: TextStyle(
                                                color: Colors.deepOrangeAccent,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 13,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              'Activo: kDebugMode o '
                                              '--dart-define=FLYGO_SIM_CASA=true',
                                              style: TextStyle(
                                                color: Colors.white
                                                    .withValues(alpha: 0.75),
                                                fontSize: 11,
                                                height: 1.3,
                                              ),
                                            ),
                                            const SizedBox(height: 10),
                                            TextButton.icon(
                                              onPressed: () {
                                                setState(() {
                                                  _debugConductorCercaPickup =
                                                      !_debugConductorCercaPickup;
                                                });
                                                if (!mounted) return;
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      _debugConductorCercaPickup
                                                          ? 'Simulación: conductor “cerca” del pickup.'
                                                          : 'Simulación pickup desactivada.',
                                                    ),
                                                    duration: const Duration(
                                                      seconds: 2,
                                                    ),
                                                  ),
                                                );
                                              },
                                              icon: Icon(
                                                _debugConductorCercaPickup
                                                    ? Icons.gps_off
                                                    : Icons.near_me,
                                                color: Colors.deepOrangeAccent,
                                              ),
                                              label: Text(
                                                _debugConductorCercaPickup
                                                    ? 'Quitar “conductor cerca”'
                                                    : 'Simular conductor cerca del pickup',
                                                style: const TextStyle(
                                                  color:
                                                      Colors.deepOrangeAccent,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],

                                    ],

                                    if (_paradasIntermediasResueltas(v)
                                            .isNotEmpty &&
                                        !_clienteNavegacionMultiparadaActiva(
                                            v, estadoBase)) ...[
                                      const SizedBox(height: 16),
                                      _buildParadasWidget(v),
                                    ],
                                    _bannerIdaYVuelta(v),
                                    if (faseUi.accionesViajeAlFinalSheet &&
                                        !faseAbordoPin) ...<Widget>[
                                      const SizedBox(height: 8),
                                      _viajeSheetDivider('Acciones'),
                                      _buildClienteZonaAccionesSticky(
                                        v,
                                        estadoEfectivo,
                                        cancelarHabilitado,
                                        compacto: true,
                                        reforzarComunicacionEnSticky:
                                            faseUi.reforzarComunicacionEnStickySheet,
                                        ocultarVolverARai:
                                            faseUi.ocultarVolverARaiEnSticky,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                                ),
                              );
                            },
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
      ),
    );
  }
}

class _ClienteCargaViajeGate extends StatefulWidget {
  const _ClienteCargaViajeGate({
    required this.mensaje,
    required this.onVolverInicio,
    this.onReintentar,
  });

  final String mensaje;
  final VoidCallback onVolverInicio;
  final VoidCallback? onReintentar;

  @override
  State<_ClienteCargaViajeGate> createState() => _ClienteCargaViajeGateState();
}

class _ClienteCargaViajeGateState extends State<_ClienteCargaViajeGate> {
  static const Duration _kTimeout = Duration(seconds: 12);
  Timer? _timer;
  bool _mostrarEscape = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(_kTimeout, () {
      if (!mounted) return;
      setState(() => _mostrarEscape = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Colors.greenAccent,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              widget.mensaje,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
            if (_mostrarEscape) ...[
              const SizedBox(height: 20),
              if (widget.onReintentar != null) ...[
                OutlinedButton.icon(
                  onPressed: widget.onReintentar,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Reintentar'),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                onPressed: widget.onVolverInicio,
                icon: const Icon(Icons.home_rounded, size: 18),
                label: const Text('Ir al inicio'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
