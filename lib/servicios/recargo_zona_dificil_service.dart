import '../modelo/recargo_condiciones_cotizacion.dart';
import '../modelo/tarifas_dinamicas_config.dart';
import '../modelo/zonas_dificiles_rd.dart';

/// Recargo por zona periférica barrial en lluvia, tapón, hora pico o tráfico real.
abstract final class RecargoZonaDificilService {
  RecargoZonaDificilService._();

  static bool condicionesAdversasParaZona(RecargoCondicionesCotizacion recargo) {
    return recargo.lluvia ||
        recargo.horaPico ||
        recargo.tapon ||
        (recargo.ratioTrafico ?? 1.0) >=
            TarifasDinamicasConfig.ratioTaponModerado;
  }

  static bool aplicaRecargoZona({
    required RecargoCondicionesCotizacion recargo,
    required double distanciaKm,
    required ZonaDificilRd? zona,
  }) {
    if (zona == null) return false;
    if (condicionesAdversasParaZona(recargo)) return true;
    final double ratio = recargo.ratioTrafico ?? 1.0;
    return distanciaKm >= TarifasDinamicasConfig.kmMinimoZonaPeriferica &&
        ratio >= TarifasDinamicasConfig.ratioPorMinutoLeve;
  }

  static ZonaDificilRd? resolverZona({
    double? latOrigen,
    double? lonOrigen,
    double? latDestino,
    double? lonDestino,
  }) {
    return ZonasDificilesRd.zonaEnTrayecto(
      latOrigen: latOrigen,
      lonOrigen: lonOrigen,
      latDestino: latDestino,
      lonDestino: lonDestino,
    );
  }

  /// Aplica factor de zona sobre [precioRd] si corresponde.
  static ({double precioRd, RecargoCondicionesCotizacion recargo}) aplicar({
    required double precioRd,
    required RecargoCondicionesCotizacion recargo,
    required double distanciaKm,
    double? latOrigen,
    double? lonOrigen,
    double? latDestino,
    double? lonDestino,
  }) {
    if (!precioRd.isFinite || precioRd <= 0) {
      return (precioRd: precioRd, recargo: recargo);
    }

    final zona = resolverZona(
      latOrigen: latOrigen,
      lonOrigen: lonOrigen,
      latDestino: latDestino,
      lonDestino: lonDestino,
    );
    if (!aplicaRecargoZona(
      recargo: recargo,
      distanciaKm: distanciaKm,
      zona: zona,
    )) {
      return (precioRd: precioRd, recargo: recargo);
    }

    final factor = TarifasDinamicasConfig.factorZonaDificilMalTiempo;
    final despues = precioRd * factor;
    final extra = despues - precioRd;
    final pctZona = (factor - 1.0) * 100.0;

    final actualizado = RecargoCondicionesCotizacion(
      horaPico: recargo.horaPico,
      lluvia: recargo.lluvia,
      tapon: recargo.tapon,
      pctHoraPico: recargo.pctHoraPico,
      pctLluvia: recargo.pctLluvia,
      pctTapon: recargo.pctTapon,
      pctTotal: double.parse(
        (recargo.pctTotal + pctZona).toStringAsFixed(1),
      ),
      recargoRd: double.parse(
        (recargo.recargoRd + extra).toStringAsFixed(2),
      ),
      precioAntesRecargoRd: recargo.precioAntesRecargoRd > 0
          ? recargo.precioAntesRecargoRd
          : double.parse(precioRd.toStringAsFixed(2)),
      precioDespuesRecargoRd: double.parse(despues.toStringAsFixed(2)),
      ratioTrafico: recargo.ratioTrafico,
      precipitacionMm: recargo.precipitacionMm,
      cotizadoEn: recargo.cotizadoEn,
      minutosSinTrafico: recargo.minutosSinTrafico,
      minutosConTrafico: recargo.minutosConTrafico,
      modoRecargo: recargo.modoRecargo,
      factorMultiplicador: recargo.factorMultiplicador,
      zonaDificil: true,
      zonaDificilId: zona!.id,
      zonaDificilNombre: zona.nombre,
      factorZonaDificil: factor,
      pctZonaDificil: pctZona,
    );

    return (precioRd: actualizado.precioDespuesRecargoRd, recargo: actualizado);
  }
}
