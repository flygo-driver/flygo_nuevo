import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/servicios/comision_prepago_config_service.dart';
import 'package:flygo_nuevo/servicios/taxista_comision_prepago_policy.dart';

void main() {
  group('TaxistaComisionPrepagoPolicy', () {
    setUp(() {
      ComisionPrepagoConfigService.permitirViajeConPrepagoParcial = false;
    });

    Map<String, dynamic> billetera({
      double saldo = 20,
      double pendiente = 0,
      bool primerGratisConsumido = true,
    }) {
      return <String, dynamic>{
        'saldoPrepagoComisionRd': saldo,
        'comisionPendiente': pendiente,
        'primerViajeComisionGratisConsumido': primerGratisConsumido,
      };
    }

    Map<String, dynamic> viaje({
      String metodoPago = 'Efectivo',
      String tipoServicio = 'normal',
      double precio = 1000,
    }) {
      return <String, dynamic>{
        'metodoPago': metodoPago,
        'tipoServicio': tipoServicio,
        'precio': precio,
      };
    }

    test('bloqueo con comisionPendiente > 0', () {
      expect(
        TaxistaComisionPrepagoPolicy.bloqueoOperativoPorComisionEfectivo(
          billetera(pendiente: 50),
        ),
        isTrue,
      );
    });

    test('prepago insuficiente rechaza aceptar viaje efectivo', () {
      expect(
        TaxistaComisionPrepagoPolicy.codigoRechazoPrepagoInsuficienteComisionViaje(
          billeData: billetera(),
          viajeData: viaje(),
          pctComision: 20,
        ),
        'prepago-insuficiente-comision-viaje',
      );
    });

    test('bola no aplica prepago por viaje', () {
      expect(
        TaxistaComisionPrepagoPolicy.viajeAplicaComisionPrepago(
          viaje(tipoServicio: 'bola_ahorro'),
        ),
        isFalse,
      );
    });

    test('puede operar con saldo suficiente', () {
      expect(
        TaxistaComisionPrepagoPolicy.puedeOperarPrepagoDesdeSnapshots(
          usuarioData: <String, dynamic>{'bloqueado': false},
          billeData: billetera(saldo: 500),
        ),
        isTrue,
      );
    });
  });
}