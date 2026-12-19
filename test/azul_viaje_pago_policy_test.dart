import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/servicios/azul_viaje_pago_policy.dart';

void main() {
  group('AzulViajePagoPolicy', () {
    test('no aplica si no es tarjeta', () {
      final fase = AzulViajePagoPolicy.fase(
        viajeData: {'metodoPago': 'Efectivo'},
        cobroSesionHabilitado: true,
        confirmadoLocalTrasVerify: false,
      );
      expect(fase, AzulViajeCobroFase.noAplica);
      expect(
        AzulViajePagoPolicy.permiteNuevaSesionPasarela(
          viajeData: {'metodoPago': 'Efectivo'},
          confirmadoLocalTrasVerify: false,
        ),
        false,
      );
    });

    test('capturado en doc bloquea nueva sesión', () {
      const viaje = {
        'metodoPago': 'Tarjeta',
        'estadoPago': 'verificado',
      };
      expect(AzulViajePagoPolicy.capturadoEnDocumento(viaje), true);
      expect(
        AzulViajePagoPolicy.permiteNuevaSesionPasarela(
          viajeData: viaje,
          confirmadoLocalTrasVerify: false,
        ),
        false,
      );
      expect(
        AzulViajePagoPolicy.debeMostrarBotonCobro(
          viajeData: viaje,
          cobroSesionHabilitado: true,
          confirmadoLocalTrasVerify: false,
        ),
        false,
      );
    });

    test('confirmado local bloquea cobro aunque doc tarde', () {
      const viaje = {'metodoPago': 'Tarjeta', 'estadoPago': 'pendiente'};
      expect(
        AzulViajePagoPolicy.capturadoParaUi(
          viaje,
          confirmadoLocalTrasVerify: true,
        ),
        true,
      );
      expect(
        AzulViajePagoPolicy.permiteNuevaSesionPasarela(
          viajeData: viaje,
          confirmadoLocalTrasVerify: true,
        ),
        false,
      );
    });

    test('payment.status captured cuenta como pagado', () {
      const viaje = {
        'metodoPago': 'Tarjeta',
        'payment': {'status': 'captured'},
      };
      expect(AzulViajePagoPolicy.capturadoEnDocumento(viaje), true);
      expect(
        AzulViajePagoPolicy.fase(
          viajeData: viaje,
          cobroSesionHabilitado: true,
          confirmadoLocalTrasVerify: false,
        ),
        AzulViajeCobroFase.capturado,
      );
    });

    test('bloqueado sesión sin botón cobro', () {
      const viaje = {'metodoPago': 'Tarjeta'};
      expect(
        AzulViajePagoPolicy.fase(
          viajeData: viaje,
          cobroSesionHabilitado: false,
          confirmadoLocalTrasVerify: false,
        ),
        AzulViajeCobroFase.bloqueadoSesion,
      );
      expect(
        AzulViajePagoPolicy.debeMostrarBotonCobro(
          viajeData: viaje,
          cobroSesionHabilitado: false,
          confirmadoLocalTrasVerify: false,
        ),
        false,
      );
    });

    test('pendiente con sesión habilitada muestra botón', () {
      const viaje = {'metodoPago': 'Tarjeta'};
      expect(
        AzulViajePagoPolicy.debeMostrarBotonCobro(
          viajeData: viaje,
          cobroSesionHabilitado: true,
          confirmadoLocalTrasVerify: false,
        ),
        true,
      );
    });

    test('verify response capturado', () {
      expect(
        AzulViajePagoPolicy.respuestaVerifyIndicaCaptura(
          {'captured': true},
        ),
        true,
      );
      expect(
        AzulViajePagoPolicy.respuestaVerifyIndicaCaptura(
          {'reconciled': true},
        ),
        true,
      );
      expect(
        AzulViajePagoPolicy.respuestaVerifyIndicaCaptura(
          {'estadoPago': 'verificado'},
        ),
        true,
      );
      expect(
        AzulViajePagoPolicy.respuestaVerifyIndicaCaptura({'omitido': true}),
        false,
      );
    });

    test('debe reconciliar si hay viaje en curso AZUL', () {
      const viaje = {'metodoPago': 'Tarjeta'};
      expect(
        AzulViajePagoPolicy.debeReconciliarAlResume(
          viajeId: 'v1',
          viajeData: viaje,
          viajePagoEnCursoId: 'v1',
          confirmadoLocalTrasVerify: false,
          reconciliacionEnCurso: false,
        ),
        true,
      );
      expect(
        AzulViajePagoPolicy.debeReconciliarAlResume(
          viajeId: 'v1',
          viajeData: viaje,
          viajePagoEnCursoId: 'v1',
          confirmadoLocalTrasVerify: false,
          reconciliacionEnCurso: true,
        ),
        false,
      );
    });
  });
}