import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/utils/fiscal_viaje_doc.dart';

/// Smoke: estados fiscales que deben mostrar bloque DGII en UI.
void main() {
  group('QA — bloque fiscal visible en comprobante', () {
    test('completado con e-NCF muestra bloque', () {
      final data = <String, dynamic>{
        'estado': 'completado',
        'completado': true,
        'encf': 'E320000000001',
        'urlPdf': 'https://example.com/f.pdf',
      };
      expect(FiscalViajeDoc.debeMostrarBloqueFiscalCliente(data), isTrue);
    });

    test('completado esperando elección cliente muestra bloque', () {
      final data = <String, dynamic>{
        'estado': 'completado',
        'completado': true,
        'fiscalV2EsperandoEleccionCliente': true,
      };
      expect(FiscalViajeDoc.debeMostrarBloqueFiscalCliente(data), isTrue);
    });

    test('en curso no muestra bloque fiscal', () {
      final data = <String, dynamic>{
        'estado': 'en_curso',
        'completado': false,
      };
      expect(FiscalViajeDoc.debeMostrarBloqueFiscalCliente(data), isFalse);
    });
  });
}