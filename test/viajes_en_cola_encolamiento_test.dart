import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/servicios/viajes_en_cola_policy.dart';
import 'package:flygo_nuevo/servicios/viajes_en_cola_repo.dart';

/// Simula el cerebro de cola (sin Firebase): activo en ruta → encolar → finalizar → mapa libre.
void main() {
  const double destinoLat = 18.4861;
  const double destinoLng = -69.9312;
  const String viajeActivoId = 'viaje_actual';
  const String viajeCandidatoId = 'viaje_candidato';
  const String viajeEncoladoId = 'viaje_encolado';

  const ViajeEnColaActivoContext ctxEnRuta = ViajeEnColaActivoContext(
    clienteEnRuta: true,
    destinoLat: destinoLat,
    destinoLng: destinoLng,
  );

  ViajeCandidatoCola candidatoCerca() {
    const double latPick = destinoLat + (2.0 / 111.0);
    final double km = ViajesEnColaRepo.distanciaKmEntre(
      latA: destinoLat,
      lonA: destinoLng,
      latB: latPick,
      lonB: destinoLng,
    );
    return ViajeCandidatoCola(
      viajeId: viajeCandidatoId,
      pickupLat: latPick,
      pickupLng: destinoLng,
      distanciaKmDesdeDestino: km,
      destino: 'Zona Colonial',
    );
  }

  group('flujo encolamiento Fase B (policy)', () {
    test('viaje activo en ruta + candidato cercano → banner con lista', () {
      final ViajeCandidatoCola cand = candidatoCerca();
      final ViajesEnColaPolicyResult r = ViajesEnColaPolicy.resolver(
        viajeActivo: ctxEnRuta,
        listaViajesDisponibles: <ViajeCandidatoCola>[cand],
        siguienteViajeIdEncolado: null,
      );
      expect(r.modo, ModoViajeEnCola.viajeActivoConCercanos);
      expect(r.cercanos.single.viajeId, viajeCandidatoId);
      expect(cand.distanciaKmDesdeDestino, lessThan(5.0));
    });

    test('tras reservar siguiente → modo encolado con mismo id', () {
      final ViajesEnColaPolicyResult r = ViajesEnColaPolicy.resolver(
        viajeActivo: ctxEnRuta,
        listaViajesDisponibles: <ViajeCandidatoCola>[candidatoCerca()],
        siguienteViajeIdEncolado: viajeEncoladoId,
      );
      expect(r.modo, ModoViajeEnCola.viajeActivoConSiguienteEncolado);
      expect(r.siguienteViajeIdEncolado, viajeEncoladoId);
    });

    test('taxista finaliza viaje actual → policy sin viaje activo (mapa / pool)', () {
      final ViajesEnColaPolicyResult r = ViajesEnColaPolicy.resolver(
        viajeActivo: null,
        listaViajesDisponibles: <ViajeCandidatoCola>[],
        siguienteViajeIdEncolado: viajeEncoladoId,
      );
      expect(r.modo, ModoViajeEnCola.sinViajeActivo);
      expect(r.siguienteViajeIdEncolado, viajeEncoladoId);
    });

    test('promoción: nuevo viaje activo ya no usa modo cola hasta volver a en ruta', () {
      final ViajesEnColaPolicyResult mapa = ViajesEnColaPolicy.resolver(
        viajeActivo: const ViajeEnColaActivoContext(
          clienteEnRuta: false,
          destinoLat: destinoLat,
          destinoLng: destinoLng,
        ),
        listaViajesDisponibles: <ViajeCandidatoCola>[],
        siguienteViajeIdEncolado: viajeActivoId,
      );
      expect(mapa.modo, ModoViajeEnCola.sinViajeActivo);

      final ViajesEnColaPolicyResult enCurso = ViajesEnColaPolicy.resolver(
        viajeActivo: ctxEnRuta,
        listaViajesDisponibles: <ViajeCandidatoCola>[],
        siguienteViajeIdEncolado: null,
      );
      expect(enCurso.modo, ModoViajeEnCola.viajeActivoSinCercanos);
    });
  });
}