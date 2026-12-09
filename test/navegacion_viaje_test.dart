import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/servicios/active_trip_service.dart';
import 'package:flygo_nuevo/servicios/cliente_entrada_viaje_curso_coordinator.dart';
import 'package:flygo_nuevo/servicios/cliente_modo_viaje_policy.dart';
import 'package:flygo_nuevo/servicios/cliente_viaje_activo_gate.dart';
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
        salidaReservaExplicita: true,
      );
      expect(ActiveTripService.clienteBlindajeEntradaViajeEnCurso, isFalse);
      expect(ActiveTripService.viajeOperativoClienteConocido, isEmpty);
      expect(ActiveTripService.debeMantenerOverlayViajeEnShell, isFalse);
      expect(ActiveTripService.retomarClienteEnCurso, isFalse);
      expect(ActiveTripService.suprimeOverlayReservaLejanaEnHome, isTrue);
    });

    test('reserva programada no bloquea pedir viaje al instante', () {
      final DateTime now = DateTime.now();
      final DateTime pickup = now.add(const Duration(days: 2));
      final DateTime publishAt =
          TripPublishWindows.poolOpensAtForScheduledPickup(pickup, now);
      const String uid = 'uid_mock_reserva_paralela';
      final Map<String, dynamic> reservaLejana = <String, dynamic>{
        'programado': true,
        'esAhora': false,
        'activo': false,
        'estado': 'pendiente',
        'fechaHora': Timestamp.fromDate(pickup),
        'publishAt': Timestamp.fromDate(publishAt),
        'acceptAfter': Timestamp.fromDate(publishAt),
        'uidCliente': uid,
      };
      expect(
        ViajePoolTaxistaGate.clienteViajeExistenteBloqueaNuevoPedido(
          reservaLejana,
          uid,
          nuevoEsAhora: true,
        ),
        isFalse,
      );
      expect(
        ViajePoolTaxistaGate.clienteViajeExistenteBloqueaNuevoPedido(
          reservaLejana,
          uid,
          nuevoEsAhora: false,
        ),
        isTrue,
        reason: 'Segunda reserva futura sí compite con otra programada',
      );

      final Map<String, dynamic> reservaPoolAbierto = <String, dynamic>{
        'programado': true,
        'esAhora': false,
        'activo': true,
        'estado': 'pendiente',
        'fechaHora': Timestamp.fromDate(now.add(const Duration(hours: 3))),
        'publishAt': Timestamp.fromDate(now.subtract(const Duration(minutes: 5))),
        'acceptAfter': Timestamp.fromDate(now.subtract(const Duration(minutes: 5))),
        'uidCliente': uid,
      };
      expect(
        ViajePoolTaxistaGate.clienteViajeExistenteBloqueaNuevoPedido(
          reservaPoolAbierto,
          uid,
          nuevoEsAhora: true,
        ),
        isFalse,
        reason: 'Reserva sin conductor: permite taxi ahora en paralelo',
      );

      final Map<String, dynamic> reservaBuscando = <String, dynamic>{
        'programado': true,
        'esAhora': false,
        'activo': true,
        'estado': 'buscando',
        'uidCliente': uid,
      };
      expect(
        ViajePoolTaxistaGate.clienteViajeExistenteBloqueaNuevoPedido(
          reservaBuscando,
          uid,
          nuevoEsAhora: true,
        ),
        isFalse,
        reason: 'Reserva en buscando sin taxista no bloquea Ahora',
      );
    });

    test('creando reserva programada no fuerza overlay en shell', () {
      ActiveTripService.marcarClienteCreandoReservaProgramada();
      ActiveTripService.marcarClienteCreandoViaje();
      expect(ActiveTripService.clienteCreandoViaje, isTrue);
      expect(ActiveTripService.clienteCreandoReservaProgramada, isTrue);
      expect(
        ActiveTripService.clienteShellMantenerEntradaViajePeseAStreamInactivo(),
        isFalse,
        reason: 'Reserva futura → confirmación, no mapa en curso',
      );
      final bool overlayForzadoPorCreando =
          ActiveTripService.clienteCreandoViaje &&
              !ActiveTripService.clienteCreandoReservaProgramada;
      expect(overlayForzadoPorCreando, isFalse);
      ActiveTripService.desmarcarClienteCreandoReservaProgramada();
      ActiveTripService.desmarcarClienteCreandoViaje();
    });

    test('programado +2 días nunca sembra entrada a viaje en curso', () {
      final DateTime now = DateTime.now().toUtc();
      final DateTime pickup = now.add(const Duration(days: 2));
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
      expect(
        ViajePoolTaxistaGate.clienteDocIndicaConfirmacionReservaNoOverlay(
          docHint,
        ),
        isTrue,
      );
      ActiveTripService.clientePrepararEntradaViajeEnCursoTrasConfirmar(
        'viaje_mock_programado_2d',
        docHint: docHint,
      );
      expect(ActiveTripService.debeMantenerOverlayViajeEnShell, isFalse);
      expect(ActiveTripService.viajeOperativoClienteConocido, isEmpty);
      expect(ActiveTripService.suprimeOverlayReservaLejanaEnHome, isTrue);
    });

    test('supresión de reserva no bloquea overlay tras confirmar Ahora', () {
      const String reservaId = 'viaje_mock_reserva_overlay_sup';
      const String viajeAhoraId = 'viaje_mock_instante_post_reserva';
      ActiveTripService.liberarReservaProgramadaLejanaEnHome(
        viajeId: reservaId,
        docHint: <String, dynamic>{
          'programado': true,
          'esAhora': false,
          'estado': 'pendiente',
        },
        salidaReservaExplicita: true,
      );
      expect(ActiveTripService.suprimeOverlayReservaLejanaEnHome, isTrue);
      ActiveTripService.cancelarSupresionOverlayReservaLejanaEnHome(viajeAhoraId);
      expect(ActiveTripService.suprimeOverlayReservaLejanaEnHome, isFalse);
      ActiveTripService.sembrarEntradaViajeCursoTrasConfirmarPruebas(viajeAhoraId);
      expect(ActiveTripService.debeMantenerOverlayViajeEnShell, isTrue);
      expect(ActiveTripService.clienteBlindajeEntradaViajeEnCurso, isTrue);
    });

    test('reserva lejana no cuenta como seguimiento operativo', () {
      final DateTime now = DateTime.now();
      final DateTime pickup = now.add(const Duration(days: 2));
      final DateTime publishAt =
          TripPublishWindows.poolOpensAtForScheduledPickup(pickup, now);
      final Map<String, dynamic> doc = <String, dynamic>{
        'programado': true,
        'esAhora': false,
        'activo': false,
        'estado': 'pendiente',
        'fechaHora': Timestamp.fromDate(pickup),
        'publishAt': Timestamp.fromDate(publishAt),
        'acceptAfter': Timestamp.fromDate(publishAt),
        'uidCliente': 'uid_mock',
      };
      expect(
        ActiveTripService.viajeDocCuentaComoSeguimientoParaUsuario(
          doc,
          'uid_mock',
        ),
        isFalse,
      );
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

    test('reconciliar sesión tras cancelar permite flags de entrada', () async {
      const String viajeId = 'viaje_mock_reconciliar_04';
      ActiveTripService.sembrarEntradaViajeCursoTrasConfirmarPruebas(viajeId);
      expect(ActiveTripService.clienteBlindajeEntradaViajeEnCurso, isTrue);
      ActiveTripService.liberarClienteTrasCancelacionOViajeTerminal(viajeId);
      await ActiveTripService.reconciliarSesionClienteAntesDeNuevoPedido(
        'uid_mock_cliente',
      );
      expect(ActiveTripService.clienteBlindajeEntradaViajeEnCurso, isFalse);
      expect(ActiveTripService.retomarClienteEnCurso, isFalse);
    });

    test('cancelar libera gate pedir viaje (sin forzar inicio bloqueante)', () {
      const String viajeId = 'viaje_mock_gate_post_cancel';
      ActiveTripService.sembrarEntradaViajeCursoTrasConfirmarPruebas(viajeId);
      ActiveTripService.forzarInicioClienteShell();
      expect(ClienteViajeActivoGate.debeBloquearFlujosNuevoViaje, isTrue);
      ActiveTripService.liberarClienteTrasCancelacionOViajeTerminal(viajeId);
      expect(ClienteViajeActivoGate.debeBloquearFlujosNuevoViaje, isFalse);
    });

    test('viaje cancelado en sesión no impide nuevo pedido por id en RAM', () async {
      const String viajeId = 'viaje_mock_cancelado_03';
      ActiveTripService.sembrarEntradaViajeCursoTrasConfirmarPruebas(viajeId);
      ActiveTripService.liberarClienteTrasCancelacionOViajeTerminal(viajeId);
      final bool bloquea =
          await ActiveTripService.clienteViajeActivoImpideNuevoPedido(
        'uid_mock_cliente',
        nuevoEsAhora: true,
        soloEnlaceRapido: true,
      );
      expect(bloquea, isFalse);
    });

    group('BLINDAJE — política única (tabla producto)', () {
      test('programado +2 días + confirmar → reservaEspera, sin overlay', () {
        final DateTime now = DateTime.now().toUtc();
        final DateTime pickup = now.add(const Duration(days: 2));
        final Map<String, dynamic> doc = <String, dynamic>{
          'programado': true,
          'esAhora': false,
          'activo': false,
          'estado': 'pendiente',
          'uidCliente': 'uid_blindaje',
          'fechaHora': Timestamp.fromDate(pickup),
          'publishAt': Timestamp.fromDate(
            TripPublishWindows.poolOpensAtForScheduledPickup(pickup, now),
          ),
        };
        expect(
          ClienteModoViajePolicy.resolver(viajeDoc: doc, uidCliente: 'uid_blindaje'),
          ClienteModoPantalla.reservaEspera,
        );
        expect(
          ClienteEntradaViajeCursoCoordinator.debeAbrirOverlayTrasCrearConPickup(
            viajeOverlayInmediato: false,
            viajeInmediato: false,
            fechaHoraPickup: pickup,
          ),
          isFalse,
        );
      });

      test('reserva paralela + Ahora → patch enlaza siguienteViajeId', () {
        const String uid = 'uid_paralelo';
        const String reservaId = 'viaje_reserva_par';
        const String ahoraId = 'viaje_ahora_nuevo';
        final Map<String, dynamic> reservaDoc = <String, dynamic>{
          'programado': true,
          'esAhora': false,
          'activo': false,
          'estado': 'pendiente',
          'uidCliente': uid,
        };
        final Map<String, String> patch =
            ViajePoolTaxistaGate.patchUsuarioTrasCrearViajeCliente(
          uidCliente: uid,
          nuevoViajeId: ahoraId,
          nuevoEsAhora: true,
          userData: <String, dynamic>{'viajeActivoId': reservaId},
          viajeActivoDoc: reservaDoc,
        );
        expect(patch['viajeActivoId'], ahoraId);
        expect(patch['siguienteViajeId'], reservaId);
      });

      test('programado ≤45 min → operativoEnCurso', () {
        final DateTime now = DateTime.now().toUtc();
        final DateTime pickup = now.add(const Duration(minutes: 30));
        expect(
          ClienteEntradaViajeCursoCoordinator.debeAbrirOverlayTrasCrearConPickup(
            viajeOverlayInmediato: false,
            viajeInmediato: true,
            fechaHoraPickup: pickup,
          ),
          isTrue,
        );
      });

      test('tab Ahora → operativoEnCurso (intención)', () {
        expect(
          ClienteModoViajePolicy.resolver(
            intencion: ClienteModoViajeIntencion.confirmarTabAhora,
          ),
          ClienteModoPantalla.operativoEnCurso,
        );
      });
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