import '../modelo/contexto_demanda_tarifa.dart';
import '../modelo/franjas_horarias_tarifa.dart';
import '../modelo/recargo_condiciones_cotizacion.dart';
import '../modelo/tarifas_dinamicas_config.dart';
import '../modelo/zonas_dificiles_rd.dart';
import '../modelo/zonas_premium_rd.dart';
import 'recargo_zona_dificil_service.dart';
import 'tarifa_inteligente_service.dart';

/// Motor unificado de demanda: hora + distancia + lluvia + tapón + zonas + clase.
class TarifaDemandaResult {
  const TarifaDemandaResult({
    required this.precioRd,
    required this.precioAntesRd,
    required this.factorTotal,
    required this.contexto,
    required this.desglose,
    required this.recargo,
  });

  final double precioRd;
  final double precioAntesRd;
  final double factorTotal;
  final ContextoDemandaTarifa contexto;
  final Map<String, dynamic> desglose;
  final RecargoCondicionesCotizacion recargo;
}

abstract final class TarifaDemandaService {
  TarifaDemandaService._();

  /// Tapón progresivo según ratio Google (más fino que binario).
  static double factorTaponDesdeRatio(double ratio, {bool urbanoTiempo = false}) {
    if (!ratio.isFinite || ratio < TarifasDinamicasConfig.ratioTaponMinimo) {
      return 1.0;
    }
    if (urbanoTiempo) {
      if (ratio < TarifasDinamicasConfig.ratioTaponModerado) return 1.03;
      if (ratio < TarifasDinamicasConfig.ratioTaponFuerte) return 1.06;
      return 1.09;
    }
    if (ratio < TarifasDinamicasConfig.ratioTaponModerado) return 1.08;
    if (ratio < TarifasDinamicasConfig.ratioTaponFuerte) return 1.14;
    if (ratio < 1.55) return 1.20;
    return 1.26;
  }

  static ContextoDemandaTarifa construirContexto({
    required RecargoCondicionesCotizacion recargo,
    required double distanciaKm,
    DateTime? momentoRd,
    double? latOrigen,
    double? lonOrigen,
    double? latDestino,
    double? lonDestino,
    String? subtipoTurismo,
    bool incluirFactorDistancia = true,
  }) {
    final momento = momentoRd != null
        ? FranjasHorariasTarifa.aRd(momentoRd)
        : FranjasHorariasTarifa.ahoraRd();
    final zonaPremium = ZonasPremiumRd.zonaEnTrayecto(
      latOrigen: latOrigen,
      lonOrigen: lonOrigen,
      latDestino: latDestino,
      lonDestino: lonDestino,
      subtipoTurismo: subtipoTurismo,
    );
    final zonaDificil = ZonasDificilesRd.zonaEnTrayecto(
      latOrigen: latOrigen,
      lonOrigen: lonOrigen,
      latDestino: latDestino,
      lonDestino: lonDestino,
    );
    final aplicaZona = RecargoZonaDificilService.aplicaRecargoZona(
      recargo: recargo,
      distanciaKm: distanciaKm,
      zona: zonaDificil,
    );
    final factorKm = incluirFactorDistancia
        ? TarifaInteligenteService.factorDistanciaKm(distanciaKm)
        : 1.0;

    return ContextoDemandaTarifa(
      momentoRd: momento,
      franjaHoraria: FranjasHorariasTarifa.etiquetaDesdeMomento(momento),
      factorHora: FranjasHorariasTarifa.factorDesdeMomento(momento),
      factorDistancia: factorKm,
      lluvia: recargo.lluvia,
      horaPico: recargo.horaPico,
      tapon: recargo.tapon,
      ratioTrafico: recargo.ratioTrafico ?? 1.0,
      precipitacionMm: recargo.precipitacionMm,
      zonaPremium: zonaPremium,
      zonaDificil: zonaDificil,
      aplicaZonaDificil: aplicaZona,
      minutosSinTrafico: recargo.minutosSinTrafico,
      minutosConTrafico: recargo.minutosConTrafico,
    );
  }

  /// Factor total de demanda a partir de todas las señales del momento.
  static double factorDemandaUnificado(
    ContextoDemandaTarifa ctx, {
    bool urbanoTiempo = false,
  }) {
    var factor = ctx.factorHora * ctx.factorDistancia;

    if (ctx.zonaPremium != null) {
      factor *= ctx.zonaPremium!.factor;
    }

    if (ctx.lluvia) {
      factor *= TarifasDinamicasConfig.factorLluvia;
    }
    if (ctx.horaPico) {
      factor *= TarifasDinamicasConfig.factorHoraPico;
    }
    factor *= factorTaponDesdeRatio(
      ctx.ratioTrafico,
      urbanoTiempo: urbanoTiempo,
    );

    if (ctx.aplicaZonaDificil) {
      factor *= TarifasDinamicasConfig.factorZonaDificilMalTiempo;
    }

    // Sinergia: varias condiciones adversas a la vez.
    if (ctx.lluvia && ctx.tapon) {
      factor *= TarifasDinamicasConfig.factorSinergiaLluviaTapon;
    }
    if (ctx.condicionesAdversasActivas >= 3) {
      factor *= TarifasDinamicasConfig.factorSinergiaTriple;
    } else if (ctx.condicionesAdversasActivas >= 2) {
      factor *= TarifasDinamicasConfig.factorSinergiaDoble;
    }

    double tope = TarifasDinamicasConfig.factorMaximoDemandaUrbano;
    if (ctx.zonaPremium != null) {
      tope = TarifasDinamicasConfig.factorMaximoDemandaPremium;
    }
    if (ctx.aplicaZonaDificil) {
      tope = TarifasDinamicasConfig.factorMaximoDemandaConZona;
    }
    if (ctx.diaComplicado && ctx.zonaPremium != null) {
      tope = TarifasDinamicasConfig.factorMaximoDemandaExtremo;
    }

    if (factor > tope) factor = tope;
    if (factor < 1.0) factor = 1.0;
    return factor;
  }

  static TarifaDemandaResult aplicar({
    required double precioRd,
    required double distanciaKm,
    required String claveVehiculo,
    required RecargoCondicionesCotizacion recargoBase,
    double? latOrigen,
    double? lonOrigen,
    double? latDestino,
    double? lonDestino,
    String? subtipoTurismo,
    DateTime? momentoRd,
    double baseCarro = 50,
    double porKmCarro = 22,
    double baseVehiculo = 50,
    double porKmVehiculo = 22,
    bool esLargaDistancia = false,
    bool incluirFactorDistancia = true,
    bool urbanoTiempo = false,
  }) {
    if (!precioRd.isFinite || precioRd <= 0) {
      final ctx = construirContexto(
        recargo: recargoBase,
        distanciaKm: distanciaKm,
        momentoRd: momentoRd,
        latOrigen: latOrigen,
        lonOrigen: lonOrigen,
        latDestino: latDestino,
        lonDestino: lonDestino,
        subtipoTurismo: subtipoTurismo,
        incluirFactorDistancia: incluirFactorDistancia,
      );
      return TarifaDemandaResult(
        precioRd: precioRd,
        precioAntesRd: precioRd,
        factorTotal: 1.0,
        contexto: ctx,
        desglose: const <String, dynamic>{'activo': false},
        recargo: recargoBase,
      );
    }

    if (esLargaDistancia) {
      final soloClase = TarifaInteligenteService.aplicar(
        precioRd: precioRd,
        distanciaKm: distanciaKm,
        claveVehiculo: claveVehiculo,
        esLargaDistancia: true,
        baseCarro: baseCarro,
        porKmCarro: porKmCarro,
        baseVehiculo: baseVehiculo,
        porKmVehiculo: porKmVehiculo,
      );
      final ctx = construirContexto(
        recargo: recargoBase,
        distanciaKm: distanciaKm,
        momentoRd: momentoRd,
        incluirFactorDistancia: false,
      );
      return TarifaDemandaResult(
        precioRd: soloClase.precioRd,
        precioAntesRd: soloClase.precioAntesRd,
        factorTotal: soloClase.factorTotal,
        contexto: ctx,
        desglose: soloClase.desglose,
        recargo: recargoBase,
      );
    }

    final ctx = construirContexto(
      recargo: recargoBase,
      distanciaKm: distanciaKm,
      momentoRd: momentoRd,
      latOrigen: latOrigen,
      lonOrigen: lonOrigen,
      latDestino: latDestino,
      lonDestino: lonDestino,
      subtipoTurismo: subtipoTurismo,
      incluirFactorDistancia: incluirFactorDistancia,
    );

    final factorDemanda = factorDemandaUnificado(ctx, urbanoTiempo: urbanoTiempo);
    final ratioBase = TarifaInteligenteService.ratioLinealVehiculoVsCarro(
      distanciaKm: distanciaKm,
      claveVehiculo: claveVehiculo,
      baseCarro: baseCarro,
      porKmCarro: porKmCarro,
      baseVehiculo: baseVehiculo,
      porKmVehiculo: porKmVehiculo,
    );
    final precioComoCarro = precioRd / (ratioBase > 0 ? ratioBase : 1.0);
    final precioCarroDemanda = precioComoCarro * factorDemanda;
    final factorClase = TarifaInteligenteService.factorClasePara(claveVehiculo);
    var precioFinal = precioCarroDemanda * factorClase;

    precioFinal = _aplicarPisos(
      precioFinal: precioFinal,
      distanciaKm: distanciaKm,
      ctx: ctx,
      factorClase: factorClase,
      minimoLocalRd: 200,
    );

    final recargo = _recargoDesdeAplicacion(
      base: recargoBase,
      precioAntes: precioRd,
      precioDespues: precioFinal,
      factorDemanda: factorDemanda,
      factorClase: factorClase,
      ctx: ctx,
    );

    final factorTotal = precioFinal / precioRd;

    return TarifaDemandaResult(
      precioRd: double.parse(precioFinal.toStringAsFixed(2)),
      precioAntesRd: double.parse(precioRd.toStringAsFixed(2)),
      factorTotal: double.parse(factorTotal.toStringAsFixed(3)),
      contexto: ctx,
      recargo: recargo,
      desglose: <String, dynamic>{
        'activo': true,
        'modo': 'demanda_unificada',
        'franjaHoraria': ctx.franjaHoraria,
        'factorHora': ctx.factorHora,
        'factorDistancia': ctx.factorDistancia,
        'factorDistanciaOmitido': !incluirFactorDistancia,
        'lluvia': ctx.lluvia,
        'horaPico': ctx.horaPico,
        'tapon': ctx.tapon,
        'ratioTrafico': double.parse(ctx.ratioTrafico.toStringAsFixed(3)),
        'factorTapon': factorTaponDesdeRatio(
          ctx.ratioTrafico,
          urbanoTiempo: urbanoTiempo,
        ),
        'factorZonaPremium': ctx.zonaPremium?.factor ?? 1.0,
        if (ctx.zonaPremium != null) 'zonaPremiumId': ctx.zonaPremium!.id,
        if (ctx.zonaPremium != null)
          'zonaPremiumNombre': ctx.zonaPremium!.nombre,
        'zonaDificil': ctx.aplicaZonaDificil,
        if (ctx.zonaDificil != null) 'zonaDificilId': ctx.zonaDificil!.id,
        if (ctx.zonaDificil != null)
          'zonaDificilNombre': ctx.zonaDificil!.nombre,
        'condicionesAdversas': ctx.condicionesAdversasActivas,
        'diaComplicado': ctx.diaComplicado,
        'factorDemanda': double.parse(factorDemanda.toStringAsFixed(3)),
        'factorClaseVehiculo': factorClase,
        'precioComoCarroRd':
            double.parse(precioComoCarro.toStringAsFixed(2)),
        'factorTotal': double.parse(factorTotal.toStringAsFixed(3)),
      },
    );
  }

  static double _aplicarPisos({
    required double precioFinal,
    required double distanciaKm,
    required ContextoDemandaTarifa ctx,
    required double factorClase,
    required double minimoLocalRd,
  }) {
    var piso = minimoLocalRd;

    if (ctx.zonaPremium?.pisoCarroRd != null) {
      piso = ctx.zonaPremium!.pisoCarroRd! * factorClase;
    }

    final bool condicionesAdversas = ctx.lluvia ||
        ctx.tapon ||
        ctx.ratioTrafico >= TarifasDinamicasConfig.ratioTaponModerado;
    if (condicionesAdversas) {
      final pisoAdverso = TarifasDinamicasConfig.pisoUrbanoCondicionesAdversas(
        km: distanciaKm,
        minimoLocalRd: minimoLocalRd,
        condicionesAdversas: true,
        enZonaDificil: ctx.aplicaZonaDificil,
      );
      piso = pisoAdverso * factorClase;
      if (ctx.zonaPremium?.pisoCarroRd != null && factorClase > 0) {
        final pisoPremium = ctx.zonaPremium!.pisoCarroRd! * factorClase;
        if (pisoPremium > piso) piso = pisoPremium;
      }
    }

    if (precioFinal < piso) return piso;
    return precioFinal;
  }

  static RecargoCondicionesCotizacion _recargoDesdeAplicacion({
    required RecargoCondicionesCotizacion base,
    required double precioAntes,
    required double precioDespues,
    required double factorDemanda,
    required double factorClase,
    required ContextoDemandaTarifa ctx,
  }) {
    final recargo = precioDespues - precioAntes;
    final pct = factorDemanda > 1.0 ? (factorDemanda - 1.0) * 100.0 : 0.0;

    return RecargoCondicionesCotizacion(
      horaPico: base.horaPico,
      lluvia: base.lluvia,
      tapon: base.tapon,
      pctHoraPico: base.horaPico
          ? (TarifasDinamicasConfig.factorHoraPico - 1) * 100
          : 0,
      pctLluvia: base.lluvia
          ? (TarifasDinamicasConfig.factorLluvia - 1) * 100
          : 0,
      pctTapon: base.tapon
          ? (factorTaponDesdeRatio(ctx.ratioTrafico) - 1) * 100
          : 0,
      pctTotal: double.parse(pct.toStringAsFixed(1)),
      recargoRd: double.parse(recargo.toStringAsFixed(2)),
      precioAntesRecargoRd: double.parse(precioAntes.toStringAsFixed(2)),
      precioDespuesRecargoRd: double.parse(precioDespues.toStringAsFixed(2)),
      ratioTrafico: base.ratioTrafico,
      precipitacionMm: base.precipitacionMm,
      cotizadoEn: base.cotizadoEn,
      minutosSinTrafico: base.minutosSinTrafico,
      minutosConTrafico: base.minutosConTrafico,
      modoRecargo: 'demanda_unificada',
      factorMultiplicador: double.parse(factorDemanda.toStringAsFixed(3)),
      zonaDificil: ctx.aplicaZonaDificil,
      zonaDificilId: ctx.zonaDificil?.id,
      zonaDificilNombre: ctx.zonaDificil?.nombre,
      factorZonaDificil: ctx.aplicaZonaDificil
          ? TarifasDinamicasConfig.factorZonaDificilMalTiempo
          : 1.0,
      pctZonaDificil: ctx.aplicaZonaDificil
          ? (TarifasDinamicasConfig.factorZonaDificilMalTiempo - 1) * 100
          : 0,
    );
  }
}
