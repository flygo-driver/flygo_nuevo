import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/servicios/bola_modo_operativo_policy.dart';

void main() {
  group('BolaModoOperativoPolicy.resolver', () {
    test('pedido publicado (abierta) + espejo inactivo → tableroNegociacion', () {
      final modo = BolaModoOperativoPolicy.resolver(
        bolaDoc: <String, dynamic>{'estado': 'abierta'},
        viajeDoc: <String, dynamic>{
          'activo': false,
          'aceptado': false,
          'bolaNegociacionAbierta': true,
          'uidTaxista': '',
        },
      );
      expect(modo, BolaModoOperativo.tableroNegociacion);
    });

    test('acordada + espejo aceptado → viajeEnCursoRai', () {
      final modo = BolaModoOperativoPolicy.resolver(
        bolaDoc: <String, dynamic>{'estado': 'acordada', 'uidTaxista': 'tx1'},
        viajeDoc: <String, dynamic>{
          'activo': true,
          'aceptado': true,
          'bolaNegociacionAbierta': false,
          'uidTaxista': 'tx1',
          'estado': 'aceptado',
        },
      );
      expect(modo, BolaModoOperativo.viajeEnCursoRai);
    });

    test(
      'bola acordada + espejo con negociación en caché sin listo → bloqueado',
      () {
        final modo = BolaModoOperativoPolicy.resolver(
          bolaDoc: <String, dynamic>{
            'estado': 'acordada',
            'uidTaxista': 'tx1',
          },
          viajeDoc: <String, dynamic>{
            'activo': false,
            'aceptado': false,
            'bolaNegociacionAbierta': true,
            'uidTaxista': 'tx1',
          },
        );
        expect(modo, BolaModoOperativo.bloqueado);
      },
    );

    test(
      'bola acordada + espejo en caché viejo pero ya aceptado → viajeEnCursoRai',
      () {
        final modo = BolaModoOperativoPolicy.resolver(
          bolaDoc: <String, dynamic>{
            'estado': 'acordada',
            'uidTaxista': 'tx1',
          },
          viajeDoc: <String, dynamic>{
            'activo': true,
            'aceptado': true,
            'bolaNegociacionAbierta': true,
            'uidTaxista': 'tx1',
            'estado': 'aceptado',
          },
        );
        expect(modo, BolaModoOperativo.viajeEnCursoRai);
      },
    );

    test('acordada sin espejo listo → bloqueado', () {
      final modo = BolaModoOperativoPolicy.resolver(
        bolaDoc: <String, dynamic>{'estado': 'acordada', 'uidTaxista': 'tx1'},
        viajeDoc: null,
      );
      expect(modo, BolaModoOperativo.bloqueado);
    });

    test('finalizada → terminalBola', () {
      final modo = BolaModoOperativoPolicy.resolver(
        bolaDoc: <String, dynamic>{'estado': 'finalizada'},
        viajeDoc: <String, dynamic>{'activo': false},
      );
      expect(modo, BolaModoOperativo.terminalBola);
    });
  });
}