import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/utils/viaje_pool_taxista_gate.dart';

void main() {
  test(
    'espejo con negociación en caché pero taxista+aceptado → overlay viaje en curso',
    () {
      final Map<String, dynamic> data = <String, dynamic>{
        'tipoServicio': 'bola_ahorro',
        'bolaPuebloId': 'bola1',
        'bolaNegociacionAbierta': true,
        'uidTaxista': 'tx1',
        'uidCliente': 'cli1',
        'activo': true,
        'aceptado': true,
        'estado': 'aceptado',
      };
      expect(
        ViajePoolTaxistaGate.debeUsarFlujoBolaPuebloEnLugarDeViajeEnCurso(data),
        isFalse,
      );
      expect(
        ViajePoolTaxistaGate.viajeDocDebeMostrarOverlayShell(data, 'cli1'),
        isTrue,
      );
    },
  );

  test('negociación abierta sin taxista → tablero bola', () {
    final Map<String, dynamic> data = <String, dynamic>{
      'bolaPuebloId': 'bola1',
      'bolaNegociacionAbierta': true,
      'uidTaxista': '',
      'activo': false,
    };
    expect(
      ViajePoolTaxistaGate.debeUsarFlujoBolaPuebloEnLugarDeViajeEnCurso(data),
      isTrue,
    );
  });
}