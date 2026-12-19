import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/servicios/viajes_repo.dart';

void main() {
  test('taxista ve espejo Bola cuando espejoListo y aún estado raw pendiente', () {
    expect(
      ViajesRepo.viajeVisibleEnCursoTaxista(
        <String, dynamic>{
          'tipoServicio': 'bola_ahorro',
          'bolaPuebloId': 'bola_test_01',
          'uidTaxista': 'tx_bola',
          'activo': true,
          'bolaNegociacionAbierta': false,
          'estado': 'pendiente',
          'aceptado': false,
        },
        'tx_bola',
      ),
      isTrue,
    );
  });

  test('taxista no ve espejo Bola de otro conductor', () {
    expect(
      ViajesRepo.viajeVisibleEnCursoTaxista(
        <String, dynamic>{
          'tipoServicio': 'bola_ahorro',
          'bolaPuebloId': 'bola_test_02',
          'uidTaxista': 'otro_tx',
          'activo': true,
          'bolaNegociacionAbierta': false,
          'estado': 'aceptado',
          'aceptado': true,
        },
        'tx_bola',
      ),
      isFalse,
    );
  });
}