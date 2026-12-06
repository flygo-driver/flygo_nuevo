import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/servicios/pagos_taxista_repo.dart';
import 'package:flygo_nuevo/utils/servicio_operativo_paridad.dart';

void main() {
  group('Paridad comisión prepago por servicio', () {
    test('pool normal efectivo aplica prepago', () {
      final m = ServicioOperativoParidad.viajeStub(tipoServicio: 'normal');
      expect(PagosTaxistaRepo.viajeAplicaComisionPrepago(m), isTrue);
      expect(
        ServicioOperativoParidad.comisionPrepagoViajeDoc(
          ServicioOperativoRai.ahoraNormal,
        ),
        isTrue,
      );
    });

    test('programado y multiparada usan mismo doc viajes', () {
      final m = ServicioOperativoParidad.viajeStub(
        tipoServicio: 'normal',
        metodoPago: 'transferencia',
      );
      expect(PagosTaxistaRepo.viajeAplicaComisionPrepago(m), isTrue);
    });

    test('turismo efectivo aplica prepago al cerrar', () {
      final m = ServicioOperativoParidad.viajeStub(tipoServicio: 'turismo');
      expect(PagosTaxistaRepo.viajeAplicaComisionPrepago(m), isTrue);
    });

    test('bola_ahorro no usa prepago en viajes', () {
      final m = ServicioOperativoParidad.viajeStub(tipoServicio: 'bola_ahorro');
      expect(PagosTaxistaRepo.viajeAplicaComisionPrepago(m), isFalse);
      expect(
        ServicioOperativoParidad.comisionPrepagoViajeDoc(
          ServicioOperativoRai.bolaAhorro,
        ),
        isFalse,
      );
    });

    test('tarjeta no debita prepago en viaje', () {
      final m = ServicioOperativoParidad.viajeStub(
        tipoServicio: 'normal',
        metodoPago: 'tarjeta',
      );
      expect(PagosTaxistaRepo.viajeAplicaComisionPrepago(m), isFalse);
    });

    test('corporativo exento prepago viaje', () {
      final m = ServicioOperativoParidad.viajeStub(
        tipoServicio: 'normal',
        corporativo: true,
      );
      expect(PagosTaxistaRepo.viajeAplicaComisionPrepago(m), isFalse);
    });
  });
}