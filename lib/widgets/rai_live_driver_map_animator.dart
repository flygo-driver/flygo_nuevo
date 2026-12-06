import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/scheduler.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:flygo_nuevo/servicios/distancia_service.dart';
import 'package:flygo_nuevo/servicios/drivers_location_nearby_config.dart';
import 'package:flygo_nuevo/utils/rai_live_marker_animator.dart';
import 'package:flygo_nuevo/utils/viaje_pool_taxista_gate.dart';
import 'package:flygo_nuevo/widgets/rai_map_vehicle_icons.dart';

/// Conductor en mapa en vivo (desde `drivers_location` o viaje).
class RaiLiveDriverPoint {
  const RaiLiveDriverPoint({
    required this.uid,
    required this.position,
    this.heading,
    this.online = true,
    this.viajeId,
    this.clienteId,
  });

  final String uid;
  final LatLng position;
  final double? heading;
  final bool online;
  final String? viajeId;
  final String? clienteId;

  bool esAsignadoA(String? clienteUid) {
    if (clienteUid == null || clienteUid.isEmpty) return false;
    if (clienteId != null && clienteId == clienteUid) return true;
    return false;
  }

  /// Conductor con viaje activo (demanda en curso — mapa rojo).
  bool get enViaje => viajeId != null && viajeId!.trim().isNotEmpty;
}

/// Interpola posición y [bearing] entre pings GPS (estilo Uber).
///
/// Usa [RaiLiveMarkerAnimator] por conductor; no actualiza el marcador de golpe.
class RaiLiveDriverMapAnimator {
  RaiLiveDriverMapAnimator({
    required TickerProvider vsync,
    this.duration = const Duration(milliseconds: 1200),
  }) : _vsync = vsync {
    _inner = RaiLiveMarkerAnimator(
      vsync: _vsync,
      duration: duration,
      onTick: _onInnerTick,
    );
  }

  final TickerProvider _vsync;
  final Duration duration;

  late final RaiLiveMarkerAnimator _inner;
  final Map<String, LatLng> _lastTargets = <String, LatLng>{};
  final Map<String, LatLng> _prevForBearing = <String, LatLng>{};

  VoidCallback? onFrame;

  Map<String, LatLng> get displayPositions {
    final Map<String, LatLng> out = <String, LatLng>{};
    for (final MapEntry<String, LatLng> e in _lastTargets.entries) {
      out[e.key] = _inner.position(e.key, e.value);
    }
    return Map<String, LatLng>.unmodifiable(out);
  }

  double bearingFor(String uid, {double fallback = 0}) =>
      _inner.bearing(uid, fallback: fallback);

  void syncTargets(
    Iterable<RaiLiveDriverPoint> drivers, {
    List<LatLng>? rutaPolyline,
  }) {
    final Map<String, LatLng> targets = <String, LatLng>{};
    final Map<String, double?> headings = <String, double?>{};
    final Set<String> activos = <String>{};

    for (final RaiLiveDriverPoint d in drivers) {
      activos.add(d.uid);
      targets[d.uid] = d.position;

      final LatLng? prev = _prevForBearing[d.uid];
      final double resolvedBearing = RaiMapVehicleIcons.resolverBearing(
        actual: d.position,
        anterior: prev,
        headingGps: _headingGpsValido(d.heading),
        rutaPolyline: rutaPolyline,
        fallback: _inner.bearing(d.uid, fallback: 0),
      );
      headings[d.uid] = resolvedBearing;
      _prevForBearing[d.uid] = d.position;
    }

    _lastTargets
      ..removeWhere((String k, _) => !activos.contains(k))
      ..addAll(targets);

    for (final String k in _prevForBearing.keys.toList()) {
      if (!activos.contains(k)) _prevForBearing.remove(k);
    }

    _inner.syncTargets(targets, headings: headings);
  }

  static double? _headingGpsValido(double? h) {
    if (h == null || !h.isFinite || h < 0) return null;
    return h;
  }

  void _onInnerTick() => onFrame?.call();

  void dispose() => _inner.dispose();
}

/// Parsea documentos `drivers_location` con filtro de frescura y disponibilidad.
List<RaiLiveDriverPoint> raiLiveDriversDesdeDocs(
  Iterable<DocumentSnapshot<Map<String, dynamic>>> docs, {
  Duration maxAge = DriversLocationNearbyConfig.maxAgeConductoresDisponibles,
  LatLng? centroKm,
  double? radioKm,
  String? uidCliente,
  /// Si se indica (p. ej. `motor`), solo conductores del mismo pool que el viaje.
  String? tipoServicioViaje,
}) {
  final DateTime ahora = DateTime.now();
  final DateTime limiteDisponibles = ahora.subtract(maxAge);
  final DateTime limiteAsignado = ahora.subtract(
    DriversLocationNearbyConfig.maxAgeConductorAsignado,
  );
  final List<RaiLiveDriverPoint> out = <RaiLiveDriverPoint>[];
  for (final DocumentSnapshot<Map<String, dynamic>> d in docs) {
    final Map<String, dynamic>? data = d.data();
    if (data == null) continue;
    if (!_conductorVisibleEnMapaCliente(data, uidCliente)) continue;
    if (!_conductorCoincideTipoViaje(data, uidCliente, tipoServicioViaje)) {
      continue;
    }

    final dynamic rawLoc = data['location'];
    if (rawLoc is! GeoPoint) continue;
    final double lat = rawLoc.latitude;
    final double lon = rawLoc.longitude;
    if (!lat.isFinite || !lon.isFinite) continue;

    final bool asignadoAlCliente = _conductorAsignadoAlCliente(data, uidCliente);
    final dynamic rawUp = data['updatedAt'];
    DateTime? updated;
    if (rawUp is Timestamp) updated = rawUp.toDate();
    final DateTime limite =
        asignadoAlCliente ? limiteAsignado : limiteDisponibles;
    if (updated != null && updated.isBefore(limite)) continue;

    if (centroKm != null && radioKm != null) {
      final double km = DistanciaService.calcularDistancia(
        centroKm.latitude,
        centroKm.longitude,
        lat,
        lon,
      );
      if (km > radioKm) continue;
    }

    final double? headingGps = (data['heading'] is num)
        ? (data['heading'] as num).toDouble()
        : null;

    out.add(
      RaiLiveDriverPoint(
        uid: d.id,
        position: LatLng(lat, lon),
        heading: headingGps,
        online: data['online'] != false,
        viajeId: data['viajeId']?.toString(),
        clienteId: data['clienteId']?.toString(),
      ),
    );
  }
  return out;
}

bool _conductorAsignadoAlCliente(
  Map<String, dynamic> data,
  String? uidCliente,
) {
  if (uidCliente == null || uidCliente.isEmpty) return false;
  final String cid = (data['clienteId'] ?? '').toString().trim();
  return cid.isNotEmpty && cid == uidCliente;
}

bool _conductorVisibleEnMapaCliente(
  Map<String, dynamic> data,
  String? uidCliente,
) {
  if (data['tracking'] != true) return false;

  if (_conductorAsignadoAlCliente(data, uidCliente)) return true;

  final String viajeId = (data['viajeId'] ?? '').toString().trim();
  if (viajeId.isNotEmpty) return false;

  return data['disponible'] == true && data['online'] == true;
}

/// Misma regla que el pool taxista: motor ↔ motor; taxi ↔ no motor.
bool _conductorCoincideTipoViaje(
  Map<String, dynamic> data,
  String? uidCliente,
  String? tipoServicioViaje,
) {
  if (tipoServicioViaje == null || tipoServicioViaje.trim().isEmpty) {
    return true;
  }
  if (_conductorAsignadoAlCliente(data, uidCliente)) return true;

  final String poolModoViaje =
      tipoServicioViaje.trim().toLowerCase() == TaxistaPoolModoConductor.motor
          ? TaxistaPoolModoConductor.motor
          : TaxistaPoolModoConductor.vehiculo;
  return ViajePoolTaxistaGate.viajeCoincideModoConductor(
    <String, dynamic>{'tipoServicio': _tipoServicioConductorEnMapa(data)},
    poolModoViaje,
  );
}

String _tipoServicioConductorEnMapa(Map<String, dynamic> data) {
  final String raw = (data['tipoServicio'] ?? '').toString().trim().toLowerCase();
  if (raw == TaxistaPoolModoConductor.motor) {
    return TaxistaPoolModoConductor.motor;
  }
  return 'normal';
}