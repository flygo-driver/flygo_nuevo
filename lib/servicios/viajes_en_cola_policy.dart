import 'package:flutter/foundation.dart';

/// Política de UI «viajes en cola» (cercanos al destino del viaje activo).
abstract final class ViajesEnColaConfig {
  ViajesEnColaConfig._();

  /// Fase A: solo lectura. Fase B: false → banner con encolar + overlay naranja.
  static const bool kViajesEnColaFaseASoloLectura = false;

  static const double kRadioKmDefault = 5.0;
}

enum ModoViajeEnCola {
  sinViajeActivo,
  viajeActivoSinCercanos,
  viajeActivoConCercanos,
  viajeActivoConSiguienteEncolado,
}

/// Contexto del viaje que lleva el taxista (cliente a bordo / en ruta).
class ViajeEnColaActivoContext {
  const ViajeEnColaActivoContext({
    required this.clienteEnRuta,
    this.destinoLat,
    this.destinoLng,
  });

  /// `true` solo cuando el estado normalizado es [EstadosViaje.enCurso].
  final bool clienteEnRuta;
  final double? destinoLat;
  final double? destinoLng;

  bool get destinoValido {
    final double la = destinoLat ?? double.nan;
    final double lo = destinoLng ?? double.nan;
    return la.isFinite && lo.isFinite && la.abs() <= 90 && lo.abs() <= 180;
  }
}

class ViajeCandidatoCola {
  const ViajeCandidatoCola({
    required this.viajeId,
    required this.pickupLat,
    required this.pickupLng,
    required this.distanciaKmDesdeDestino,
    this.origen = '',
    this.destino = '',
    this.precio = 0,
  });

  final String viajeId;
  final double pickupLat;
  final double pickupLng;
  final double distanciaKmDesdeDestino;
  final String origen;
  final String destino;
  final double precio;
}

class ViajesEnColaPolicyResult {
  const ViajesEnColaPolicyResult({
    required this.modo,
    required this.cercanos,
    this.siguienteViajeIdEncolado = '',
  });

  final ModoViajeEnCola modo;
  final List<ViajeCandidatoCola> cercanos;

  /// ID del viaje reservado como siguiente (`usuarios.siguienteViajeId`), si aplica.
  final String siguienteViajeIdEncolado;

  int get count => cercanos.length;
}

/// Estado expuesto al banner sin acoplar al layer de viajes cercanos.
abstract interface class ViajesEnColaUiHost implements Listenable {
  ModoViajeEnCola get modoViajesEnCola;
  int get viajesEnColaCount;
  List<ViajeCandidatoCola> get viajesEnColaCercanos;
  String? get viajeSiguienteEncoladoId;
  String get viajeSiguienteEncoladoDestino;
}

abstract final class ViajesEnColaPolicy {
  ViajesEnColaPolicy._();

  static bool _dentroDelRadio(double distanciaKm, double radioKm) {
    if (!distanciaKm.isFinite || !radioKm.isFinite || radioKm <= 0) {
      return false;
    }
    return distanciaKm <= radioKm;
  }

  static ViajesEnColaPolicyResult resolver({
    ViajeEnColaActivoContext? viajeActivo,
    required List<ViajeCandidatoCola> listaViajesDisponibles,
    String? siguienteViajeIdEncolado,
    double radioKm = ViajesEnColaConfig.kRadioKmDefault,
  }) {
    if (viajeActivo == null ||
        !viajeActivo.clienteEnRuta ||
        !viajeActivo.destinoValido) {
      return ViajesEnColaPolicyResult(
        modo: ModoViajeEnCola.sinViajeActivo,
        cercanos: const <ViajeCandidatoCola>[],
        siguienteViajeIdEncolado:
            (siguienteViajeIdEncolado ?? '').trim(),
      );
    }

    final List<ViajeCandidatoCola> dentro = <ViajeCandidatoCola>[];
    for (final ViajeCandidatoCola c in listaViajesDisponibles) {
      if (_dentroDelRadio(c.distanciaKmDesdeDestino, radioKm)) {
        dentro.add(c);
      }
    }

    dentro.sort(
      (ViajeCandidatoCola a, ViajeCandidatoCola b) =>
          a.distanciaKmDesdeDestino.compareTo(b.distanciaKmDesdeDestino),
    );

    final String encolado = (siguienteViajeIdEncolado ?? '').trim();
    if (encolado.isNotEmpty) {
      return ViajesEnColaPolicyResult(
        modo: ModoViajeEnCola.viajeActivoConSiguienteEncolado,
        cercanos: dentro,
        siguienteViajeIdEncolado: encolado,
      );
    }

    if (dentro.isEmpty) {
      return const ViajesEnColaPolicyResult(
        modo: ModoViajeEnCola.viajeActivoSinCercanos,
        cercanos: <ViajeCandidatoCola>[],
      );
    }

    return ViajesEnColaPolicyResult(
      modo: ModoViajeEnCola.viajeActivoConCercanos,
      cercanos: dentro,
    );
  }
}