/// Matriz de paridad operativa (pagos, comisión, fiscal) por tipo de servicio.
///
/// La emisión Pronosoft vive en `viajes/{id}` al completar (trigger backend).
/// La UI fiscal del cliente en pool/programado/multiparada/turismo: [FacturaViaje].
/// Bola: comprobante `bolas_pueblo` + bloque fiscal del viaje espejo si existe.
import 'package:flygo_nuevo/servicios/pagos_taxista_repo.dart';

enum ServicioOperativoRai {
  ahoraNormal,
  programado,
  multiparada,
  turismo,
  bolaAhorro,
}

abstract final class ServicioOperativoParidad {
  ServicioOperativoParidad._();

  /// Documento Firestore que timbra Pronosoft.
  static String coleccionFiscal(ServicioOperativoRai s) {
    switch (s) {
      case ServicioOperativoRai.bolaAhorro:
        return 'viajes (espejo) o ninguno sin espejo';
      case ServicioOperativoRai.ahoraNormal:
      case ServicioOperativoRai.programado:
      case ServicioOperativoRai.multiparada:
      case ServicioOperativoRai.turismo:
        return 'viajes';
    }
  }

  /// Comisión prepago estándar en `viajes` (efectivo/transferencia al conductor).
  static bool comisionPrepagoViajeDoc(ServicioOperativoRai s) {
    switch (s) {
      case ServicioOperativoRai.bolaAhorro:
        return false;
      case ServicioOperativoRai.turismo:
        return true; // al cerrar; no bloquea tomar por prepago insuficiente
      case ServicioOperativoRai.ahoraNormal:
      case ServicioOperativoRai.programado:
      case ServicioOperativoRai.multiparada:
        return true;
    }
  }

  static bool viajeDataAplicaPrepago(Map<String, dynamic> viaje) {
    return PagosTaxistaRepo.viajeAplicaComisionPrepago(viaje);
  }

  static Map<String, dynamic> viajeStub({
    required String tipoServicio,
    String metodoPago = 'efectivo',
    bool corporativo = false,
  }) {
    return <String, dynamic>{
      'tipoServicio': tipoServicio,
      'metodoPago': metodoPago,
      'corporativo': corporativo,
      'precio_cents': 10000,
      'comisionPorcentaje': 10,
    };
  }
}