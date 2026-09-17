/// Parámetros de tarifa dinámica (lluvia, tapón, hora pico, zona periférica).
/// Valores por defecto en código; futuro: `config/tarifas_dinamicas` en Firestore.
abstract final class TarifasDinamicasConfig {
  /// Hora pico RD: mañana 7:30–9:00 y tarde 16:30–19:30.
  static const int picoMananaInicioMin = 7 * 60 + 30;
  static const int picoMananaFinMin = 9 * 60;
  static const int picoTardeInicioMin = 16 * 60 + 30;
  static const int picoTardeFinMin = 19 * 60 + 30;

  // —— RD$/min urbano por severidad de tráfico (carro) ——
  static const double porMinutoFluidoCarro = 2.4;
  static const double porMinutoLeveCarro = 3.2;
  static const double porMinutoModeradoCarro = 4.2;
  static const double porMinutoFuerteCarro = 5.2;

  static const double porMinutoFluidoMotor = 1.3;
  static const double porMinutoLeveMotor = 1.7;
  static const double porMinutoModeradoMotor = 2.2;
  static const double porMinutoFuerteMotor = 2.8;

  /// Por debajo de esto: tráfico fluido (−5% suave, no −7%).
  static const double ratioTraficoFluidoMax = 1.10;
  /// A partir de aquí sube RD$/min (tapón leve real, no ruido de Google).
  static const double ratioPorMinutoLeve = 1.12;
  static const double ratioTaponModerado = 1.22;
  static const double ratioTaponFuerte = 1.35;
  /// Para piso mínimo y recargos fuertes.
  static const double ratioTaponMinimo = 1.10;

  static const double descuentoTraficoFluidoPct = 5.0;

  /// Sin Google Directions en trayecto urbano: no subestimar (línea recta).
  static const double factorSinDirectionsUrbano = 1.28;

  // —— Recargo multiplicativo (urbano con minutos de tráfico) ——
  static const double factorLluvia = 1.12;
  static const double factorHoraPico = 1.08;
  /// Ligero: el tapón fuerte ya entra en RD$/min.
  static const double factorTaponMultiplicativo = 1.06;
  static const double factorPeriferiaTrafico = 1.12;
  static const double factorMaximoUrbano = 1.45;
  static const double factorMaximoUrbanoConZona = 1.58;

  /// Tope del factor mercado (hora × distancia × premium) antes de clase vehículo.
  static const double factorMaximoMercadoUrbano = 1.72;
  static const double factorMaximoMercadoConPremium = 1.85;

  /// Sinergia cuando varias condiciones adversas coinciden.
  static const double factorSinergiaDoble = 1.04;
  static const double factorSinergiaTriple = 1.06;
  static const double factorSinergiaLluviaTapon = 1.05;

  /// Topes del motor de demanda unificado.
  static const double factorMaximoDemandaUrbano = 1.92;
  static const double factorMaximoDemandaPremium = 2.05;
  static const double factorMaximoDemandaConZona = 2.12;
  static const double factorMaximoDemandaExtremo = 2.28;

  /// Zona periférica barrial en mal tiempo o tráfico real.
  static const double factorZonaDificilMalTiempo = 1.18;

  /// Trayecto ≥ este km en zona difícil con tráfico → recargo zona aunque no llueva.
  static const double kmMinimoZonaPeriferica = 10.0;

  // —— Recargo aditivo (sin modo urbano_tiempo: solo km) ——
  static const double pctLluviaAditivo = 18.0;
  static const double pctHoraPicoAditivo = 14.0;
  static const double pctMaximoAditivo = 55.0;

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

  /// Piso urbano cuando llueve, hay tapón o zona periférica con mal tiempo.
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
        return minimoLocalRd > 620 ? minimoLocalRd : 620;
      }
      return minimoLocalRd > 400 ? minimoLocalRd : 400;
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
