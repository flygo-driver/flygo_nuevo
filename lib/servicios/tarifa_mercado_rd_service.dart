import '../modelo/contexto_demanda_tarifa.dart';
import '../modelo/franjas_horarias_tarifa.dart';
import '../modelo/geo_admin_rd.dart';
import '../modelo/tarifas_dinamicas_config.dart';
import '../modelo/zonas_premium_rd.dart';
import 'tarifas_dinamicas_config_service.dart';

/// Señales de mercado RD: valle competitivo, aeropuertos y banda de referencia.
abstract final class TarifaMercadoRdService {
  TarifaMercadoRdService._();

  /// Valle + tráfico fluido + viaje urbano corto → ajuste competitivo a la baja.
  static bool calificaDescuentoValleCompetitivo({
    required ContextoDemandaTarifa ctx,
    required bool urbanoTiempo,
    required double distanciaKm,
  }) {
    if (!urbanoTiempo) return false;
    if (!distanciaKm.isFinite || distanciaKm < 3.5 || distanciaKm > 22) {
      return false;
    }
    if (ctx.zonaPremium != null || ctx.horaPico || ctx.lluvia) return false;
    if (ctx.aplicaZonaDificil && ctx.condicionesAdversasActivas > 0) {
      return false;
    }
    final f = ctx.franjaHoraria;
    final valle = f == 'valle' ||
        f == 'manana_temprano' ||
        (f == 'noche' && ctx.factorHora <= 1.02);
    if (!valle) return false;
    final ratio = ctx.ratioTrafico;
    return ratio.isFinite &&
        ratio > 0 &&
        ratio <= TarifasDinamicasConfig.ratioTraficoFluidoMax + 0.02;
  }

  /// Factor multiplicativo (≤1) solo si no hay otros recargos activos.
  static double factorValleCompetitivo({
    required ContextoDemandaTarifa ctx,
    required bool urbanoTiempo,
    required double distanciaKm,
    required double factorDemandaAntesTope,
  }) {
    if (factorDemandaAntesTope > 1.001) return 1.0;
    if (!calificaDescuentoValleCompetitivo(
      ctx: ctx,
      urbanoTiempo: urbanoTiempo,
      distanciaKm: distanciaKm,
    )) {
      return 1.0;
    }
    return TarifasDinamicasConfigService.factorCompetitividadValleUrbano;
  }

  static bool coordenadasEnTerritorioRd({
    double? latOrigen,
    double? lonOrigen,
    double? latDestino,
    double? lonDestino,
  }) {
    final o = latOrigen != null &&
        lonOrigen != null &&
        GeoAdminRd.coordenadasEnTerritorio(lat: latOrigen, lon: lonOrigen);
    final d = latDestino != null &&
        lonDestino != null &&
        GeoAdminRd.coordenadasEnTerritorio(lat: latDestino, lon: lonDestino);
    if (latOrigen != null && latDestino != null) return o && d;
    return o || d;
  }

  /// Banda min/max de referencia (diagnóstico / UI futura; no cambia el cobro).
  static Map<String, dynamic> bandaNegociacionSugerida({
    required double precioCerradoRd,
    required double distanciaKm,
    required bool esLargaDistancia,
  }) {
    if (esLargaDistancia || distanciaKm > 35) {
      final margen = distanciaKm > 80 ? 0.06 : 0.08;
      return <String, dynamic>{
        'modo': 'interurbano',
        'precioSugeridoRd': precioCerradoRd,
        'rangoMinRd': double.parse(
          (precioCerradoRd * (1.0 - margen)).toStringAsFixed(0),
        ),
        'rangoMaxRd': double.parse(
          (precioCerradoRd * (1.0 + margen)).toStringAsFixed(0),
        ),
      };
    }
    const margenUrbano = 0.05;
    return <String, dynamic>{
      'modo': 'urbano',
      'precioSugeridoRd': precioCerradoRd,
      'rangoMinRd': double.parse(
        (precioCerradoRd * (1.0 - margenUrbano)).toStringAsFixed(0),
      ),
      'rangoMaxRd': double.parse(
        (precioCerradoRd * (1.0 + margenUrbano)).toStringAsFixed(0),
      ),
    };
  }

  static String? etiquetaFranjaActual([DateTime? momento]) {
    final m = momento != null
        ? FranjasHorariasTarifa.aRd(momento)
        : FranjasHorariasTarifa.ahoraRd();
    return FranjasHorariasTarifa.etiquetaDesdeMomento(m);
  }

  static ZonaPremiumRd? zonaPremiumTrayecto({
    double? latOrigen,
    double? lonOrigen,
    double? latDestino,
    double? lonDestino,
    String? subtipoTurismo,
  }) {
    return ZonasPremiumRd.zonaEnTrayecto(
      latOrigen: latOrigen,
      lonOrigen: lonOrigen,
      latDestino: latDestino,
      lonDestino: lonDestino,
      subtipoTurismo: subtipoTurismo,
    );
  }
}