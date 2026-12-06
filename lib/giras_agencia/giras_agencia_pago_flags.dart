import 'package:flygo_nuevo/utils/pool_recaudo_central.dart';

/// Flags combinados para tarjeta AZUL en reserva pool/gira.
class GirasAgenciaPagoFlags {
  GirasAgenciaPagoFlags._();

  /// Mismo alcance que transferencia a cuenta RAI en detalle de gira.
  /// AZUL en backend exige además `girasAgenciaPagosV2` y flags globales.
  static bool tarjetaAzulDisponibleEnPool(Map<String, dynamic> poolData) {
    return PoolRecaudoCentral.esPoolCentral(poolData);
  }
}