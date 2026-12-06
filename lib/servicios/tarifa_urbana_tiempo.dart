import '../modelo/tarifas_dinamicas_config.dart';
import '../modelo/tarifas_tramos_config.dart';
import 'directions_service.dart';
import 'tarifas_tramos_calculo.dart';

/// Tarifa urbana: distancia por carretera + minutos con tráfico (Google).
/// RD$/min sube con la severidad del tapón; sin tapón aplica descuento fluido.
class TarifaUrbanaTiempoResult {
  const TarifaUrbanaTiempoResult({
    required this.nucleoRd,
    required this.desglose,
  });

  final double nucleoRd;
  final Map<String, dynamic> desglose;
}

abstract final class TarifaUrbanaTiempo {
  TarifaUrbanaTiempo._();

  /// Parte baja del tiempo en ruta (el km ya cubre la distancia; estilo Uber).
  static const double fraccionMinutosBase = 0.22;

  static double porMinutoParaVehiculo(String claveVehiculo, double ratio) {
    return TarifasDinamicasConfig.porMinutoDesdeRatio(
      ratio: ratio,
      claveVehiculo: claveVehiculo,
    );
  }

  /// Núcleo urbano con km + minutos reales. Requiere [DirectionsResult] con tráfico.
  static TarifaUrbanaTiempoResult calcular({
    required DirectionsResult directions,
    required double baseRd,
    required double porKmLocal,
    required double minimoLocalRd,
    required String claveVehiculo,
    double? minimoDesdeUmbralUrbanoRd,
    double umbralMinimoUrbanoKm = TarifasTramosCalculo.kmUmbralMinimoUrbano,
  }) {
    final km = directions.km.isFinite && directions.km > 0
        ? directions.km
        : 0.0;
    final int segLibre = directions.seconds > 0 ? directions.seconds : 0;
    final int segTraf = directions.secondsInTraffic ?? directions.seconds;
    final double minLibre =
        segLibre > 0 ? segLibre / 60.0 : 0.0;
    final double minTraf =
        segTraf > 0 ? segTraf / 60.0 : minLibre;
    final double ratio =
        minLibre > 0 ? (minTraf / minLibre) : 1.0;

    final double subtotalKm = baseRd + (km * porKmLocal);
    final double minExtra = (minTraf - minLibre).clamp(0.0, 120.0);
    final double porMinExtra = porMinutoParaVehiculo(claveVehiculo, ratio);
    final double porMinFluido = porMinutoParaVehiculo(claveVehiculo, 1.0);
    // Km = precio principal; tiempo = fracción base + minutos EXTRA por tapón real.
    final double subtotalTiempoBase = minLibre * porMinFluido * fraccionMinutosBase;
    final double factorExtraFuerte = ratio >= TarifasDinamicasConfig.ratioTaponFuerte
        ? 1.18
        : 1.0;
    final double subtotalTiempoExtra = minExtra * porMinExtra * factorExtraFuerte;
    final double subtotalTiempo = subtotalTiempoBase + subtotalTiempoExtra;

    var nucleo = subtotalKm + subtotalTiempo;
    final double antesDescuento = nucleo;

    final bool traficoFluido = ratio.isFinite &&
        ratio > 0 &&
        ratio < TarifasDinamicasConfig.ratioTraficoFluidoMax &&
        minExtra <= 2;
    double descuentoPct = 0;
    if (traficoFluido) {
      descuentoPct = TarifasDinamicasConfig.descuentoTraficoFluidoPct;
      nucleo = subtotalKm * (1.0 - descuentoPct / 100.0) + subtotalTiempo;
    }

    final minimoUrbano = minimoDesdeUmbralUrbanoRd ??
        TarifasTramosCalculo.minimoDesdeUmbralUrbanoPara(claveVehiculo);
    final minimoRd = TarifasTramosCalculo.resolverMinimoAplicado(
      km: km,
      minimoLocalRd: minimoLocalRd,
      minimoLargaDistanciaRd: minimoLocalRd,
      umbralLargaKm: double.infinity,
      minimoDesdeUmbralUrbano: minimoUrbano,
      umbralMinimoUrbanoKm: umbralMinimoUrbanoKm,
    );

    final antesMinimo = nucleo;
    if (nucleo < minimoRd) nucleo = minimoRd;

    final int minExtraEntero = minExtra.ceil().clamp(0, 999);

    final String severidadTrafico = traficoFluido
        ? 'fluido'
        : ratio < TarifasDinamicasConfig.ratioTaponModerado
            ? 'leve'
            : ratio < TarifasDinamicasConfig.ratioTaponFuerte
                ? 'moderado'
                : 'fuerte';

    return TarifaUrbanaTiempoResult(
      nucleoRd: double.parse(nucleo.toStringAsFixed(2)),
      desglose: <String, dynamic>{
        'modo': 'urbano_tiempo',
        'zonaUrbana': true,
        'distanciaKm': double.parse(km.toStringAsFixed(2)),
        'distanciaMedidaKm': double.parse(km.toStringAsFixed(2)),
        'baseRd': double.parse(baseRd.toStringAsFixed(2)),
        'porKm': porKmLocal,
        'subtotalKmRd': double.parse(subtotalKm.toStringAsFixed(2)),
        'porMinutoTrafico': porMinExtra,
        'porMinutoFluido': porMinFluido,
        'severidadTrafico': severidadTrafico,
        'minutosSinTrafico': minLibre.ceil(),
        'minutosConTrafico': minTraf.ceil(),
        'minutosExtraTapon': minExtraEntero,
        'ratioTrafico': double.parse(ratio.toStringAsFixed(3)),
        'subtotalTiempoBaseRd':
            double.parse(subtotalTiempoBase.toStringAsFixed(2)),
        'subtotalTiempoExtraRd':
            double.parse(subtotalTiempoExtra.toStringAsFixed(2)),
        'subtotalTiempoRd': double.parse(subtotalTiempo.toStringAsFixed(2)),
        'traficoFluido': traficoFluido,
        'descuentoTraficoFluidoPct':
            traficoFluido ? descuentoPct : 0.0,
        'antesDescuentoFluidoRd':
            double.parse(antesDescuento.toStringAsFixed(2)),
        'minimoAplicadoRd': double.parse(minimoRd.toStringAsFixed(2)),
        'minimoForzado': nucleo > antesMinimo + 1e-6,
        'esLargaDistancia': false,
        'nucleoRd': double.parse(nucleo.toStringAsFixed(2)),
      },
    );
  }
}
