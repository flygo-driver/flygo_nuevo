import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/servicios/taxista_operacion_gate.dart';

void main() {
  group('Onboarding conductor — documentos', () {
    test('en_revision sigue en pantalla documentos hasta ADM apruebe', () {
      final data = <String, dynamic>{
        'docsEstado': 'en_revision',
        'documentosCompletos': false,
        'registroTaxistaCompleto': true,
      };
      expect(taxistaAprobadoParaOperarPool(data), isFalse);
      expect(taxistaDebeCompletarDocumentosAhora(data), isTrue);
    });

    test('aprobado + documentos completos va a contrato o pool', () {
      final data = <String, dynamic>{
        'docsEstado': 'aprobado',
        'documentosCompletos': true,
        'docsVerificadoEn': DateTime.now(),
      };
      expect(taxistaDebeCompletarDocumentosAhora(data), isFalse);
      expect(taxistaAprobadoParaOperarPool(data), isTrue);
    });

    test('contrato pendiente no bloquea documentos pero sí claim pool', () {
      final data = <String, dynamic>{
        'docsEstado': 'aprobado',
        'documentosCompletos': true,
        'docsVerificadoEn': DateTime.now(),
        'registroTaxistaCompleto': true,
        'contratoTaxistaAceptado': false,
      };
      expect(taxistaDebeCompletarDocumentosAhora(data), isFalse);
      expect(taxistaRechazoAceptarViajePool(data), 'contrato-no-firmado');
    });
  });
}