import 'package:flygo_nuevo/utils/fiscal_viaje_doc.dart';

/// Campos fiscales DGII en `viajes_pool/.../reservas/{id}` (mismas keys que viajes).
abstract final class FiscalGiraReservaDoc {
  FiscalGiraReservaDoc._();

  static bool reservaPagadaParaFiscalUi(Map<String, dynamic> reserva) {
    final est = (reserva['estado'] ?? '').toString().trim().toLowerCase();
    return est == 'pagado';
  }

  /// [FacturaFiscalDgiiSection] exige viaje “completado”; gira usa pago confirmado.
  static Map<String, dynamic> uiMapParaBloqueDgii(Map<String, dynamic> reserva) {
    return <String, dynamic>{
      ...reserva,
      'completado': true,
      'estado': 'completado',
    };
  }

  static bool debeMostrarBloqueFiscalGiraReserva(Map<String, dynamic> reserva) {
    if (!reservaPagadaParaFiscalUi(reserva)) return false;
    return FiscalViajeDoc.debeMostrarBloqueFiscalCliente(
      uiMapParaBloqueDgii(reserva),
    );
  }
}