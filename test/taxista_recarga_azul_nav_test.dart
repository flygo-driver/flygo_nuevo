import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/navegacion/taxista_recarga_azul_nav.dart';

void main() {
  group('TaxistaRecargaAzulNav', () {
    test('recargaCapturada por captured o estado pagado', () {
      expect(
        TaxistaRecargaAzulNav.recargaCapturada(<String, dynamic>{
          'captured': true,
        }),
        isTrue,
      );
      expect(
        TaxistaRecargaAzulNav.recargaCapturada(<String, dynamic>{
          'estado': 'pagado',
        }),
        isTrue,
      );
      expect(
        TaxistaRecargaAzulNav.recargaCapturada(<String, dynamic>{
          'captured': false,
          'estado': 'pendiente_pago_azul',
        }),
        isFalse,
      );
    });

    test('desbloqueadoSegunVerify respeta bandera del servidor', () {
      expect(
        TaxistaRecargaAzulNav.desbloqueadoSegunVerify(<String, dynamic>{
          'desbloqueado': true,
          'captured': false,
        }),
        isTrue,
      );
      expect(
        TaxistaRecargaAzulNav.desbloqueadoSegunVerify(<String, dynamic>{
          'desbloqueado': false,
          'captured': true,
        }),
        isFalse,
      );
    });
  });
}