import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/servicios/active_trip_service.dart';
import 'package:flygo_nuevo/servicios/cliente_entrada_viaje_curso_coordinator.dart';
import 'package:flygo_nuevo/widgets/cliente/cliente_rnc_credito_fiscal_field.dart';
import 'package:flygo_nuevo/utils/trip_publish_windows.dart';
import 'package:flygo_nuevo/utils/viaje_pool_taxista_gate.dart';

void main() {
  tearDown(ActiveTripService.reiniciarEstadoCreacionViajePruebas);

  group('ZONA CRÍTICA — creación viaje → sin rebote al home', () {
    test('Home → confirmar: creando viaje anula supresión de overlay', () {
      // Simula tab con ProgramarViaje (flujo solicitud activo).
      ActiveTripService.entrarClienteFlujoSolicitudViaje();
      expect(ActiveTripService.clienteSuprimirOverlayViajeActivo, isTrue);

      // Usuario toca Confirmar (antes de que el stream vea viajeActivoId).
      ActiveTripService.marcarClienteCreandoViaje();
      expect(ActiveTripService.clienteCreandoViaje, isTrue);

      // Regla del shell: no tratar como «solo home» mientras crea.
      final bool suprimirEfectivo =
          ActiveTripService.clienteSuprimirOverlayViajeActivo &&
              !ActiveTripService.clienteCreandoViaje &&
              !ActiveTripService.clienteBlindajeEntradaViajeEnCurso &&
              !ActiveTripService.debeMantenerOverlayViajeEnShell &&
              !ActiveTripService.retomarClienteEnCurso &&
              ActiveTripService.viajeOperativoClienteConocido.trim().isEmpty;
      expect(suprimirEfectivo, isFalse);

      // Mock Firestore listo: sembrar como tras crearViajePendiente.
      const String viajeId = 'viaje_mock_confirmar_01';
      ActiveTripService.sembrarEntradaViajeCursoTrasConfirmarPruebas(viajeId);

      expect(ActiveTripService.viajeOperativoClienteConocido, viajeId);
      expect(ActiveTripService.debeMantenerOverlayViajeEnShell, isTrue);
      expect(
        ActiveTripService.clienteShellMantenerEntradaViajePeseAStreamInactivo(),
        isTrue,
        reason: 'Stream aún false no debe expulsar a Home',
      );

      ActiveTripService.desmarcarClienteCreandoViaje();
      // Tras sembrar: aunque ProgramarViaje siga en pila, no suprimir overlay.
      final bool suprimirTrasSembrar =
          ActiveTripService.clienteSuprimirOverlayViajeActivo &&
              !ActiveTripService.clienteCreandoViaje &&
              !ActiveTripService.clienteBlindajeEntradaViajeEnCurso &&
              !ActiveTripService.debeMantenerOverlayViajeEnShell &&
              !ActiveTripService.retomarClienteEnCurso &&
              ActiveTripService.viajeOperativoClienteConocido.trim().isEmpty;
      expect(suprimirTrasSembrar, isFalse);
      expect(
        ActiveTripService.clienteShellMantenerEntradaViajePeseAStreamInactivo(),
        isTrue,
        reason: 'Blindaje post-sembrado mantiene ViajeEnCurso',
      );
      expect(
        ActiveTripService.clienteDebeOmitirSnackViajeActivoDuplicado(),
        isTrue,
        reason: 'No snack «ya tienes viaje» encima del overlay recién abierto',
      );
    });

    test('stream inactivo sin banderas no fuerza overlay', () {
      expect(
        ActiveTripService.clienteShellMantenerEntradaViajePeseAStreamInactivo(),
        isFalse,
      );
    });

    test(
      'viaje conocido en sesión impide nuevo pedido (sin saltar check por snack)',
      () async {
        const String viajeId = 'viaje_mock_duplicado_02';
        ActiveTripService.sembrarEntradaViajeCursoTrasConfirmarPruebas(viajeId);
        expect(
          ActiveTripService.clienteDebeOmitirSnackViajeActivoDuplicado(),
          isTrue,
        );
        final bool bloquea =
            await ActiveTripService.clienteViajeActivoImpideNuevoPedido(
          'uid_mock_cliente',
          nuevoEsAhora: true,
        );
        expect(
          bloquea,
          isTrue,
          reason:
              'Con overlay armado no se debe permitir cotizar/confirmar otro viaje',
        );
      },
    );

    test('coordinador: rama blindada igual que ProgramarViaje v1.0.19', () {
      expect(
        ClienteEntradaViajeCursoCoordinator.debeSembrarTrasCrear(
          viajeOverlayInmediato: false,
          viajeInmediato: true,
        ),
        isTrue,
      );
      expect(
        ClienteEntradaViajeCursoCoordinator.debeAbrirOverlayTrasCrear(
          viajeOverlayInmediato: false,
          viajeInmediato: true,
        ),
        isTrue,
        reason: 'Programar + recogida ≤45 min → mismo overlay que histórico',
      );
      expect(
        ClienteEntradaViajeCursoCoordinator.debeAbrirOverlayTrasCrear(
          viajeOverlayInmediato: true,
        ),
        isTrue,
        reason: 'Tab Ahora (modoAhora || inmediato)',
      );
      expect(
        ClienteEntradaViajeCursoCoordinator.debeAbrirOverlayTrasCrear(
          viajeOverlayInmediato: false,
          viajeInmediato: false,
        ),
        isFalse,
        reason: 'Programado lejano → confirmación, no overlay',
      );
      expect(
        ClienteEntradaViajeCursoCoordinator.debeSembrarTrasCrear(
          viajeOverlayInmediato: false,
          viajeInmediato: false,
        ),
        isFalse,
        reason: 'Programado lejano no debe sembrar blindaje de entrada',
      );
    });

    test('programado lejano libera blindaje erróneo — no mantiene overlay', () {
      const String viajeId = 'viaje_mock_programado_lejano';
      final DateTime now = DateTime.now().toUtc();
      final DateTime pickup = now.add(const Duration(days: 1));
      final DateTime publishAt =
          TripPublishWindows.poolOpensAtForScheduledPickup(pickup, now);
      final Map<String, dynamic> docHint = <String, dynamic>{
        'programado': true,
        'esAhora': false,
        'activo': false,
        'estado': 'pendiente',
        'fechaHora': Timestamp.fromDate(pickup),
        'publishAt': Timestamp.fromDate(publishAt),
        'acceptAfter': Timestamp.fromDate(publishAt),
      };
      expect(ViajePoolTaxistaGate.esReservaProgramadaLejana(docHint), isTrue);

      ActiveTripService.sembrarEntradaViajeCursoTrasConfirmarPruebas(viajeId);
      expect(ActiveTripService.clienteBlindajeEntradaViajeEnCurso, isTrue);

      ActiveTripService.liberarReservaProgramadaLejanaEnHome(
        viajeId: viajeId,
        docHint: docHint,
      );
      expect(ActiveTripService.clienteBlindajeEntradaViajeEnCurso, isFalse);
      expect(ActiveTripService.viajeOperativoClienteConocido, isEmpty);
      expect(ActiveTripService.debeMantenerOverlayViajeEnShell, isFalse);
    });

    test('blindaje impide cancelar overlay aunque bootstrap use forzar', () {
      const String viajeId = 'viaje_mock_blindaje_overlay';
      ActiveTripService.sembrarEntradaViajeCursoTrasConfirmarPruebas(viajeId);
      expect(ActiveTripService.clienteBlindajeEntradaViajeEnCurso, isTrue);
      expect(ActiveTripService.debeMantenerOverlayViajeEnShell, isTrue);
      ActiveTripService.cancelarMantenimientoOverlayViaje(forzar: true);
      expect(ActiveTripService.debeMantenerOverlayViajeEnShell, isTrue);
      expect(ActiveTripService.viajeOperativoClienteConocido, viajeId);
    });

    test('RNC inválido en checkout no bloquea camino de confirmación', () {
      expect(
        ClienteRncCreditoFiscalField.paraCrearViajeSinBloquear('12345'),
        isNull,
        reason: 'Formato malo → null, confirmar sigue',
      );
      expect(
        ClienteRncCreditoFiscalField.paraCrearViajeSinBloquear(''),
        isNull,
      );
      expect(
        ClienteRncCreditoFiscalField.paraCrearViajeSinBloquear('123456789'),
        '123456789',
      );
    });
  });
}