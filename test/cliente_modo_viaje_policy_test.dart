import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/servicios/cliente_modo_viaje_policy.dart';
import 'package:flygo_nuevo/utils/trip_publish_windows.dart';

void main() {
  group('ClienteModoViajePolicy — tabla Fase A', () {
    test('espejo Bola negociación abierta → homeLibre (sin overlay taxi)', () {
      expect(
        ClienteModoViajePolicy.resolver(
          viajeDoc: <String, dynamic>{
            'esAhora': true,
            'activo': true,
            'estado': 'pendiente',
            'bolaPuebloId': 'bola1',
            'bolaNegociacionAbierta': true,
            'uidCliente': 'uid_b',
          },
          uidCliente: 'uid_b',
          intencion: ClienteModoViajeIntencion.streamOverlay,
        ),
        ClienteModoPantalla.homeLibre,
      );
    });

    test('sin viaje → homeLibre', () {
      expect(
        ClienteModoViajePolicy.resolver(),
        ClienteModoPantalla.homeLibre,
      );
      expect(
        ClienteModoViajePolicy.resolver(viajeDoc: <String, dynamic>{}),
        ClienteModoPantalla.homeLibre,
      );
    });

    test('programado +2 días → reservaEspera', () {
      final DateTime now = DateTime.now().toUtc();
      final DateTime pickup = now.add(const Duration(days: 2));
      final DateTime publishAt =
          TripPublishWindows.poolOpensAtForScheduledPickup(pickup, now);
      final Map<String, dynamic> doc = <String, dynamic>{
        'programado': true,
        'esAhora': false,
        'activo': false,
        'estado': 'pendiente',
        'uidCliente': 'uid_reserva',
        'fechaHora': Timestamp.fromDate(pickup),
        'publishAt': Timestamp.fromDate(publishAt),
        'acceptAfter': Timestamp.fromDate(publishAt),
      };
      expect(
        ClienteModoViajePolicy.resolver(
          viajeDoc: doc,
          uidCliente: 'uid_reserva',
        ),
        ClienteModoPantalla.reservaEspera,
      );
    });

    test('programado +30 min → operativoEnCurso', () {
      final DateTime now = DateTime.now().toUtc();
      final DateTime pickup = now.add(const Duration(minutes: 30));
      final Map<String, dynamic> doc = <String, dynamic>{
        'programado': true,
        'esAhora': false,
        'activo': true,
        'estado': 'pendiente',
        'uidCliente': 'uid_casi',
        'fechaHora': Timestamp.fromDate(pickup),
        'publishAt': Timestamp.fromDate(now),
        'acceptAfter': Timestamp.fromDate(now),
      };
      expect(
        ClienteModoViajePolicy.resolver(
          viajeDoc: doc,
          uidCliente: 'uid_casi',
        ),
        ClienteModoPantalla.operativoEnCurso,
      );
    });

    test('tab Ahora (intención) → operativoEnCurso', () {
      expect(
        ClienteModoViajePolicy.resolver(
          intencion: ClienteModoViajeIntencion.confirmarTabAhora,
        ),
        ClienteModoPantalla.operativoEnCurso,
      );
    });

    test('doc esAhora → operativoEnCurso', () {
      final Map<String, dynamic> doc = <String, dynamic>{
        'programado': false,
        'esAhora': true,
        'activo': true,
        'estado': 'pendiente',
        'uidCliente': 'uid_ahora',
      };
      expect(
        ClienteModoViajePolicy.resolver(
          viajeDoc: doc,
          uidCliente: 'uid_ahora',
        ),
        ClienteModoPantalla.operativoEnCurso,
      );
    });

    test('turismo esperando chofer → turismoEspera', () {
      final Map<String, dynamic> doc = <String, dynamic>{
        'tipoServicio': 'turismo',
        'estado': 'pendiente',
        'programado': false,
        'esAhora': true,
      };
      expect(
        ClienteModoViajePolicy.resolver(viajeDoc: doc),
        ClienteModoPantalla.turismoEspera,
      );
    });

    test('postViajeEnHome → postViaje', () {
      expect(
        ClienteModoViajePolicy.resolver(postViajeEnHome: true),
        ClienteModoPantalla.postViaje,
      );
    });

    test('reserva en pool sin taxista → operativoEnCurso (Fase D)', () {
      final DateTime now = DateTime.now().toUtc();
      final DateTime pickup = now.add(const Duration(minutes: 25));
      final Map<String, dynamic> doc = <String, dynamic>{
        'programado': true,
        'esAhora': false,
        'activo': true,
        'estado': 'pendiente',
        'uidCliente': 'uid_pool',
        'fechaHora': Timestamp.fromDate(pickup),
        'publishAt': Timestamp.fromDate(now.subtract(const Duration(minutes: 1))),
        'acceptAfter': Timestamp.fromDate(now.subtract(const Duration(minutes: 1))),
      };
      expect(
        ClienteModoViajePolicy.resolver(viajeDoc: doc, uidCliente: 'uid_pool'),
        ClienteModoPantalla.operativoEnCurso,
      );
      expect(
        ClienteModoViajePolicy.debeMostrarOverlayOperativo(
          viajeDoc: doc,
          uidCliente: 'uid_pool',
        ),
        isTrue,
      );
    });

    test('conductor asignado en reserva → operativoEnCurso', () {
      final DateTime now = DateTime.now().toUtc();
      final DateTime pickup = now.add(const Duration(days: 1));
      final Map<String, dynamic> doc = <String, dynamic>{
        'programado': true,
        'esAhora': false,
        'activo': false,
        'estado': 'aceptado',
        'uidCliente': 'uid_c',
        'uidTaxista': 'uid_t',
        'fechaHora': Timestamp.fromDate(pickup),
      };
      expect(
        ClienteModoViajePolicy.resolver(viajeDoc: doc, uidCliente: 'uid_c'),
        ClienteModoPantalla.operativoEnCurso,
      );
    });
  });
}