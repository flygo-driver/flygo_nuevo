import '../modelo/contexto_demanda_tarifa.dart';
import '../modelo/tarifa_modelo_nacional_rd.dart';
import '../modelo/tarifas_tramos_config.dart';
import '../modelo/franjas_horarias_tarifa.dart';
import '../modelo/recargo_condiciones_cotizacion.dart';
import '../modelo/tarifas_dinamicas_config.dart';
import 'tarifas_dinamicas_config_service.dart';
import '../modelo/zonas_dificiles_rd.dart';
import '../modelo/zonas_premium_rd.dart';
import 'recargo_zona_dificil_service.dart';
import 'tarifa_inteligente_service.dart';
import 'tarifa_mercado_rd_service.dart';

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

  /// Interurbano: el núcleo ya escala por tramos/km; no duplicar franja ni factor km aquí.
  /// Solo sube con pico real, lluvia y tapón Google.
  static ({double total, double tapon}) _factorSurgeLargaDistancia(
    ContextoDemandaTarifa ctx,
  ) {
    var factor = 1.0;
    if (ctx.horaPico) factor *= TarifasDinamicasConfig.factorHoraPico;
    if (ctx.lluvia) factor *= TarifasDinamicasConfig.factorLluvia;

    final factorTapon = factorTaponDesdeRatio(
      ctx.ratioTrafico,
      urbanoTiempo: false,
    );
    if (factorTapon > 1.0) factor *= factorTapon;

    final tope = TarifasDinamicasConfig.factorMaximoDemandaLargaDistancia;
    if (factor > tope) factor = tope;
    if (factor < 1.0) factor = 1.0;
    return (total: factor, tapon: factorTapon);
  }

  /// Tapón progresivo según ratio Google (solo tráfico real, no ruido 1.05–1.10).
  static double factorTaponDesdeRatio(double ratio, {bool urbanoTiempo = false}) {
    final double umbral = urbanoTiempo
        ? TarifasDinamicasConfig.ratioTaponMinimoUrbano
        : TarifasDinamicasConfig.ratioTaponMinimo;
    if (!ratio.isFinite || ratio < umbral) {
      return 1.0;
    }
    if (urbanoTiempo) {
      if (ratio < TarifasDinamicasConfig.ratioTaponModerado) return 1.03;
      if (ratio < TarifasDinamicasConfig.ratioTaponFuerte) return 1.06;
      return 1.09;
    }
    if (ratio < TarifasDinamicasConfig.ratioTaponModerado) return 1.06;
    if (ratio < TarifasDinamicasConfig.ratioTaponFuerte) return 1.12;
    if (ratio < 1.55) return 1.16;
    return 1.22;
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
    double distanciaKm = 0,
  }) {
    // Base accesible: solo sube con señales reales (pico, lluvia, tapón, zona).
    var factor = 1.0;

    // Madrugada/noche: factorHora; hora pico usa factorHoraPico (evita doble recargo).
    if (ctx.factorHora > 1.0 && !ctx.horaPico) {
      factor *= ctx.factorHora;
    }
    if (ctx.factorDistancia > 1.0) {
      factor *= ctx.factorDistancia;
    }

    if (ctx.zonaPremium != null) {
      factor *= TarifasDinamicasConfigService.factorPremiumZona(
        ctx.zonaPremium!.id,
        ctx.zonaPremium!.factor,
      );
    }

    if (ctx.horaPico) {
      factor *= TarifasDinamicasConfig.factorHoraPico;
    }
    if (ctx.lluvia) {
      factor *= TarifasDinamicasConfig.factorLluvia;
    }

    // urbano_tiempo ya cobra minutos extra; no volver a subir por tapón leve.
    if (!urbanoTiempo) {
      final double factorTapon = factorTaponDesdeRatio(
        ctx.ratioTrafico,
        urbanoTiempo: false,
      );
      if (factorTapon > 1.0) {
        factor *= factorTapon;
      }
    }

    final int minExtraZona = ((ctx.minutosConTrafico ?? 0) -
            (ctx.minutosSinTrafico ?? 0))
        .clamp(0, 999);
    final bool taponFuerte = ctx.ratioTrafico >=
            TarifasDinamicasConfig.ratioTaponFuerte &&
        minExtraZona >= 5;
    if (ctx.aplicaZonaDificil && (ctx.lluvia || taponFuerte)) {
      factor *= TarifasDinamicasConfig.factorZonaDificilMalTiempo;
    }

    if (ctx.lluvia && taponFuerte) {
      factor *= TarifasDinamicasConfig.factorSinergiaLluviaTapon;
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

    final comp = TarifaMercadoRdService.factorValleCompetitivo(
      ctx: ctx,
      urbanoTiempo: urbanoTiempo,
      distanciaKm: distanciaKm,
      factorDemandaAntesTope: factor,
    );
    if (comp < 1.0) factor *= comp;

    if (factor < 0.93) factor = 0.93;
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
    double minimoLocalRd = 200,
    /// Tope para motor interurbano: precio final carro (misma ruta/hora).
    double? precioReferenciaCarroLargaRd,
    /// Cortes km activos en la cotización (alinear umbral con tramos).
    List<double>? tramosKmCortes,
  }) {
    if (!TarifasDinamicasConfigService.demandaAutomaticaActiva) {
      return TarifaDemandaResult(
        precioRd: precioRd,
        precioAntesRd: precioRd,
        factorTotal: 1.0,
        contexto: construirContexto(
          recargo: recargoBase,
          distanciaKm: distanciaKm,
          momentoRd: momentoRd,
          latOrigen: latOrigen,
          lonOrigen: lonOrigen,
          latDestino: latDestino,
          lonDestino: lonDestino,
          subtipoTurismo: subtipoTurismo,
          incluirFactorDistancia: incluirFactorDistancia,
        ),
        desglose: const <String, dynamic>{
          'activo': false,
          'motivo': 'demanda_automatica_desactivada',
        },
        recargo: recargoBase,
      );
    }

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

    final List<double> cortesDemanda = tramosKmCortes != null &&
            tramosKmCortes.isNotEmpty
        ? tramosKmCortes
        : TarifasTramosConfig.tramosKmDefault;
    final bool modoInterurbanoDemanda = esLargaDistancia ||
        (!urbanoTiempo &&
            distanciaKm >
                TarifasTramosConfig.umbralInterurbanoKm(cortesDemanda));

    if (modoInterurbanoDemanda) {
      final ctx = construirContexto(
        recargo: recargoBase,
        distanciaKm: distanciaKm,
        momentoRd: momentoRd,
        latOrigen: latOrigen,
        lonOrigen: lonOrigen,
        latDestino: latDestino,
        lonDestino: lonDestino,
        subtipoTurismo: subtipoTurismo,
        incluirFactorDistancia: false,
      );
      final surgeLarga = _factorSurgeLargaDistancia(ctx);
      final factorSurgeLarga = surgeLarga.total;
      final precioConSurge = precioRd * factorSurgeLarga;
      final soloClase = TarifaInteligenteService.aplicar(
        precioRd: precioConSurge,
        distanciaKm: distanciaKm,
        claveVehiculo: claveVehiculo,
        esLargaDistancia: true,
        baseCarro: baseCarro,
        porKmCarro: porKmCarro,
        baseVehiculo: baseVehiculo,
        porKmVehiculo: porKmVehiculo,
      );
      var precioFinalLarga = soloClase.precioRd;
      final claveNorm =
          TarifasTramosConfig.normalizarClaveVehiculo(claveVehiculo);
      if (precioReferenciaCarroLargaRd != null &&
          precioReferenciaCarroLargaRd.isFinite &&
          precioReferenciaCarroLargaRd > 0) {
        final ratioTope = TarifaModeloNacionalRd
                .ratioTopeFinalVsCarroInterurbano[claveNorm] ??
            TarifaModeloNacionalRd.ratioTopeFinalVsCarroInterurbano[
                claveNorm.toLowerCase()];
        if (ratioTope != null && ratioTope.isFinite && ratioTope > 0) {
          final tope = precioReferenciaCarroLargaRd * ratioTope;
          if (precioFinalLarga > tope + 0.5) {
            precioFinalLarga = double.parse(tope.toStringAsFixed(2));
          }
        }
      }

      return TarifaDemandaResult(
        precioRd: precioFinalLarga,
        precioAntesRd: double.parse(precioRd.toStringAsFixed(2)),
        factorTotal: double.parse(
          (precioFinalLarga / precioRd).toStringAsFixed(3),
        ),
        contexto: ctx,
        desglose: <String, dynamic>{
          ...soloClase.desglose,
          'activo': true,
          'modo': 'demanda_larga_distancia',
          'factorSurgeLarga': factorSurgeLarga,
          'factorHora': ctx.factorHora,
          'factorTaponInterurbano': surgeLarga.tapon,
          'franjaHoraria': ctx.franjaHoraria,
          if (precioReferenciaCarroLargaRd != null)
            'precioTopeCarroLargaRd': precioReferenciaCarroLargaRd,
          if (precioFinalLarga < soloClase.precioRd - 0.5)
            'topeRatioVsCarroAplicado': true,
        },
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

    final factorDemanda = factorDemandaUnificado(
      ctx,
      urbanoTiempo: urbanoTiempo,
      distanciaKm: distanciaKm,
    );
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
      minimoLocalRd: minimoLocalRd,
      urbanoTiempo: urbanoTiempo,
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
    bool urbanoTiempo = false,
  }) {
    var piso = minimoLocalRd;

    if (ctx.zonaPremium != null) {
      final double pisoCarro = TarifasDinamicasConfigService.pisoPremiumCarro(
        ctx.zonaPremium!.id,
        ctx.zonaPremium!.pisoCarroRd,
      );
      if (pisoCarro > 0) {
        piso = pisoCarro * factorClase;
      }
    }

    // urbano_tiempo ya cobra tapón en minutos; pisos adversos solo sin ese modo.
    if (urbanoTiempo) {
      if (precioFinal < piso) return piso;
      return precioFinal;
    }

    final int minExtra = ((ctx.minutosConTrafico ?? 0) - (ctx.minutosSinTrafico ?? 0))
        .clamp(0, 999);
    final bool taponReal = ctx.lluvia ||
        (ctx.ratioTrafico >= TarifasDinamicasConfig.ratioTaponFuerte &&
            minExtra >= 5);
    if (taponReal) {
      final pisoAdverso = TarifasDinamicasConfig.pisoUrbanoCondicionesAdversas(
        km: distanciaKm,
        minimoLocalRd: minimoLocalRd,
        condicionesAdversas: true,
        enZonaDificil: ctx.aplicaZonaDificil,
      );
      piso = pisoAdverso * factorClase;
      if (ctx.zonaPremium != null && factorClase > 0) {
        final double pisoPremium =
            TarifasDinamicasConfigService.pisoPremiumCarro(
                  ctx.zonaPremium!.id,
                  ctx.zonaPremium!.pisoCarroRd,
                ) *
                factorClase;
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
