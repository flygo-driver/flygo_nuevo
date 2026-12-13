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

  ViajeCandidatoCola candidatoAKm(double kmNorte, {String? id}) {
    final double latPick = destinoLat + (kmNorte / 111.0);
    final double km = ViajesEnColaRepo.distanciaKmEntre(
      latA: destinoLat,
      lonA: destinoLng,
      latB: latPick,
      lonB: destinoLng,
    );
    return ViajeCandidatoCola(
      viajeId: id ?? 'v_${kmNorte.toStringAsFixed(0)}km',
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

    test('sin viaje activo ignora encolado (UI fuera de escucha)', () {
      final ViajesEnColaPolicyResult r = ViajesEnColaPolicy.resolver(
        viajeActivo: null,
        listaViajesDisponibles: <ViajeCandidatoCola>[],
        siguienteViajeIdEncolado: 'v_next',
        radioKm: radioKm,
      );
      expect(r.modo, ModoViajeEnCola.sinViajeActivo);
      expect(r.siguienteViajeIdEncolado, 'v_next');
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

    test('viaje activo + encolado → viajeActivoConSiguienteEncolado', () {
      final ViajesEnColaPolicyResult r = ViajesEnColaPolicy.resolver(
        viajeActivo: viajeActivo,
        listaViajesDisponibles: <ViajeCandidatoCola>[candidatoAKm(8)],
        siguienteViajeIdEncolado: '  v_siguiente  ',
        radioKm: radioKm,
      );
      expect(r.modo, ModoViajeEnCola.viajeActivoConSiguienteEncolado);
      expect(r.siguienteViajeIdEncolado, 'v_siguiente');
      expect(r.count, 0);
    });

    test('encolado + cercanos mantiene lista y prioriza modo encolado', () {
      final ViajeCandidatoCola c3 = candidatoAKm(3);
      final ViajesEnColaPolicyResult r = ViajesEnColaPolicy.resolver(
        viajeActivo: viajeActivo,
        listaViajesDisponibles: <ViajeCandidatoCola>[c3, candidatoAKm(4)],
        siguienteViajeIdEncolado: 'v_reservado',
        radioKm: radioKm,
      );
      expect(r.modo, ModoViajeEnCola.viajeActivoConSiguienteEncolado);
      expect(r.count, 2);
      expect(r.cercanos.first.viajeId, c3.viajeId);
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