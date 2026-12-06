import '../servicios/tarifas_dinamicas_config_service.dart';

/// Parámetros de tarifa dinámica (lluvia, tapón, hora pico, zona periférica).
/// Valores en vivo: `config/tarifas_dinamicas` (admin) con fallback en código.
abstract final class TarifasDinamicasConfig {
  static int get picoMananaInicioMin =>
      TarifasDinamicasConfigService.picoMananaInicioMin;
  static int get picoMananaFinMin =>
      TarifasDinamicasConfigService.picoMananaFinMin;
  static int get picoTardeInicioMin =>
      TarifasDinamicasConfigService.picoTardeInicioMin;
  static int get picoTardeFinMin =>
      TarifasDinamicasConfigService.picoTardeFinMin;

  static double get porMinutoFluidoCarro =>
      TarifasDinamicasConfigService.porMinutoFluidoCarro;
  static double get porMinutoLeveCarro =>
      TarifasDinamicasConfigService.porMinutoLeveCarro;
  static double get porMinutoModeradoCarro =>
      TarifasDinamicasConfigService.porMinutoModeradoCarro;
  static double get porMinutoFuerteCarro =>
      TarifasDinamicasConfigService.porMinutoFuerteCarro;
  static double get porMinutoFluidoMotor =>
      TarifasDinamicasConfigService.porMinutoFluidoMotor;
  static double get porMinutoLeveMotor =>
      TarifasDinamicasConfigService.porMinutoLeveMotor;
  static double get porMinutoModeradoMotor =>
      TarifasDinamicasConfigService.porMinutoModeradoMotor;
  static double get porMinutoFuerteMotor =>
      TarifasDinamicasConfigService.porMinutoFuerteMotor;

  static double get ratioTraficoFluidoMax =>
      TarifasDinamicasConfigService.ratioTraficoFluidoMax;
  static double get ratioPorMinutoLeve =>
      TarifasDinamicasConfigService.ratioPorMinutoLeve;
  static double get ratioTaponModerado =>
      TarifasDinamicasConfigService.ratioTaponModerado;
  static double get ratioTaponFuerte =>
      TarifasDinamicasConfigService.ratioTaponFuerte;
  static double get ratioTaponMinimoUrbano =>
      TarifasDinamicasConfigService.ratioTaponMinimoUrbano;
  static double get ratioTaponMinimo =>
      TarifasDinamicasConfigService.ratioTaponMinimo;

  static double get descuentoTraficoFluidoPct =>
      TarifasDinamicasConfigService.descuentoTraficoFluidoPct;
  static double get factorSinDirectionsUrbano =>
      TarifasDinamicasConfigService.factorSinDirectionsUrbano;

  static double get factorLluvia => TarifasDinamicasConfigService.factorLluvia;
  static double get factorHoraPico =>
      TarifasDinamicasConfigService.factorHoraPico;
  static double get factorTaponMultiplicativo =>
      TarifasDinamicasConfigService.factorTaponMultiplicativo;
  static double get factorPeriferiaTrafico =>
      TarifasDinamicasConfigService.factorPeriferiaTrafico;
  static double get factorMaximoUrbano =>
      TarifasDinamicasConfigService.factorMaximoUrbano;
  static double get factorMaximoUrbanoConZona =>
      TarifasDinamicasConfigService.factorMaximoUrbanoConZona;
  static double get factorMaximoMercadoUrbano =>
      TarifasDinamicasConfigService.factorMaximoMercadoUrbano;
  static double get factorMaximoMercadoConPremium =>
      TarifasDinamicasConfigService.factorMaximoMercadoConPremium;
  static double get factorSinergiaLluviaTapon =>
      TarifasDinamicasConfigService.factorSinergiaLluviaTapon;
  static double get factorMaximoDemandaUrbano =>
      TarifasDinamicasConfigService.factorMaximoDemandaUrbano;
  static double get factorMaximoDemandaPremium =>
      TarifasDinamicasConfigService.factorMaximoDemandaPremium;
  static double get factorMaximoDemandaConZona =>
      TarifasDinamicasConfigService.factorMaximoDemandaConZona;
  static double get factorMaximoDemandaExtremo =>
      TarifasDinamicasConfigService.factorMaximoDemandaExtremo;
  static double get factorMaximoDemandaLargaDistancia =>
      TarifasDinamicasConfigService.factorMaximoDemandaLargaDistancia;
  static double get factorZonaDificilMalTiempo =>
      TarifasDinamicasConfigService.factorZonaDificilMalTiempo;
  static double get kmMinimoZonaPeriferica =>
      TarifasDinamicasConfigService.kmMinimoZonaPeriferica;

  static double get pctLluviaAditivo =>
      TarifasDinamicasConfigService.pctLluviaAditivo;
  static double get pctHoraPicoAditivo =>
      TarifasDinamicasConfigService.pctHoraPicoAditivo;
  static double get pctMaximoAditivo =>
      TarifasDinamicasConfigService.pctMaximoAditivo;
  static double get precipitacionLluviaMm =>
      TarifasDinamicasConfigService.precipitacionLluviaMm;
  static bool get demandaAutomaticaActiva =>
      TarifasDinamicasConfigService.demandaAutomaticaActiva;

  static double porMinutoDesdeRatio({
    required double ratio,
    required String claveVehiculo,
  }) {
    final k = claveVehiculo.toLowerCase();
    final bool motor = k == 'motor';
    if (!ratio.isFinite || ratio < ratioPorMinutoLeve) {
      return motor ? porMinutoFluidoMotor : porMinutoFluidoCarro;
    }
    if (ratio < ratioTaponModerado) {
      return motor ? porMinutoLeveMotor : porMinutoLeveCarro;
    }
    if (ratio < ratioTaponFuerte) {
      return motor ? porMinutoModeradoMotor : porMinutoModeradoCarro;
    }
    return motor ? porMinutoFuerteMotor : porMinutoFuerteCarro;
  }

  static double pisoUrbanoCondicionesAdversas({
    required double km,
    required double minimoLocalRd,
    required bool condicionesAdversas,
    bool enZonaDificil = false,
  }) {
    if (!condicionesAdversas || !km.isFinite || km <= 0) return minimoLocalRd;

    if (km < 8) {
      return minimoLocalRd > 200 ? minimoLocalRd : 200;
    }
    if (km >= 8 && km <= 22) {
      if (enZonaDificil) {
        return minimoLocalRd > 520 ? minimoLocalRd : 520;
      }
      return minimoLocalRd > 320 ? minimoLocalRd : 320;
    }
    if (km > 22 && km < 40) {
      if (enZonaDificil) {
        return minimoLocalRd > 850 ? minimoLocalRd : 850;
      }
      return minimoLocalRd > 580 ? minimoLocalRd : 580;
    }
    return minimoLocalRd;
  }
}
