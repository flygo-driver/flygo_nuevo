import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/servicios/viajes_en_cola_policy.dart';
import 'package:flygo_nuevo/servicios/viajes_en_cola_repo.dart';

void main() {
  const double destinoLat = 18.4861;
  const double destinoLng = -69.9312;
  const double radioKm = 5.0;

  const ViajeEnColaActivoContext viajeActivo = ViajeEnColaActivoContext(
    clienteEnRuta: true,
    destinoLat: destinoLat,
    destinoLng: destinoLng,
  );

  ViajeCandidatoCola candidatoAKm(double kmNorte) {
    final double latPick = destinoLat + (kmNorte / 111.0);
    final double km = ViajesEnColaRepo.distanciaKmEntre(
      latA: destinoLat,
      lonA: destinoLng,
      latB: latPick,
      lonB: destinoLng,
    );
    return ViajeCandidatoCola(
      viajeId: 'v_${kmNorte.toStringAsFixed(0)}km',
      pickupLat: latPick,
      pickupLng: destinoLng,
      distanciaKmDesdeDestino: km,
    );
  }

  group('ViajesEnColaPolicy.resolver', () {
    test('sin viaje activo → sinViajeActivo', () {
      final ViajesEnColaPolicyResult r = ViajesEnColaPolicy.resolver(
        viajeActivo: null,
        listaViajesDisponibles: <ViajeCandidatoCola>[candidatoAKm(3)],
        radioKm: radioKm,
      );
      expect(r.modo, ModoViajeEnCola.sinViajeActivo);
    });

    test('viaje activo sin cliente en ruta → sinViajeActivo', () {
      final ViajesEnColaPolicyResult r = ViajesEnColaPolicy.resolver(
        viajeActivo: const ViajeEnColaActivoContext(
          clienteEnRuta: false,
          destinoLat: destinoLat,
          destinoLng: destinoLng,
        ),
        listaViajesDisponibles: <ViajeCandidatoCola>[candidatoAKm(3)],
        radioKm: radioKm,
      );
      expect(r.modo, ModoViajeEnCola.sinViajeActivo);
    });

    test('viaje activo + 0 cercanos → viajeActivoSinCercanos', () {
      final ViajesEnColaPolicyResult r = ViajesEnColaPolicy.resolver(
        viajeActivo: viajeActivo,
        listaViajesDisponibles: <ViajeCandidatoCola>[candidatoAKm(8)],
        radioKm: radioKm,
      );
      expect(r.modo, ModoViajeEnCola.viajeActivoSinCercanos);
      expect(r.count, 0);
    });

    test('viaje activo + 2 cercanos → viajeActivoConCercanos', () {
      final ViajesEnColaPolicyResult r = ViajesEnColaPolicy.resolver(
        viajeActivo: viajeActivo,
        listaViajesDisponibles: <ViajeCandidatoCola>[
          candidatoAKm(3),
          candidatoAKm(4.5),
        ],
        radioKm: radioKm,
      );
      expect(r.modo, ModoViajeEnCola.viajeActivoConCercanos);
      expect(r.count, 2);
    });

    test('radio 5 km incluye 3 km y excluye 8 km', () {
      final ViajeCandidatoCola c3 = candidatoAKm(3);
      final ViajeCandidatoCola c8 = candidatoAKm(8);
      expect(c3.distanciaKmDesdeDestino, lessThanOrEqualTo(radioKm));
      expect(c8.distanciaKmDesdeDestino, greaterThan(radioKm));

      final ViajesEnColaPolicyResult r = ViajesEnColaPolicy.resolver(
        viajeActivo: viajeActivo,
        listaViajesDisponibles: <ViajeCandidatoCola>[c3, c8],
        radioKm: radioKm,
      );
      expect(r.modo, ModoViajeEnCola.viajeActivoConCercanos);
      expect(r.count, 1);
      expect(r.cercanos.first.viajeId, c3.viajeId);
    });
  });
}