// lib/widgets/mapa_tiempo_real.dart
// Mapa en tiempo real estilo WhatsApp/inDrive: sigue tu ubicación,
// botón para volver a seguirte, long-press para marcar destino (preview con polyline).

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' as fm;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:flygo_nuevo/servicios/gps_service.dart';
import 'package:flygo_nuevo/utils/rai_live_marker_animator.dart';
import 'package:flygo_nuevo/utils/rai_map_presentation.dart';
import 'package:flygo_nuevo/utils/rai_polyline_bearing.dart';
import 'package:flygo_nuevo/widgets/rai_map_vehicle_icons.dart';
import 'package:flygo_nuevo/widgets/rai_ubicacion_activar_button.dart';
import 'package:flygo_nuevo/widgets/rai_ubicacion_rol.dart';

/// Mapa oscuro (Google Maps JSON) para resaltar la ruta blanca estilo RAI.
const String _kMapStyleBolaRealtimeDark = r'''
[{"elementType":"geometry","stylers":[{"color":"#242f3e"}]},{"elementType":"labels.text.fill","stylers":[{"color":"#8d9aa8"}]},{"elementType":"labels.text.stroke","stylers":[{"color":"#242f3e"}]},{"featureType":"road","elementType":"geometry","stylers":[{"color":"#38414e"}]},{"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#212a37"}]},{"featureType":"road","elementType":"labels.text.fill","stylers":[{"color":"#9ca5b3"}]},{"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#746855"}]},{"featureType":"water","elementType":"geometry","stylers":[{"color":"#17263c"}]}]
''';

class MapaTiempoReal extends StatefulWidget {
  final LatLng? origen; // Ubicación del cliente/pickup
  final String? origenNombre; // Nombre del origen
  final LatLng? destino; // Ubicación del destino final
  final String? destinoNombre; // Nombre del destino
  final bool mostrarOrigen; // Si debe mostrar el marcador de origen
  final bool mostrarDestino; // Si debe mostrar el marcador de destino
  final LatLng?
      ubicacionTaxista; // Ubicación del taxista (para que el cliente vea)
  final bool mostrarTaxista; // Si mostrar el marcador del taxista
  final bool esCliente; // Si es la vista del cliente
  final bool esTaxista; // Si es la vista del taxista
  /// Línea fija (ej. vista previa en detalle pool: origen → paradas → destino). No llama a Directions.
  final List<LatLng>? polylinePreviewPoints;

  /// Rutas calculadas fuera (ej. [ViajeEnCursoTaxista] vía Directions). Se fusionan con las del mapa.
  final Set<Polyline>? overlayPolylines;

  /// Marcadores extra (ej. paradas corporativas). No sustituyen origen/destino/taxista.
  final Set<Marker>? overlayMarkers;

  /// Gesto real del usuario en el mapa (no animaciones de cámara del widget). Ej. colapsar hoja inferior.
  final VoidCallback? onUserInteractWithMap;

  /// Cuando el usuario suelta el mapa (cámara en reposo) o tras un tap sin mover cámara.
  final VoidCallback? onUserMapGestureEnd;

  /// Cuando es true: mapa oscuro + polyline ancho blanco (cliente viendo al taxi hacia el encuentro).
  final bool estiloCalleAnchaBlanca;

  /// El padre (p. ej. viaje en curso) muestra su propio aviso con botón «Activar ubicación».
  final bool suprimirBannerUbicacionLocal;

  /// Capa de tráfico en vivo (tapones / congestión) — Google Maps.
  final bool mostrarTrafico;

  /// Cuando el taxista navega: encuadra vehículo + este punto (cliente o destino).
  final LatLng? puntoNavegacion;

  /// Reserva de espacio para bottom sheet u otros overlays (encuadre de cámara).
  final EdgeInsets? googleMapPadding;

  /// Zoom inicial del mapa nativo (sustituye el 12 por defecto si se pasa).
  final double? initialZoom;

  const MapaTiempoReal({
    super.key,
    this.origen,
    this.origenNombre,
    this.destino,
    this.destinoNombre,
    this.mostrarOrigen = true,
    this.mostrarDestino = true,
    this.ubicacionTaxista,
    this.mostrarTaxista = false,
    this.esCliente = false,
    this.esTaxista = true,
    this.polylinePreviewPoints,
    this.overlayPolylines,
    this.overlayMarkers,
    this.onUserInteractWithMap,
    this.onUserMapGestureEnd,
    this.estiloCalleAnchaBlanca = false,
    this.suprimirBannerUbicacionLocal = false,
    this.mostrarTrafico = true,
    this.puntoNavegacion,
    this.googleMapPadding,
    this.initialZoom,
  });

  @override
  State<MapaTiempoReal> createState() => _MapaTiempoRealState();
}

class _MapaTiempoRealState extends State<MapaTiempoReal>
    with SingleTickerProviderStateMixin {
  GoogleMapController? _map;
  final fm.MapController _fmCtrl = fm.MapController();
  StreamSubscription<Position>? _posSub;
  Timer? _markerRefreshDebounce;
  static const String _kTaxistaAnimId = 'taxista_live';
  static const String _kYoTaxistaAnimId = 'yo_taxista_live';
  late final RaiLiveMarkerAnimator _taxistaAnim;

  static const LatLng _fallback = LatLng(18.4861, -69.9312); // Santo Domingo
  final Set<Marker> _markers = <Marker>{};
  final Map<String, double> _webMarkerBearings = <String, double>{};
  final Set<Polyline> _polylines = <Polyline>{};
  final Set<Circle> _circles = <Circle>{};

  bool _myLocEnabled = false;
  bool _serviceOn = true;
  bool _following = true; // si es true, la cámara te sigue
  bool _mapReady = false;

  /// Evita confundir [onUserInteractWithMap] con movimientos por código (GPS, fit bounds, etc.).
  int _programmaticCameraDepth = 0;

  // Antirebote de animaciones de cámara (siempre respectar; antes solo si _movingCamera y permitía spam)
  DateTime _lastAnim = DateTime.fromMillisecondsSinceEpoch(0);
  final Duration _animMinGap = const Duration(milliseconds: 650);
  LatLng? _lastCameraFollowTarget;

  LatLng? _lastLatLng;
  LatLng? _prevVehicleLatLng;
  double _lastBearing = 0;

  LatLng? _destinoSeleccionado; // si el usuario deja presionado

  Timer? _mapGestureEndDebounce;

  static bool _coordsValid(LatLng? p) {
    if (p == null) return false;
    return p.latitude.isFinite &&
        p.longitude.isFinite &&
        !(p.latitude == 0 && p.longitude == 0);
  }

  bool get _usaUbicacionTaxistaPasiva =>
      widget.esTaxista &&
      !widget.mostrarTaxista &&
      _coordsValid(widget.ubicacionTaxista);

  @override
  void initState() {
    super.initState();
    _taxistaAnim = RaiLiveMarkerAnimator(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
      onTick: () {
        if (!mounted) return;
        _scheduleMarkerRefresh();
        if (widget.esCliente && widget.mostrarTaxista && _following) {
          _seguirVistaClienteAnimada();
        }
      },
    );
    unawaited(RaiMapVehicleIcons.ensureLoaded().then((_) {
      if (mounted) _actualizarMarcadores();
    }));
    _iniciarUbicacion();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _actualizarMarcadores();
    });
  }

  @override
  void didUpdateWidget(MapaTiempoReal oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool origenChanged = oldWidget.origen != widget.origen;
    final bool destinoChanged = oldWidget.destino != widget.destino;
    final bool taxiChanged =
        oldWidget.ubicacionTaxista != widget.ubicacionTaxista;

    // Solo re-centrar cámara cuando cambian origen/destino (puntos fijos del viaje).
    // Si solo se mueve el taxista, actualizar marcadores sin animar la cámara (evita parpadeo).
    final bool previewChanged = !_listLatLngEquals(
      oldWidget.polylinePreviewPoints,
      widget.polylinePreviewPoints,
    );
    if (origenChanged || destinoChanged || previewChanged) {
      _actualizarMarcadores();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_tienePuntosFijosParaEncuadrar()) {
          _following = false;
          _fitAllVisiblePoints();
        } else {
          _centrarEnPuntoImportante();
        }
      });
      return;
    }
    if (taxiChanged && (widget.mostrarTaxista || _usaUbicacionTaxistaPasiva)) {
      final LatLng? nuevo = widget.ubicacionTaxista;
      if (nuevo != null) {
        if (widget.mostrarTaxista && widget.esCliente) {
          _syncMarcadorVehiculoAnimado(
            animId: _kTaxistaAnimId,
            target: nuevo,
            anterior: _prevVehicleLatLng,
          );
        } else {
          final double? b = RaiMapVehicleIcons.bearingEntre(
            _prevVehicleLatLng,
            nuevo,
            minMetros: 3,
          );
          if (b != null) _lastBearing = b;
        }
        _prevVehicleLatLng = nuevo;
      }
      if (_usaUbicacionTaxistaPasiva) {
        _lastLatLng = widget.ubicacionTaxista;
        _myLocEnabled = true;
        _serviceOn = true;
      }
      _actualizarMarcadores();
      if (widget.esCliente && widget.mostrarTaxista && _following) {
        unawaited(_seguirCamaraClienteConductor());
      }
    }
  }

  static bool _listLatLngEquals(List<LatLng>? a, List<LatLng>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].latitude != b[i].latitude || a[i].longitude != b[i].longitude) {
        return false;
      }
    }
    return true;
  }

  @override
  void dispose() {
    _mapGestureEndDebounce?.cancel();
    _markerRefreshDebounce?.cancel();
    _posSub?.cancel();
    _taxistaAnim.dispose();
    _map?.dispose();
    super.dispose();
  }

  Polyline? _polylineOverlayPorId(String id) {
    final Set<Polyline>? overlay = widget.overlayPolylines;
    if (overlay == null) return null;
    for (final Polyline p in overlay) {
      if (p.polylineId.value == id) return p;
    }
    return null;
  }

  List<LatLng> _puntosRutaSnapTaxista() {
    for (final String id
        in const <String>['ruta', 'ruta_leg_actual', 'pickup']) {
      final Polyline? p = _polylineOverlayPorId(id);
      if (p != null && p.points.length >= 2) return p.points;
    }

    final List<LatLng>? preview = widget.polylinePreviewPoints;
    if (preview != null && preview.length >= 2) return preview;

    final Set<Polyline>? overlay = widget.overlayPolylines;
    if (overlay != null) {
      List<LatLng>? mejor;
      int mejorLen = 0;
      for (final Polyline p in overlay) {
        final String id = p.polylineId.value;
        if (id.endsWith('_glow')) continue;
        if (id == 'preview_viaje' ||
            id == 'preview_origen_destino_live' ||
            id == 'pickup_live_taxista') {
          continue;
        }
        if (p.points.length >= 2 && p.points.length > mejorLen) {
          mejorLen = p.points.length;
          mejor = p.points;
        }
      }
      if (mejor != null) return mejor;
    }

    for (final Polyline p in _polylines) {
      if (p.polylineId.value.endsWith('_glow')) continue;
      if (p.points.length >= 2) return p.points;
    }
    return const <LatLng>[];
  }

  void _scheduleMarkerRefresh() {
    _markerRefreshDebounce?.cancel();
    _markerRefreshDebounce = Timer(const Duration(milliseconds: 100), () {
      if (mounted) _actualizarMarcadores();
    });
  }

  static double _haversineM(LatLng a, LatLng b) {
    const double R = 6371000.0;
    final dLat = (b.latitude - a.latitude) * math.pi / 180.0;
    final dLon = (b.longitude - a.longitude) * math.pi / 180.0;
    final la1 = a.latitude * math.pi / 180.0;
    final la2 = b.latitude * math.pi / 180.0;
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(la1) * math.cos(la2) * math.sin(dLon / 2) * math.sin(dLon / 2);
    return R * (2 * math.atan2(math.sqrt(h), math.sqrt(1 - h)));
  }

  bool _tienePuntosFijosParaEncuadrar() {
    int n = 0;
    if (widget.mostrarOrigen && widget.origen != null) n++;
    if (widget.mostrarDestino && widget.destino != null) n++;
    final List<LatLng>? preview = widget.polylinePreviewPoints;
    if (preview != null && preview.length >= 2) n += 2;
    return n >= 2;
  }

  void _fitAllVisiblePoints() {
    if (!_mapReady) return;
    final List<LatLng> pts = <LatLng>[];
    if (widget.mostrarOrigen && widget.origen != null) {
      pts.add(widget.origen!);
    }
    if (widget.mostrarDestino && widget.destino != null) {
      pts.add(widget.destino!);
    }
    if (widget.mostrarTaxista && widget.ubicacionTaxista != null) {
      pts.add(widget.ubicacionTaxista!);
    }
    if (_lastLatLng != null && widget.esTaxista) {
      pts.add(_lastLatLng!);
    }
    final List<LatLng>? preview = widget.polylinePreviewPoints;
    if (preview != null) pts.addAll(preview);
    if (pts.length >= 2) {
      unawaited(_fitToMultiple(pts));
    } else if (pts.length == 1) {
      unawaited(_animateTo(pts.first, zoom: 16));
    }
  }

  void _centrarEnPuntoImportante() {
    if (!_mapReady) return;
    if (!kIsWeb && _map == null) return;

    if (_tienePuntosFijosParaEncuadrar()) {
      _fitAllVisiblePoints();
      return;
    }

    LatLng target;

    // Prioridad:
    // 1. Si es taxista y debe mostrar origen (cliente) -> centrar en cliente
    // 2. Si debe mostrar destino -> centrar en destino
    // 3. Si no, centrar en ubicación actual
    if (widget.esTaxista && widget.mostrarOrigen && widget.origen != null) {
      target = widget.origen!;
      _following = false;
    } else if (widget.mostrarDestino && widget.destino != null) {
      target = widget.destino!;
      _following = false;
    } else if (_lastLatLng != null) {
      target = _lastLatLng!;
      _following = true;
    } else {
      target = _fallback;
    }

    _animateTo(target, zoom: 16);
  }

  void _actualizarMarcadores() {
    _markers.clear();
    _webMarkerBearings.clear();

    Marker vehiculoMarker({
      required String id,
      required LatLng position,
      required double bearing,
      required bool vistaCliente,
      String title = 'Tu conductor',
    }) {
      final BitmapDescriptor? icon = vistaCliente
          ? (RaiMapVehicleIcons.taxiClienteAsignado ??
              RaiMapVehicleIcons.taxiCliente)
          : RaiMapVehicleIcons.taxista;
      final double rot = vistaCliente
          ? RaiMapVehicleIcons.rotationTaxiCliente(bearing)
          : RaiMapVehicleIcons.rotationTaxista(bearing);
      _webMarkerBearings[id] = bearing;
      return Marker(
        markerId: MarkerId(id),
        position: position,
        infoWindow: InfoWindow(title: title),
        icon: icon ??
            BitmapDescriptor.defaultMarkerWithHue(
              vistaCliente
                  ? BitmapDescriptor.hueYellow
                  : BitmapDescriptor.hueRed,
            ),
        rotation: icon != null ? rot : 0,
        flat: icon != null,
        anchor: icon != null ? const Offset(0.5, 0.5) : const Offset(0.5, 1.0),
        zIndexInt: 9,
      );
    }

    // Marcador del taxista (vista cliente)
    if (widget.mostrarTaxista && widget.ubicacionTaxista != null) {
      final LatLng raw = widget.ubicacionTaxista!;
      final LatLng pos = widget.esCliente
          ? _taxistaAnim.position(_kTaxistaAnimId, raw)
          : raw;
      final double bearing = widget.esCliente
          ? _taxistaAnim.bearing(_kTaxistaAnimId, fallback: _lastBearing)
          : _lastBearing;
      _markers.add(vehiculoMarker(
        id: 'taxista',
        position: pos,
        bearing: bearing,
        vistaCliente: true,
        title: 'Tu taxista',
      ));
    }

    // Marcador de origen (cliente)
    if (widget.mostrarOrigen && widget.origen != null) {
      _markers.add(Marker(
        markerId: const MarkerId('origen'),
        position: widget.origen!,
        infoWindow: InfoWindow(
          title: widget.esTaxista ? 'Recoger cliente' : 'Mi ubicación',
          snippet: widget.origenNombre ?? 'Punto de recogida',
        ),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        zIndexInt: 5,
      ));
    }

    // Marcador de destino
    if (widget.mostrarDestino && widget.destino != null) {
      _markers.add(Marker(
        markerId: const MarkerId('destino'),
        position: widget.destino!,
        infoWindow: InfoWindow(
          title: 'Destino',
          snippet: widget.destinoNombre ?? 'Lugar de destino',
        ),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        zIndexInt: 6,
      ));
    }

    RaiMapPresentation.syncHalos(
      circles: _circles,
      origen: widget.mostrarOrigen ? widget.origen : null,
      destino: widget.mostrarDestino ? widget.destino : null,
    );

    // Vehículo del taxista en GPS en vivo (o posición pasiva del viaje).
    if (_lastLatLng != null &&
        (widget.esTaxista || _usaUbicacionTaxistaPasiva)) {
      final LatLng yoPos = widget.esTaxista
          ? _taxistaAnim.position(_kYoTaxistaAnimId, _lastLatLng!)
          : _lastLatLng!;
      final double yoBearing = widget.esTaxista
          ? _taxistaAnim.bearing(_kYoTaxistaAnimId, fallback: _lastBearing)
          : _lastBearing;
      _markers.add(vehiculoMarker(
        id: 'yo',
        position: yoPos,
        bearing: yoBearing,
        vistaCliente: false,
        title: 'Mi ubicación',
      ));
    } else if (_lastLatLng != null && !widget.mostrarTaxista) {
      _markers.add(Marker(
        markerId: const MarkerId('yo'),
        position: _lastLatLng!,
        infoWindow: const InfoWindow(title: 'Mi ubicación'),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        zIndexInt: 2,
      ));
    }

    // Si hay destino seleccionado manualmente
    if (_destinoSeleccionado != null) {
      _markers.add(Marker(
        markerId: const MarkerId('destino_manual'),
        position: _destinoSeleccionado!,
        infoWindow: const InfoWindow(title: 'Destino seleccionado'),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        zIndexInt: 1,
      ));
    }

    _polylines.removeWhere((p) =>
        p.polylineId.value == 'preview_trip' ||
        p.polylineId.value == 'preview_trip_glow');
    final pts = widget.polylinePreviewPoints;
    if (pts != null && pts.length >= 2) {
      if (widget.estiloCalleAnchaBlanca) {
        _polylines.add(Polyline(
          polylineId: const PolylineId('preview_trip_glow'),
          points: pts,
          width: 22,
          color: const Color(0x66000000),
          geodesic: true,
          jointType: JointType.round,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
        ));
      }
      _polylines.add(Polyline(
        polylineId: const PolylineId('preview_trip'),
        points: pts,
        width: widget.estiloCalleAnchaBlanca ? 16 : 5,
        color: widget.estiloCalleAnchaBlanca
            ? const Color(0xFFFFFFFF)
            : const Color(0xFF49F18B),
        geodesic: true,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      ));
    }

    if (mounted) setState(() {});
  }

  Future<void> _iniciarUbicacion() async {
    if (_usaUbicacionTaxistaPasiva) {
      _lastLatLng = widget.ubicacionTaxista;
      _myLocEnabled = true;
      _serviceOn = true;
      if (mounted) {
        _actualizarMarcadores();
        if (_mapReady && _lastLatLng != null) {
          unawaited(_animateTo(_lastLatLng!, zoom: 16));
        }
      }
      return;
    }

    if (kIsWeb) {
      await _iniciarUbicacionWeb(pedirPermiso: true);
      return;
    }

    // Móvil: pasivo (widget de mapa) — sin diálogo automático.
    final ({bool serviceEnabled, LocationPermission permission}) snap =
        await GpsService.readServiceAndPermissionStabilizedNoRequest();
    _serviceOn = snap.serviceEnabled;
    if (!_serviceOn && mounted) {
      _snack('Activa la ubicación del dispositivo (GPS).');
    }
    if (!mounted) return;

    final denied = !snap.serviceEnabled ||
        snap.permission == LocationPermission.denied ||
        snap.permission == LocationPermission.deniedForever;
    setState(() => _myLocEnabled = !denied);
    if (denied) return;

    final last = await Geolocator.getLastKnownPosition();
    if (mounted && last != null) {
      final here = LatLng(last.latitude, last.longitude);
      if (widget.esTaxista) {
        _syncMarcadorVehiculoAnimado(
          animId: _kYoTaxistaAnimId,
          target: here,
          anterior: null,
          headingGps:
              last.heading.isFinite && last.heading >= 0 ? last.heading : null,
        );
      }
      _lastLatLng = here;
      _actualizarMarcadores();
      if (!widget.esTaxista && last.heading.isFinite) {
        _lastBearing = last.heading;
      }
    }

    _posSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 5,
      ),
    ).listen(_onPosicionLive, onError: (_) {
      if (mounted) _snack('No se pudo obtener la ubicación en vivo.');
    });
  }

  void _syncMarcadorVehiculoAnimado({
    required String animId,
    required LatLng target,
    LatLng? anterior,
    double? headingGps,
  }) {
    final List<LatLng> ruta = _puntosRutaSnapTaxista();
    final double bearing = RaiMapVehicleIcons.resolverBearing(
      actual: target,
      anterior: anterior,
      headingGps: headingGps,
      rutaPolyline: ruta.isEmpty ? null : ruta,
      fallback: _lastBearing,
    );
    _taxistaAnim.syncTargets(
      <String, LatLng>{animId: target},
      headings: <String, double?>{animId: bearing},
    );
    _lastBearing = bearing;
  }

  void _onPosicionLive(Position pos) {
    final here = LatLng(pos.latitude, pos.longitude);
    final double? headingGps = pos.heading.isFinite && pos.speed > 0.5
        ? pos.heading
        : (pos.heading.isFinite && pos.heading >= 0 ? pos.heading : null);

    if (widget.esTaxista) {
      _syncMarcadorVehiculoAnimado(
        animId: _kYoTaxistaAnimId,
        target: here,
        anterior: _prevVehicleLatLng ?? _lastLatLng,
        headingGps: headingGps,
      );
    } else {
      final List<LatLng> ruta = _puntosRutaSnapTaxista();
      final b = RaiMapVehicleIcons.resolverBearing(
        actual: here,
        anterior: _prevVehicleLatLng ?? _lastLatLng,
        headingGps: headingGps,
        rutaPolyline: ruta.isEmpty ? null : ruta,
        fallback: _lastBearing,
      );
      _lastBearing = b;
    }

    _prevVehicleLatLng = _lastLatLng;
    _lastLatLng = here;
    _scheduleMarkerRefresh();

    final LatLng camHere = widget.esTaxista
        ? _taxistaAnim.position(_kYoTaxistaAnimId, here)
        : here;

    if (_following && (widget.esTaxista || kIsWeb)) {
      if (widget.esTaxista) {
        unawaited(
          _seguirCamaraNavegacionTaxista(
            vehicle: camHere,
            nav: widget.puntoNavegacion,
          ),
        );
      } else {
        _animateTo(
          camHere,
          zoom: RaiMapPresentation.followZoomNavigationPickup,
          followMode: true,
        );
      }
    }
  }

  Future<void> _seguirCamaraNavegacionTaxista({
    required LatLng vehicle,
    LatLng? nav,
  }) async {
    if (!_mapReady || !_following || !widget.esTaxista) return;

    final List<LatLng> ruta = _puntosRutaSnapTaxista();
    double bearing =
        _taxistaAnim.bearing(_kYoTaxistaAnimId, fallback: _lastBearing);
    LatLng anchor = vehicle;
    if (ruta.length >= 2) {
      final RaiPolylineSnap? snap = RaiPolylineBearing.snapAlongRoute(
        polyline: ruta,
        position: vehicle,
      );
      if (snap != null) {
        anchor = snap.position;
        bearing = snap.bearing;
      }
    } else if (nav != null && _coordsValid(nav)) {
      bearing = Geolocator.bearingBetween(
        vehicle.latitude,
        vehicle.longitude,
        nav.latitude,
        nav.longitude,
      );
    }

    final bool haciaDestino = nav != null &&
        _coordsValid(widget.destino) &&
        Geolocator.distanceBetween(
              nav.latitude,
              nav.longitude,
              widget.destino!.latitude,
              widget.destino!.longitude,
            ) <
            140;

    final double zoom = haciaDestino
        ? RaiMapPresentation.followZoomNavigationTrip
        : RaiMapPresentation.followZoomNavigationPickup;
    final double tilt = haciaDestino
        ? RaiMapPresentation.followTiltNavigationTrip
        : RaiMapPresentation.followTiltNavigationPickup;

    if (kIsWeb) {
      _animateTo(
        anchor,
        zoom: zoom,
        bearing: bearing,
        tilt: tilt,
        followMode: true,
      );
      return;
    }

    final GoogleMapController? c = _map;
    if (c == null) return;

    final LatLng target = RaiMapPresentation.cameraTargetNavigation(
      vehicle: anchor,
      bearingDegrees: bearing,
      haciaDestino: haciaDestino,
    );

    _programmaticCameraDepth++;
    await RaiMapPresentation.animateNavigationFollow(
      c,
      target: target,
      bearing: bearing,
      tilt: tilt,
      zoom: zoom,
    );
  }

  void _seguirVistaClienteAnimada() {
    unawaited(_seguirCamaraClienteConductor());
  }

  bool _clienteHaciaDestino() {
    final LatLng? nav = widget.puntoNavegacion;
    final LatLng? dest = widget.destino;
    if (!_coordsValid(nav) || !_coordsValid(dest)) return false;
    final LatLng n = nav!;
    final LatLng d = dest!;
    return Geolocator.distanceBetween(
          n.latitude,
          n.longitude,
          d.latitude,
          d.longitude,
        ) <
        180;
  }

  Future<void> _seguirCamaraClienteConductor() async {
    if (!_mapReady || !_following) return;
    if (!widget.esCliente || !widget.mostrarTaxista) return;
    final LatLng? taxi = widget.ubicacionTaxista;
    if (!_coordsValid(taxi)) return;

    final DateTime now = DateTime.now();
    if (now.difference(_lastAnim) < const Duration(milliseconds: 200)) {
      return;
    }

    final LatLng vehicle = _taxistaAnim.position(_kTaxistaAnimId, taxi!);
    final List<LatLng> ruta = _puntosRutaSnapTaxista();
    double bearing =
        _taxistaAnim.bearing(_kTaxistaAnimId, fallback: _lastBearing);
    LatLng anchor = vehicle;
    if (ruta.length >= 2) {
      final RaiPolylineSnap? snap = RaiPolylineBearing.snapAlongRoute(
        polyline: ruta,
        position: vehicle,
      );
      if (snap != null) {
        anchor = snap.position;
        bearing = snap.bearing;
      }
    } else if (_coordsValid(widget.puntoNavegacion)) {
      bearing = Geolocator.bearingBetween(
        vehicle.latitude,
        vehicle.longitude,
        widget.puntoNavegacion!.latitude,
        widget.puntoNavegacion!.longitude,
      );
    }

    final bool haciaDestino = _clienteHaciaDestino();
    final double zoom = haciaDestino
        ? RaiMapPresentation.followZoomNavigationTrip
        : RaiMapPresentation.followZoomNavigationPickup;
    final double tilt = haciaDestino
        ? RaiMapPresentation.followTiltNavigationTrip
        : RaiMapPresentation.followTiltNavigationPickup;
    final LatLng target = RaiMapPresentation.cameraTargetNavigation(
      vehicle: anchor,
      bearingDegrees: bearing,
      haciaDestino: haciaDestino,
    );

    await _animateTo(
      target,
      zoom: zoom,
      bearing: bearing,
      tilt: tilt,
      followMode: true,
    );
  }

  Future<void> _fitNavigationCamera(List<LatLng> pts) async {
    if (!_mapReady || pts.length < 2) return;
    final now = DateTime.now();
    if (now.difference(_lastAnim) < const Duration(milliseconds: 520)) {
      return;
    }
    final LatLngBounds bounds = RaiMapPresentation.boundsFromPoints(pts);
    if (kIsWeb) {
      try {
        _fmCtrl.fitCamera(
          fm.CameraFit.bounds(
            bounds: fm.LatLngBounds(
              ll.LatLng(bounds.southwest.latitude, bounds.southwest.longitude),
              ll.LatLng(bounds.northeast.latitude, bounds.northeast.longitude),
            ),
            padding: const EdgeInsets.all(72),
          ),
        );
        _lastAnim = now;
      } catch (_) {}
      return;
    }
    final GoogleMapController? c = _map;
    if (c == null) return;
    _programmaticCameraDepth++;
    try {
      await RaiMapPresentation.fitBounds(
        c,
        bounds,
        padding: 108,
        maxZoom: RaiMapPresentation.maxZoomTrip,
      );
      _lastAnim = now;
    } catch (_) {
      if (_programmaticCameraDepth > 0) _programmaticCameraDepth--;
    }
  }

  /// Web (PC / laptop / tablet): pide permiso del navegador y centra el mapa.
  Future<void> _iniciarUbicacionWeb({required bool pedirPermiso}) async {
    _serviceOn = await GpsService.isServiceEnabled();
    var perm = await GpsService.checkPermission();
    if (pedirPermiso && !GpsService.permissionUsable(perm)) {
      perm = await GpsService.requestPermissionExplicitUser();
    }
    if (!mounted) return;

    _serviceOn = await GpsService.isServiceEnabled();
    final ok =
        _serviceOn && GpsService.permissionUsable(perm);
    setState(() => _myLocEnabled = ok);
    if (!ok) {
      if (mounted) {
        _snack(
          perm == LocationPermission.deniedForever
              ? 'Ubicación bloqueada en el navegador. Permitila en el candado de la barra de dirección.'
              : 'Tocá «Permitir ubicación» para ver tu posición en el mapa.',
        );
      }
      return;
    }

    final pos = await GpsService.obtenerUbicacionMapaProduccion();
    if (!mounted) return;
    if (pos != null) {
      _lastLatLng = LatLng(pos.latitude, pos.longitude);
      if (pos.heading.isFinite) _lastBearing = pos.heading;
      _following = true;
      _actualizarMarcadores();
      if (_mapReady) {
        await _animateTo(_lastLatLng!, zoom: 16);
      }
    }

    await _posSub?.cancel();
    _posSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 8,
      ),
    ).listen(_onPosicionLive, onError: (_) {
      if (mounted) _snack('No se pudo seguir la ubicación en vivo.');
    });
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  // ====== Cámara / animaciones ======
  Future<void> _animateTo(
    LatLng p, {
    double? zoom,
    double? tilt,
    double? bearing,
    bool followMode = false,
  }) async {
    if (!_mapReady) return;

    final now = DateTime.now();

    if (!followMode) {
      _lastCameraFollowTarget = null;
    }

    final sinceAnim = now.difference(_lastAnim);
    if (sinceAnim < _animMinGap) {
      if (!followMode) return;
      if (_lastCameraFollowTarget != null &&
          _haversineM(_lastCameraFollowTarget!, p) < 22.0) {
        return;
      }
    }

    if (kIsWeb) {
      try {
        _fmCtrl.move(ll.LatLng(p.latitude, p.longitude), zoom ?? 16);
        _lastAnim = DateTime.now();
        if (followMode) _lastCameraFollowTarget = p;
      } catch (_) {}
      return;
    }

    final c = _map;
    if (c == null) return;

    _programmaticCameraDepth++;
    try {
      await c.animateCamera(CameraUpdate.newCameraPosition(
        CameraPosition(
          target: p,
          zoom: zoom ?? 16,
          tilt: tilt ?? 0,
          bearing: (bearing ?? 0) % 360,
        ),
      ));
      _lastAnim = DateTime.now();
      if (followMode) _lastCameraFollowTarget = p;
    } catch (_) {
      if (_programmaticCameraDepth > 0) _programmaticCameraDepth--;
      try {
        _programmaticCameraDepth++;
        c.moveCamera(CameraUpdate.newLatLngZoom(p, zoom ?? 16));
        _lastAnim = DateTime.now();
        if (followMode) _lastCameraFollowTarget = p;
      } catch (_) {
        if (_programmaticCameraDepth > 0) _programmaticCameraDepth--;
      }
    }
  }

  Future<void> _fitToMultiple(List<LatLng> pts) async {
    if (!_mapReady || pts.length < 2) return;
    final LatLngBounds bounds = RaiMapPresentation.boundsFromPoints(pts);

    if (kIsWeb) {
      try {
        _fmCtrl.fitCamera(
          fm.CameraFit.bounds(
            bounds: fm.LatLngBounds(
              ll.LatLng(bounds.southwest.latitude, bounds.southwest.longitude),
              ll.LatLng(bounds.northeast.latitude, bounds.northeast.longitude),
            ),
            padding: const EdgeInsets.all(88),
          ),
        );
      } catch (_) {}
      return;
    }

    final GoogleMapController? c = _map;
    if (c == null) return;
    _programmaticCameraDepth++;
    await RaiMapPresentation.fitBounds(c, bounds, padding: 96);
  }

  Future<void> _fitTo(LatLng a, LatLng b) async {
    await _fitToMultiple(<LatLng>[a, b]);
  }

  // ====== Interacciones ======
  void _onMapCameraIdle() {
    if (_programmaticCameraDepth > 0) {
      _programmaticCameraDepth--;
      return;
    }
    _mapGestureEndDebounce?.cancel();
    widget.onUserMapGestureEnd?.call();
  }

  void _onUserGesture() {
    if (_programmaticCameraDepth > 0) return;
    _mapGestureEndDebounce?.cancel();
    if (_following) setState(() => _following = false);
    widget.onUserInteractWithMap?.call();
  }

  void _onMapTap(LatLng _) {
    if (_programmaticCameraDepth > 0) return;
    _onUserGesture();
    _mapGestureEndDebounce?.cancel();
    _mapGestureEndDebounce = Timer(const Duration(milliseconds: 420), () {
      if (!mounted) return;
      widget.onUserMapGestureEnd?.call();
    });
  }

  Future<void> _onLongPress(LatLng p) async {
    _mapGestureEndDebounce?.cancel();
    widget.onUserInteractWithMap?.call();
    _destinoSeleccionado = p;
    _actualizarMarcadores();
    final me = _lastLatLng ?? _fallback;

    _polylines
      ..clear()
      ..add(Polyline(
        polylineId: const PolylineId('preview'),
        points: [me, p],
        width: widget.estiloCalleAnchaBlanca ? 14 : 5,
        color: widget.estiloCalleAnchaBlanca
            ? const Color(0xFFFFFFFF)
            : const Color(0xFF49F18B),
        geodesic: true,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      ));
    setState(() {});
    await _fitTo(me, p);
  }

  // Métodos públicos para controlar la cámara desde fuera
  Future<void> centrarEnOrigen() async {
    if (widget.origen != null && _mapReady) {
      setState(() => _following = false);
      await _animateTo(widget.origen!, zoom: 17);
    }
  }

  Future<void> centrarEnDestino() async {
    final destino = _destinoSeleccionado ?? widget.destino;
    if (destino != null && _mapReady) {
      setState(() => _following = false);
      await _animateTo(destino, zoom: 17);
    }
  }

  Future<void> centrarEnMiUbicacion() async {
    if (kIsWeb && (_lastLatLng == null || !_myLocEnabled)) {
      await _iniciarUbicacionWeb(pedirPermiso: true);
    }
    if (_lastLatLng != null && _mapReady) {
      setState(() => _following = true);
      await _animateTo(_lastLatLng!, zoom: 17);
    }
  }

  // ====== UI ======
  Widget _mapaPlataforma() {
    if (kIsWeb) return _mapaOsmWeb();
    final double zoom = widget.initialZoom ?? 12;
    return GoogleMap(
      padding: widget.googleMapPadding ?? EdgeInsets.zero,
      initialCameraPosition: CameraPosition(target: _fallback, zoom: zoom),
      onMapCreated: (ctrl) async {
        _map = ctrl;
        _mapReady = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _centrarEnPuntoImportante();
        });
      },
      style: widget.estiloCalleAnchaBlanca ? _kMapStyleBolaRealtimeDark : null,
      myLocationEnabled: _myLocEnabled &&
          !((widget.esTaxista || _usaUbicacionTaxistaPasiva) &&
              RaiMapVehicleIcons.listo),
      myLocationButtonEnabled: false,
      compassEnabled: true,
      zoomControlsEnabled: false,
      rotateGesturesEnabled: true,
      tiltGesturesEnabled: true,
      markers: {
        ..._markers,
        ...?widget.overlayMarkers,
      },
      polylines: {
        ..._polylines,
        ...?widget.overlayPolylines,
      },
      circles: _circles,
      onLongPress: _onLongPress,
      onCameraMoveStarted: _onUserGesture,
      onCameraIdle: _onMapCameraIdle,
      onTap: _onMapTap,
      mapToolbarEnabled: false,
      trafficEnabled: widget.mostrarTrafico,
    );
  }

  ll.LatLng _ll(LatLng p) => ll.LatLng(p.latitude, p.longitude);

  Color _colorMarcador(String id) {
    if (id == 'origen' ||
        id == 'pickup' ||
        id == 'trip_origen' ||
        id.contains('origen')) {
      return const Color(0xFF00B0FF);
    }
    if (id == 'destino' ||
        id == 'trip_destino' ||
        id.startsWith('destino') ||
        id.contains('destino')) {
      return const Color(0xFF00C853);
    }
    if (id.startsWith('trip_parada') || id.startsWith('parada')) {
      return Colors.deepOrangeAccent;
    }
    switch (id) {
      case 'taxista':
        return Colors.orangeAccent;
      case 'yo':
      case 'me':
        return Colors.lightBlueAccent;
      default:
        return id.startsWith('pool_')
            ? Colors.amberAccent
            : Colors.redAccent;
    }
  }

  bool _esPinViajeDestacado(String id) {
    return id == 'origen' ||
        id == 'destino' ||
        id == 'pickup' ||
        id == 'trip_origen' ||
        id == 'trip_destino' ||
        id.startsWith('trip_parada') ||
        id.startsWith('parada') ||
        id.startsWith('destino');
  }

  Widget _mapaOsmWeb() {
    final LatLng center = _lastLatLng ?? widget.origen ?? _fallback;

    fm.Marker pinOsm(Marker m) {
      final id = m.markerId.value;
      if (id.startsWith('pool_') && m.flat && RaiMapVehicleIcons.listo) {
        return fm.Marker(
          point: _ll(m.position),
          width: 58,
          height: 58,
          child: RaiMapVehicleIcons.imagenTaxista(
            bearing: m.rotation,
            vistaCliente: true,
            size: 54,
            ocupado: m.infoWindow.title == 'Ocupado',
          ),
        );
      }
      if ((id == 'yo' || id == 'taxista') &&
          RaiMapVehicleIcons.listo &&
          m.flat) {
        final double bearing = _webMarkerBearings[id] ?? m.rotation;
        return fm.Marker(
          point: _ll(m.position),
          width: 58,
          height: 58,
          child: RaiMapVehicleIcons.imagenTaxista(
            bearing: bearing,
            vistaCliente: id == 'taxista',
            size: 54,
            asignado: id == 'taxista',
          ),
        );
      }
      final destacado = _esPinViajeDestacado(id);
      final esDestino = id.contains('destino') || id.startsWith('destino');
      final esOrigen = id == 'origen' ||
          id == 'pickup' ||
          id == 'trip_origen' ||
          id.contains('origen');
      final size = destacado ? 56.0 : 42.0;
      return fm.Marker(
        point: _ll(m.position),
        width: size,
        height: size,
        child: Icon(
          esDestino
              ? Icons.flag
              : (esOrigen ? Icons.trip_origin : Icons.location_on),
          color: _colorMarcador(id),
          size: destacado ? 52 : 38,
          shadows: const [
            Shadow(color: Colors.black87, blurRadius: 8, offset: Offset(0, 1)),
            Shadow(color: Colors.white70, blurRadius: 2),
          ],
        ),
      );
    }

    final markers = <fm.Marker>[
      for (final m in _markers) pinOsm(m),
      if (widget.overlayMarkers != null)
        for (final m in widget.overlayMarkers!) pinOsm(m),
    ];

    final polylines = <fm.Polyline>[
      for (final pl in _polylines)
        if (pl.points.length >= 2)
          fm.Polyline(
            points: pl.points.map(_ll).toList(),
            color: pl.color,
            strokeWidth: pl.width.toDouble().clamp(10, 36),
          ),
      if (widget.overlayPolylines != null)
        for (final pl in widget.overlayPolylines!)
          if (pl.points.length >= 2)
            fm.Polyline(
              points: pl.points.map(_ll).toList(),
              color: pl.color.value == 0xFF49F18B
                  ? const Color(0xFF0A0A0A)
                  : pl.color,
              strokeWidth: pl.width.toDouble().clamp(14, 36),
            ),
      if (widget.polylinePreviewPoints != null &&
          widget.polylinePreviewPoints!.length >= 2)
        fm.Polyline(
          points: widget.polylinePreviewPoints!.map(_ll).toList(),
          color: const Color(0xFF0A0A0A),
          strokeWidth: widget.estiloCalleAnchaBlanca ? 18 : 16,
        ),
    ];

    return fm.FlutterMap(
      mapController: _fmCtrl,
      options: fm.MapOptions(
        initialCenter: _ll(center),
        initialZoom: 13,
        onMapReady: () {
          _mapReady = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _centrarEnPuntoImportante();
          });
        },
        onTap: (tap, p) {
          _onMapTap(LatLng(p.latitude, p.longitude));
        },
        onLongPress: (tap, p) {
          unawaited(_onLongPress(LatLng(p.latitude, p.longitude)));
        },
        onPositionChanged: (pos, hasGesture) {
          if (hasGesture) _onUserGesture();
        },
      ),
      children: [
        fm.TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.flygo.rd2',
        ),
        fm.PolylineLayer(polylines: polylines),
        fm.MarkerLayer(markers: markers),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: _mapaPlataforma(),
        ),

        // Banner si falta servicio/permisos (taxista en viaje usa GPS del doc, no del navegador).
        if (!widget.suprimirBannerUbicacionLocal &&
            !_usaUbicacionTaxistaPasiva &&
            (!_serviceOn || !_myLocEnabled))
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: const BoxDecoration(
                color: Color(0xFF1C1F23),
                borderRadius: BorderRadius.all(Radius.circular(10)),
                border:
                    Border.fromBorderSide(BorderSide(color: Color(0x5949F18B))),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                          !_serviceOn
                              ? Icons.location_off
                              : Icons.privacy_tip_outlined,
                          color: const Color(0xFF49F18B)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          !_serviceOn
                              ? 'Activa la ubicación del dispositivo'
                              : (kIsWeb
                                  ? 'Permití la ubicación en el navegador para ver tu punto en el mapa'
                                  : 'Da permiso de ubicación a la app'),
                          style: const TextStyle(
                              color: Colors.white, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  if (kIsWeb) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () =>
                            unawaited(_iniciarUbicacionWeb(pedirPermiso: true)),
                        child: const Text(
                          'Permitir',
                          style: TextStyle(
                            color: Color(0xFF49F18B),
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ] else if (widget.esTaxista) ...[
                    const SizedBox(height: 10),
                    RaiUbicacionActivarButton(
                      rol: RaiUbicacionRol.taxista,
                      mapStyle: true,
                      minimumSize: const Size(double.infinity, 46),
                    ),
                  ],
                ],
              ),
            ),
          ),

        // Botones flotantes: seguirme / limpiar destino
        Positioned(
          right: 16,
          bottom: 16,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FloatingActionButton(
                // null: el mapa puede estar en dos rutas a la vez durante una
                // transición (p. ej. al cancelar un viaje); un tag fijo chocaría.
                heroTag: null,
                backgroundColor: Colors.white,
                foregroundColor: Colors.black87,
                onPressed: centrarEnMiUbicacion,
                child: Icon(_following ? Icons.navigation : Icons.my_location),
              ),
              const SizedBox(height: 10),
              // Botón centrar en origen (solo para taxista)
              if (widget.esTaxista &&
                  widget.origen != null &&
                  widget.mostrarOrigen)
                FloatingActionButton(
                  heroTag: null,
                  mini: true,
                  backgroundColor: Colors.black87,
                  foregroundColor: Colors.white,
                  onPressed: centrarEnOrigen,
                  child: const Icon(Icons.location_on),
                ),
              const SizedBox(height: 10),
              // Botón centrar en destino
              if ((widget.destino != null && widget.mostrarDestino) ||
                  _destinoSeleccionado != null)
                FloatingActionButton(
                  heroTag: null,
                  mini: true,
                  backgroundColor: Colors.black87,
                  foregroundColor: Colors.white,
                  onPressed: centrarEnDestino,
                  child: const Icon(Icons.flag),
                ),
              const SizedBox(height: 10),
              if (_destinoSeleccionado != null)
                FloatingActionButton(
                  heroTag: null,
                  mini: true,
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                  onPressed: () {
                    setState(() {
                      _destinoSeleccionado = null;
                      _polylines.clear();
                      _actualizarMarcadores();
                    });
                  },
                  child: const Icon(Icons.clear),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
