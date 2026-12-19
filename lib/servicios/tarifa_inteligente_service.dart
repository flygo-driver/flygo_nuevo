import '../modelo/franjas_horarias_tarifa.dart';
import '../modelo/tarifas_dinamicas_config.dart';
import 'recargo_condiciones_service.dart';
import 'tarifas_dinamicas_config_service.dart';
import '../modelo/tarifas_tramos_config.dart';
import '../modelo/zonas_premium_rd.dart';

/// Ajuste de mercado por hora, distancia, zona premium y clase de vehículo.
class TarifaInteligenteResult {
  const TarifaInteligenteResult({
    required this.precioRd,
    required this.precioAntesRd,
    required this.factorTotal,
    required this.desglose,
  });

  final double precioRd;
  final double precioAntesRd;
  final double factorTotal;
  final Map<String, dynamic> desglose;
}

abstract final class TarifaInteligenteService {
  TarifaInteligenteService._();

  /// Factor Minibús / vehículo grande sobre carro en el mismo trayecto.
  static const Map<String, double> factorClaseVehiculo = <String, double>{
    'Carro': 1.0,
    'Jeepeta': 1.20,
    'Minivan': 1.40,
    'Minibús': 1.76,
    'AutobusGuagua': 2.05,
    'motor': 0.72,
    'carro': 1.0,
    'jeepeta': 1.20,
    'minivan': 1.40,
    'minibus': 1.76,
    'bus': 2.05,
  };

  static double factorDistanciaKm(double km) {
    if (!km.isFinite || km <= 0) return 1.0;
    // Sin urbano_tiempo: ajuste suave; tramos cubren el núcleo en interurbano.
    if (km < 15) return 1.0;
    if (km < 20) return 1.03;
    // 20–40 km: el núcleo ya escala por tramos; no duplicar aquí.
    if (km < 40) return 1.0;
    if (km < 80) return 1.06;
    return 1.04;
  }

  /// Ratio lineal base vehículo / carro (sin tráfico ni recargos).
  static double ratioLinealVehiculoVsCarro({
    required double distanciaKm,
    required String claveVehiculo,
    double baseCarro = 50,
    double porKmCarro = 22,
    double baseVehiculo = 50,
    double porKmVehiculo = 22,
  }) {
    final km = distanciaKm.isFinite && distanciaKm > 0 ? distanciaKm : 0.0;
    final carro = baseCarro + km * porKmCarro;
    if (carro <= 0) return 1.0;
    final vehiculo = baseVehiculo + km * porKmVehiculo;
    return vehiculo / carro;
  }

  static double factorClasePara(String claveVehiculo) {
    final norm = TarifasTramosConfig.normalizarClaveVehiculo(claveVehiculo);
    return factorClaseVehiculo[norm] ??
        factorClaseVehiculo[norm.toLowerCase()] ??
        factorClaseVehiculo['Carro']!;
  }

  static TarifaInteligenteResult aplicar({
    required double precioRd,
    required double distanciaKm,
    required String claveVehiculo,
    DateTime? momentoRd,
    double? latOrigen,
    double? lonOrigen,
    double? latDestino,
    double? lonDestino,
    String? subtipoTurismo,
    double baseCarro = 50,
    double porKmCarro = 22,
    double baseVehiculo = 50,
    double porKmVehiculo = 22,
    bool esLargaDistancia = false,
    /// Si ya se usó urbano_tiempo (km+min), no volver a subir por distancia.
    bool incluirFactorDistancia = true,
    /// Solo fallback SDQ con demanda off: franja [FranjasHorariasTarifa], sin lluvia/tapón.
    bool incluirFactorHorarioMercado = false,
  }) {
    if (!precioRd.isFinite || precioRd <= 0) {
      return TarifaInteligenteResult(
        precioRd: precioRd,
        precioAntesRd: precioRd,
        factorTotal: 1.0,
        desglose: const <String, dynamic>{'activo': false},
      );
    }

    // Interurbano largo: el núcleo ya viene de tramos por vehículo (Firestore).
    // No remapear con ratio lineal tarifas/general → evita motor > carro.
    if (esLargaDistancia) {
      return TarifaInteligenteResult(
        precioRd: double.parse(precioRd.toStringAsFixed(2)),
        precioAntesRd: double.parse(precioRd.toStringAsFixed(2)),
        factorTotal: 1.0,
        desglose: <String, dynamic>{
          'activo': true,
          'nucleoVehiculoSinRemapeo': true,
          'claveVehiculo':
              TarifasTramosConfig.normalizarClaveVehiculo(claveVehiculo),
        },
      );
    }

    final momento = momentoRd != null
        ? FranjasHorariasTarifa.aRd(momentoRd)
        : FranjasHorariasTarifa.ahoraRd();
    final factorHora = FranjasHorariasTarifa.factorDesdeMomento(momento);
    final factorKm =
        incluirFactorDistancia ? factorDistanciaKm(distanciaKm) : 1.0;

    final zonaPremium = ZonasPremiumRd.zonaEnTrayecto(
      latOrigen: latOrigen,
      lonOrigen: lonOrigen,
      latDestino: latDestino,
      lonDestino: lonDestino,
      subtipoTurismo: subtipoTurismo,
    );
    final factorZona = zonaPremium == null
        ? 1.0
        : TarifasDinamicasConfigService.factorPremiumZona(
            zonaPremium.id,
            zonaPremium.factor,
          );

    // Hora pico/lluvia van por demanda unificada; aquí solo zona premium + km suave.
    var factorMercado = factorKm * factorZona;
    final bool horaPicoFallback = incluirFactorHorarioMercado &&
        RecargoCondicionesService.esHoraPico(momento);
    if (incluirFactorHorarioMercado &&
        factorHora > 1.0 &&
        !horaPicoFallback) {
      factorMercado *= factorHora;
    }
    final double tope = zonaPremium != null
        ? TarifasDinamicasConfig.factorMaximoMercadoConPremium
        : TarifasDinamicasConfig.factorMaximoMercadoUrbano;
    if (factorMercado > tope) factorMercado = tope;

    final ratioBase = ratioLinealVehiculoVsCarro(
      distanciaKm: distanciaKm,
      claveVehiculo: claveVehiculo,
      baseCarro: baseCarro,
      porKmCarro: porKmCarro,
      baseVehiculo: baseVehiculo,
      porKmVehiculo: porKmVehiculo,
    );
    final precioComoCarro = precioRd / (ratioBase > 0 ? ratioBase : 1.0);
    final precioCarroMercado = precioComoCarro * factorMercado;

    final factorClase = factorClasePara(claveVehiculo);
    var precioFinal = precioCarroMercado * factorClase;

    if (zonaPremium != null && factorClase > 0) {
      final pisoCarro = TarifasDinamicasConfigService.pisoPremiumCarro(
        zonaPremium.id,
        zonaPremium.pisoCarroRd,
      );
      if (pisoCarro > 0) {
        final pisoVehiculo = pisoCarro * factorClase;
        if (precioFinal < pisoVehiculo) precioFinal = pisoVehiculo;
      }
    }

    final factorTotal = precioFinal / precioRd;

    return TarifaInteligenteResult(
      precioRd: double.parse(precioFinal.toStringAsFixed(2)),
      precioAntesRd: double.parse(precioRd.toStringAsFixed(2)),
      factorTotal: double.parse(factorTotal.toStringAsFixed(3)),
      desglose: <String, dynamic>{
        'activo': true,
        'franjaHoraria': FranjasHorariasTarifa.etiquetaDesdeMomento(momento),
        'factorHora': factorHora,
        'factorDistancia': factorKm,
        'factorDistanciaOmitido': !incluirFactorDistancia,
        'factorHorarioEnMercado': incluirFactorHorarioMercado &&
            factorHora > 1.0 &&
            !horaPicoFallback,
        'factorZonaPremium': factorZona,
        if (zonaPremium != null) 'zonaPremiumId': zonaPremium.id,
        if (zonaPremium != null) 'zonaPremiumNombre': zonaPremium.nombre,
        'factorMercado': double.parse(factorMercado.toStringAsFixed(3)),
        'factorClaseVehiculo': factorClase,
        'ratioLinealVehiculoVsCarro':
            double.parse(ratioBase.toStringAsFixed(3)),
        'precioComoCarroRd':
            double.parse(precioComoCarro.toStringAsFixed(2)),
        'precioCarroMercadoRd':
            double.parse(precioCarroMercado.toStringAsFixed(2)),
        'factorTotal': double.parse(factorTotal.toStringAsFixed(3)),
      },
    );
  }

  static TarifaInteligenteResult _soloClaseVehiculo({
    required double precioRd,
    required double distanciaKm,
    required String claveVehiculo,
    required double baseCarro,
    required double porKmCarro,
    required double baseVehiculo,
    required double porKmVehiculo,
  }) {
    final ratioBase = ratioLinealVehiculoVsCarro(
      distanciaKm: distanciaKm,
      claveVehiculo: claveVehiculo,
      baseCarro: baseCarro,
      porKmCarro: porKmCarro,
      baseVehiculo: baseVehiculo,
      porKmVehiculo: porKmVehiculo,
    );
    final precioComoCarro = precioRd / (ratioBase > 0 ? ratioBase : 1.0);
    final factorClase = factorClasePara(claveVehiculo);
    final precioFinal = precioComoCarro * factorClase;
    return TarifaInteligenteResult(
      precioRd: double.parse(precioFinal.toStringAsFixed(2)),
      precioAntesRd: double.parse(precioRd.toStringAsFixed(2)),
      factorTotal: double.parse((precioFinal / precioRd).toStringAsFixed(3)),
      desglose: <String, dynamic>{
        'activo': true,
        'soloClaseVehiculo': true,
        'factorClaseVehiculo': factorClase,
      },
    );
  }
}
