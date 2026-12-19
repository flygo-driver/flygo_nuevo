/// Overrides en runtime para zonas premium (leyidos de `config/tarifas_dinamicas`).
/// El catálogo fijo está en [ZonasPremiumRd]; aquí solo lo que admin puede cambiar sin redeploy.
abstract final class TarifasPremiumOverrides {
  TarifasPremiumOverrides._();

  /// Radio efectivo SDQ/AILA (km). Pins en terminal o acceso a veces quedan lejos del centro SDQ.
  static double radioSdqKm = 7.5;
}