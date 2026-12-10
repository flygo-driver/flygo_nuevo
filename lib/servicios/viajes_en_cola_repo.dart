import 'package:geolocator/geolocator.dart';

import 'package:flygo_nuevo/servicios/viajes_en_cola_policy.dart';

/// Lectura + filtro geográfico para candidatos de cola (pool taxista).
abstract final class ViajesEnColaRepo {
  ViajesEnColaRepo._();

  static double distanciaKmEntre({
    required double latA,
    required double lonA,
    required double latB,
    required double lonB,
  }) {
    if (!latA.isFinite ||
        !lonA.isFinite ||
        !latB.isFinite ||
        !lonB.isFinite) {
      return double.infinity;
    }
    final double metros = Geolocator.distanceBetween(latA, lonA, latB, lonB);
    if (!metros.isFinite) return double.infinity;
    return metros / 1000.0;
  }

  static (double?, double?) pickupDesdeDoc(Map<String, dynamic> data) {
    final double? la = data['latCliente'] is num
        ? (data['latCliente'] as num).toDouble()
        : null;
    final double? lo = data['lonCliente'] is num
        ? (data['lonCliente'] as num).toDouble()
        : null;
    if (la == null || lo == null || !la.isFinite || !lo.isFinite) {
      return (null, null);
    }
    return (la, lo);
  }

  static ViajeCandidatoCola? candidatoDesdeDoc({
    required String viajeId,
    required Map<String, dynamic> data,
    required double destinoLat,
    required double destinoLng,
    String? excluirViajeId,
  }) {
    final String vid = viajeId.trim();
    if (vid.isEmpty) return null;
    if (excluirViajeId != null && excluirViajeId.trim() == vid) return null;

    final (double?, double?) pickup = pickupDesdeDoc(data);
    final double? la = pickup.$1;
    final double? lo = pickup.$2;
    if (la == null || lo == null) return null;

    final double km = distanciaKmEntre(
      latA: destinoLat,
      lonA: destinoLng,
      latB: la,
      lonB: lo,
    );
    if (!km.isFinite) return null;

    final dynamic precioRaw = data['precio'];
    final double precio = precioRaw is num
        ? precioRaw.toDouble()
        : (double.tryParse('${precioRaw ?? 0}') ?? 0.0);

    return ViajeCandidatoCola(
      viajeId: vid,
      pickupLat: la,
      pickupLng: lo,
      distanciaKmDesdeDestino: km,
      origen: (data['origen'] ?? '').toString(),
      destino: (data['destino'] ?? '').toString(),
      precio: precio,
    );
  }

  /// Distancia pickup→destino activo para cada doc del pool (sin filtrar radio).
  static List<ViajeCandidatoCola> mapDisponiblesConDistancia({
    required double destinoLat,
    required double destinoLng,
    required Iterable<MapEntry<String, Map<String, dynamic>>> docs,
    String? excluirViajeId,
  }) {
    final List<ViajeCandidatoCola> out = <ViajeCandidatoCola>[];
    for (final MapEntry<String, Map<String, dynamic>> e in docs) {
      final ViajeCandidatoCola? c = candidatoDesdeDoc(
        viajeId: e.key,
        data: e.value,
        destinoLat: destinoLat,
        destinoLng: destinoLng,
        excluirViajeId: excluirViajeId,
      );
      if (c != null) out.add(c);
    }
    return out;
  }

  /// Candidatos cuyo pickup está a ≤ [radioKm] del destino del viaje activo.
  static List<ViajeCandidatoCola> obtenerViajesCercanosAlDestino({
    required double destinoLat,
    required double destinoLng,
    required Iterable<MapEntry<String, Map<String, dynamic>>> docsPool,
    double radioKm = ViajesEnColaConfig.kRadioKmDefault,
    String? excluirViajeId,
  }) {
    final List<ViajeCandidatoCola> todos = mapDisponiblesConDistancia(
      destinoLat: destinoLat,
      destinoLng: destinoLng,
      docs: docsPool,
      excluirViajeId: excluirViajeId,
    );
    final double radio =
        radioKm <= 0 ? ViajesEnColaConfig.kRadioKmDefault : radioKm;
    return todos
        .where((ViajeCandidatoCola c) => c.distanciaKmDesdeDestino <= radio)
        .toList(growable: false);
  }
}