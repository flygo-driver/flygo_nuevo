import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Bearing y posición del vehículo alineados a la ruta dibujada (estilo Uber).
abstract final class RaiPolylineBearing {
  RaiPolylineBearing._();

  /// GPS urbano puede estar a ~1 cuadra de la polyline Directions.
  static const double defaultSnapMaxMetros = 140;

  /// Proyecta el GPS sobre el tramo más cercano y devuelve bearing hacia adelante en la ruta.
  static RaiPolylineSnap? snapAlongRoute({
    required List<LatLng> polyline,
    required LatLng position,
    double maxDistMeters = defaultSnapMaxMetros,
  }) {
    if (polyline.length < 2) return null;

    double bestDist = double.infinity;
    int bestSeg = -1;
    double bestT = 0;

    for (int i = 0; i < polyline.length - 1; i++) {
      final LatLng a = polyline[i];
      final LatLng b = polyline[i + 1];
      final ({double dist, double t}) hit =
          _distanceAndTOnSegmentMeters(position, a, b);
      if (hit.dist < bestDist) {
        bestDist = hit.dist;
        bestSeg = i;
        bestT = hit.t;
      }
    }

    if (bestDist > maxDistMeters || bestSeg < 0) return null;

    final LatLng a = polyline[bestSeg];
    final LatLng b = polyline[bestSeg + 1];
    final LatLng projected = _lerpLatLng(a, b, bestT);

    double bearing;
    if (bestT > 0.82 && bestSeg + 2 < polyline.length) {
      final LatLng c = polyline[bestSeg + 2];
      bearing = Geolocator.bearingBetween(
        projected.latitude,
        projected.longitude,
        c.latitude,
        c.longitude,
      );
    } else {
      bearing = Geolocator.bearingBetween(
        projected.latitude,
        projected.longitude,
        b.latitude,
        b.longitude,
      );
      if (bestT < 0.05) {
        bearing = Geolocator.bearingBetween(
          a.latitude,
          a.longitude,
          b.latitude,
          b.longitude,
        );
      }
    }

    return RaiPolylineSnap(
      position: projected,
      bearing: _normalize(bearing),
    );
  }

  /// Bearing del tramo más cercano si [position] queda a ≤ [maxDistMeters] de la polyline.
  static double? snapBearing({
    required List<LatLng> polyline,
    required LatLng position,
    double maxDistMeters = defaultSnapMaxMetros,
  }) {
    return snapAlongRoute(
      polyline: polyline,
      position: position,
      maxDistMeters: maxDistMeters,
    )?.bearing;
  }

  static ({double dist, double t}) _distanceAndTOnSegmentMeters(
    LatLng p,
    LatLng a,
    LatLng b,
  ) {
    final double ax = a.longitude;
    final double ay = a.latitude;
    final double bx = b.longitude;
    final double by = b.latitude;
    final double px = p.longitude;
    final double py = p.latitude;

    final double dx = bx - ax;
    final double dy = by - ay;
    final double len2 = dx * dx + dy * dy;
    if (len2 < 1e-14) {
      return (
        dist: Geolocator.distanceBetween(py, px, ay, ax),
        t: 0,
      );
    }

    double t = ((px - ax) * dx + (py - ay) * dy) / len2;
    if (t < 0) {
      t = 0;
    } else if (t > 1) {
      t = 1;
    }

    final double qx = ax + t * dx;
    final double qy = ay + t * dy;
    return (
      dist: Geolocator.distanceBetween(py, px, qy, qx),
      t: t,
    );
  }

  static LatLng _lerpLatLng(LatLng a, LatLng b, double t) {
    return LatLng(
      a.latitude + (b.latitude - a.latitude) * t,
      a.longitude + (b.longitude - a.longitude) * t,
    );
  }

  static double _normalize(double deg) {
    var d = deg % 360;
    if (d < 0) d += 360;
    return d;
  }
}

/// Posición en la polyline + bearing hacia el siguiente vértice.
class RaiPolylineSnap {
  const RaiPolylineSnap({required this.position, required this.bearing});

  final LatLng position;
  final double bearing;
}