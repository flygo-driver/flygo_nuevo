/// Campos fiscales DGII en `viajes/{id}` (escritos por el backend).
import 'package:flygo_nuevo/utils/precio_viaje_doc.dart';

class FiscalViajeDoc {
  FiscalViajeDoc._();

  static String encf(Map<String, dynamic> data) {
    return (data['encf'] ?? '').toString().trim();
  }

  static String urlPdf(Map<String, dynamic> data) {
    final String direct = (data['urlPdf'] ?? '').toString().trim();
    if (direct.isNotEmpty) return direct;
    return (data['documentStampUrl'] ?? '').toString().trim();
  }

  static String securityCode(Map<String, dynamic> data) {
    return (data['securityCode'] ?? '').toString().trim();
  }

  static bool fiscalProcesado(Map<String, dynamic> data) {
    return data['fiscalV2Procesado'] == true;
  }

  static bool errorEmisionFiscal(Map<String, dynamic> data) {
    return data['fiscalV2Error'] == true;
  }

  /// Hay e-NCF timbrado (con o sin PDF en el doc todavía).
  static bool facturaFiscalEmitida(Map<String, dynamic> data) {
    return encf(data).isNotEmpty;
  }

  static bool facturaFiscalLista(Map<String, dynamic> data) {
    return facturaFiscalEmitida(data) && urlPdf(data).isNotEmpty;
  }

  /// Completado sin e-NCF: el pasajero debe elegir consumo / crédito en la factura.
  static bool facturaFiscalEsperandoEleccionCliente(Map<String, dynamic> data) {
    if (!viajeCompletadoParaFiscalUi(data)) return false;
    if (facturaFiscalEmitida(data)) return false;
    return data['fiscalV2EsperandoEleccionCliente'] == true;
  }

  /// Backend timbrando automáticamente (no aplica si el cliente debe elegir E32/E31).
  static bool facturaFiscalEnGeneracion(Map<String, dynamic> data) {
    if (facturaFiscalEmitida(data)) return false;
    if (facturaFiscalEsperandoEleccionCliente(data)) return false;
    if (errorEmisionFiscal(data)) return false;
    return fiscalProcesado(data);
  }

  /// Viaje cerrado: bloque fiscal puede mostrarse (con o sin e-NCF aún).
  static bool viajeCompletadoParaFiscalUi(Map<String, dynamic> data) {
    return viajeDocCompletado(data);
  }

  /// Esperando trigger Pronesoft (completado, sin flags fiscales aún).
  static bool facturaFiscalPendienteInicial(Map<String, dynamic> data) {
    if (!viajeCompletadoParaFiscalUi(data)) return false;
    if (facturaFiscalLista(data)) return false;
    if (facturaFiscalEmitida(data)) return false;
    if (fiscalProcesado(data)) return false;
    if (errorEmisionFiscal(data)) return false;
    if (facturaFiscalEsperandoEleccionCliente(data)) return false;
    return encf(data).isEmpty;
  }

  static bool debeMostrarBloqueFiscalCliente(Map<String, dynamic> data) {
    if (!viajeCompletadoParaFiscalUi(data)) return false;
    return facturaFiscalLista(data) ||
        facturaFiscalEmitida(data) ||
        facturaFiscalEnGeneracion(data) ||
        errorEmisionFiscal(data) ||
        facturaFiscalPendienteInicial(data) ||
        facturaFiscalEsperandoEleccionCliente(data);
  }

  /// Etiqueta DGII según e-NCF emitido o RNC guardado en el viaje.
  static String tipoComprobanteFiscalEtiqueta(Map<String, dynamic> data) {
    final String ncf = encf(data).toUpperCase();
    if (ncf.contains('E31')) {
      return 'Factura de crédito fiscal (E31)';
    }
    if (ncf.contains('E32')) {
      return 'Comprobante de consumo (E32)';
    }
    if (data['fiscalV2ForzarConsumoE32'] == true) {
      return 'Comprobante de consumo (E32)';
    }
    final String rnc =
        (data['rncFiscal'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
    if (rnc.length >= 9) {
      return 'Factura de crédito fiscal (E31)';
    }
    return 'Comprobante de consumo (E32)';
  }
}