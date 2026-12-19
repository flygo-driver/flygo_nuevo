import '../modelo/tarifa_modelo_nacional_rd.dart';
import '../modelo/tarifas_tramos_config.dart';

/// Topes de seguridad interurbana (precio final y RD$/km) sin sustituir demanda urbana.
abstract final class TarifaInterurbanoSeguridadService {
  TarifaInterurbanoSeguridadService._();

  static bool requiereProteccionInterurbana({
    required double distanciaKm,
    required List<double> tramosKm,
    required bool forzarTarifaUrbanaLocal,
  }) {
    if (forzarTarifaUrbanaLocal) return false;
    if (!distanciaKm.isFinite || distanciaKm <= 0) return false;
    return TarifasTramosConfig.esLargaDistanciaKm(distanciaKm, tramosKm);
  }

  static double? ratioTopeFinalPara(String claveVehiculo) {
    final norm = TarifasTramosConfig.normalizarClaveVehiculo(claveVehiculo);
    return TarifaModeloNacionalRd.ratioTopeFinalVsCarroInterurbano[norm] ??
        TarifaModeloNacionalRd.ratioTopeFinalVsCarroInterurbano[norm.toLowerCase()];
  }

  /// Solo reduce precio; no sube carro ni reaplica si ya está bajo el tope.
  static ({
    double precioRd,
    bool topeAplicado,
    double? referenciaCarroRd,
    double? topeMaxRd,
    double? ratioTope,
  }) aplicarTopeFinalVsCarro({
    required double precioRd,
    required String claveVehiculo,
    required double referenciaCarroRd,
  }) {
    if (!precioRd.isFinite || precioRd <= 0) {
      return (
        precioRd: precioRd,
        topeAplicado: false,
        referenciaCarroRd: null,
        topeMaxRd: null,
        ratioTope: null,
      );
    }
    if (!referenciaCarroRd.isFinite || referenciaCarroRd <= 0) {
      return (
        precioRd: precioRd,
        topeAplicado: false,
        referenciaCarroRd: null,
        topeMaxRd: null,
        ratioTope: null,
      );
    }
    final ratio = ratioTopeFinalPara(claveVehiculo);
    if (ratio == null || !ratio.isFinite || ratio <= 0) {
      return (
        precioRd: precioRd,
        topeAplicado: false,
        referenciaCarroRd: referenciaCarroRd,
        topeMaxRd: null,
        ratioTope: null,
      );
    }
    final tope = referenciaCarroRd * ratio;
    if (precioRd > tope + 0.5) {
      return (
        precioRd: double.parse(tope.toStringAsFixed(2)),
        topeAplicado: true,
        referenciaCarroRd: referenciaCarroRd,
        topeMaxRd: double.parse(tope.toStringAsFixed(2)),
        ratioTope: ratio,
      );
    }
    return (
      precioRd: precioRd,
      topeAplicado: false,
      referenciaCarroRd: referenciaCarroRd,
      topeMaxRd: double.parse(tope.toStringAsFixed(2)),
      ratioTope: ratio,
    );
  }

  static double acotarPorKmLinealInterurbano({
    required String claveVehiculo,
    required double porKmVehiculo,
    required double porKmCarroReferencia,
    required double distanciaKm,
    required List<double> tramosKm,
  }) {
    if (!TarifasTramosConfig.esLargaDistanciaKm(distanciaKm, tramosKm)) {
      return porKmVehiculo;
    }
    final norm = TarifasTramosConfig.normalizarClaveVehiculo(claveVehiculo);
    final factor = TarifaModeloNacionalRd.ratioMaxPorKmBandaVsCarro[norm];
    if (factor == null || factor <= 1.01) return porKmVehiculo;
    final cap = porKmCarroReferencia * factor;
    return porKmVehiculo > cap ? cap : porKmVehiculo;
  }
}