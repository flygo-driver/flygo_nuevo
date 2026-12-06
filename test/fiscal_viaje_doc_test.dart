import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/utils/fiscal_viaje_doc.dart';

void main() {
  test('pendiente inicial tras completar sin flags fiscales', () {
    final data = <String, dynamic>{
      'estado': 'completado',
      'completado': true,
    };
    expect(FiscalViajeDoc.facturaFiscalPendienteInicial(data), isTrue);
    expect(FiscalViajeDoc.debeMostrarBloqueFiscalCliente(data), isTrue);
  });

  test('error fiscal visible', () {
    final data = <String, dynamic>{
      'estado': 'completado',
      'fiscalV2Error': true,
    };
    expect(FiscalViajeDoc.errorEmisionFiscal(data), isTrue);
    expect(FiscalViajeDoc.debeMostrarBloqueFiscalCliente(data), isTrue);
  });

  test('lista con encf y pdf', () {
    final data = <String, dynamic>{
      'completado': true,
      'encf': 'E3100000001',
      'urlPdf': 'https://example.com/f.pdf',
    };
    expect(FiscalViajeDoc.facturaFiscalLista(data), isTrue);
  });

  test('viaje activo no muestra bloque', () {
    final data = <String, dynamic>{'estado': 'en_curso'};
    expect(FiscalViajeDoc.debeMostrarBloqueFiscalCliente(data), isFalse);
  });

  test('esperando elección cliente no cuenta como pendiente automático', () {
    final data = <String, dynamic>{
      'completado': true,
      'estado': 'completado',
      'fiscalV2EsperandoEleccionCliente': true,
    };
    expect(FiscalViajeDoc.facturaFiscalEsperandoEleccionCliente(data), isTrue);
    expect(FiscalViajeDoc.facturaFiscalPendienteInicial(data), isFalse);
    expect(FiscalViajeDoc.facturaFiscalEnGeneracion(data), isFalse);
    expect(FiscalViajeDoc.debeMostrarBloqueFiscalCliente(data), isTrue);
  });

  test('forzar consumo E32 ignora rncFiscal en etiqueta', () {
    final data = <String, dynamic>{
      'completado': true,
      'rncFiscal': '101010101',
      'fiscalV2ForzarConsumoE32': true,
    };
    expect(
      FiscalViajeDoc.tipoComprobanteFiscalEtiqueta(data),
      'Comprobante de consumo (E32)',
    );
  });

  test('procesado sin encf pero esperando elección: botón cliente habilitado', () {
    final data = <String, dynamic>{
      'completado': true,
      'fiscalV2Procesado': true,
      'fiscalV2EsperandoEleccionCliente': true,
    };
    expect(FiscalViajeDoc.facturaFiscalEnGeneracion(data), isFalse);
    expect(FiscalViajeDoc.facturaFiscalEsperandoEleccionCliente(data), isTrue);
  });

  test('encf sin pdf: emitida, no en generación perpetua', () {
    final data = <String, dynamic>{
      'completado': true,
      'encf': 'E3200000001',
      'fiscalV2Procesado': true,
    };
    expect(FiscalViajeDoc.facturaFiscalEmitida(data), isTrue);
    expect(FiscalViajeDoc.facturaFiscalLista(data), isFalse);
    expect(FiscalViajeDoc.facturaFiscalEnGeneracion(data), isFalse);
  });
}