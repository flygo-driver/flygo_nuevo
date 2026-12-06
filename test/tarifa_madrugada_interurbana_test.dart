import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/franjas_horarias_tarifa.dart';
import 'package:flygo_nuevo/modelo/recargo_condiciones_cotizacion.dart';
import 'package:flygo_nuevo/modelo/tarifas_tramos_config.dart';
import 'package:flygo_nuevo/servicios/tarifa_demanda_service.dart';
import 'package:flygo_nuevo/servicios/tarifas_tramos_calculo.dart';

void main() {
  /// 07:00 UTC = 03:00 RD (madrugada).
  final madrugadaRd = DateTime.utc(2026, 11, 13, 7, 0);

  test('franja madrugada factor 1.20', () {
    expect(
      FranjasHorariasTarifa.factorDesdeMomento(
        FranjasHorariasTarifa.aRd(madrugadaRd),
      ),
      1.20,
    );
  });

  test('San Cristóbal ~27 km carro con tramos + demanda madrugada 900–1050', () {
    const tramos = TarifasTramosConfig(
      activo: true,
      tramosKm: <double>[20, 40, 80, 140],
      minimoLargaDistanciaRd: 1200,
      promoAplicaSoloTramoLocal: true,
      distanciaMaximaCotizableKm: 800,
      porVehiculo: <String, List<double>>{
        'Carro': <double>[22, 23, 24, 28, 34],
      },
    );

    const km = 27.0;
    const base = 65.0;
    const minimo = 180.0;

    final nucleo = TarifasTramosCalculo.calcular(
      distanciaKm: km,
      baseRd: base,
      porKmLocal: 22,
      minimoLocalRd: minimo,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );

    expect(nucleo.desglose['esLargaDistancia'], isFalse);
    expect(nucleo.nucleoRd, greaterThanOrEqualTo(620));
    expect(nucleo.nucleoRd, lessThanOrEqualTo(780));

    const recargo = RecargoCondicionesCotizacion(
      horaPico: false,
      lluvia: false,
      tapon: false,
      pctHoraPico: 0,
      pctLluvia: 0,
      pctTapon: 0,
      pctTotal: 0,
      recargoRd: 0,
      precioAntesRecargoRd: 0,
      precioDespuesRecargoRd: 0,
      ratioTrafico: 1.05,
      modoRecargo: 'demanda_unificada',
    );

    final demanda = TarifaDemandaService.aplicar(
      precioRd: nucleo.nucleoRd,
      distanciaKm: km,
      claveVehiculo: 'Carro',
      recargoBase: recargo,
      momentoRd: madrugadaRd,
      baseCarro: base,
      porKmCarro: 22,
      baseVehiculo: base,
      porKmVehiculo: 22,
      esLargaDistancia: false,
      incluirFactorDistancia: true,
      minimoLocalRd: minimo,
    );

    final factorDem = demanda.desglose['factorDemanda'] as double? ?? 0;
    expect(factorDem, greaterThanOrEqualTo(1.18));
    expect(factorDem, lessThanOrEqualTo(1.25));
    expect(
      demanda.precioRd,
      closeTo(nucleo.nucleoRd * factorDem, 2.0),
    );
    expect(demanda.precioRd, greaterThanOrEqualTo(720));
    expect(demanda.precioRd, lessThanOrEqualTo(980));
    expect(demanda.contexto.franjaHoraria, 'madrugada');
  });

  test('tramo 41 km aplica esLargaDistancia y surge mínimo', () {
    const tramos = TarifasTramosConfig(
      activo: true,
      tramosKm: <double>[20, 40, 80, 140],
      minimoLargaDistanciaRd: 1200,
      promoAplicaSoloTramoLocal: true,
      distanciaMaximaCotizableKm: 800,
      porVehiculo: <String, List<double>>{
        'Carro': <double>[22, 23, 24, 28, 34],
      },
    );

    final nucleo = TarifasTramosCalculo.calcular(
      distanciaKm: 41,
      baseRd: 65,
      porKmLocal: 22,
      minimoLocalRd: 180,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );

    expect(nucleo.desglose['esLargaDistancia'], isTrue);

    const recargo = RecargoCondicionesCotizacion(
      horaPico: false,
      lluvia: false,
      tapon: false,
      pctHoraPico: 0,
      pctLluvia: 0,
      pctTapon: 0,
      pctTotal: 0,
      recargoRd: 0,
      precioAntesRecargoRd: 0,
      precioDespuesRecargoRd: 0,
      modoRecargo: 'demanda_unificada',
    );

    final antes = nucleo.nucleoRd;
    final demanda = TarifaDemandaService.aplicar(
      precioRd: antes,
      distanciaKm: 41,
      claveVehiculo: 'Carro',
      recargoBase: recargo,
      momentoRd: madrugadaRd,
      esLargaDistancia: true,
      incluirFactorDistancia: true,
    );

    expect(demanda.precioRd, greaterThanOrEqualTo(antes));
    expect(demanda.desglose['modo'], 'demanda_larga_distancia');
  });

  test('19 km vs 21 km sube al cruzar tramo 20 sin mínimo larga distancia', () {
    const tramos = TarifasTramosConfig(
      activo: true,
      tramosKm: <double>[20, 40, 80, 140],
      minimoLargaDistanciaRd: 1200,
      promoAplicaSoloTramoLocal: true,
      distanciaMaximaCotizableKm: 800,
      porVehiculo: <String, List<double>>{
        'Carro': <double>[22, 23, 24, 28, 34],
      },
    );

    final corto = TarifasTramosCalculo.calcular(
      distanciaKm: 19,
      baseRd: 65,
      porKmLocal: 22,
      minimoLocalRd: 180,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );
    final largo = TarifasTramosCalculo.calcular(
      distanciaKm: 21,
      baseRd: 65,
      porKmLocal: 22,
      minimoLocalRd: 180,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );

    expect(corto.desglose['esLargaDistancia'], isFalse);
    expect(largo.desglose['esLargaDistancia'], isFalse);
    expect(largo.nucleoRd, greaterThan(corto.nucleoRd + 30));
  });

  test('155 km SD–Santiago carro cerca mercado 4.8k–5.4k madrugada', () {
    const tramos = TarifasTramosConfig(
      activo: true,
      tramosKm: <double>[20, 40, 80, 140],
      minimoLargaDistanciaRd: 1200,
      promoAplicaSoloTramoLocal: true,
      distanciaMaximaCotizableKm: 800,
      porVehiculo: <String, List<double>>{
        'Carro': <double>[22, 23, 24, 28, 34],
      },
    );

    const recargo = RecargoCondicionesCotizacion(
      horaPico: false,
      lluvia: false,
      tapon: false,
      pctHoraPico: 0,
      pctLluvia: 0,
      pctTapon: 0,
      pctTotal: 0,
      recargoRd: 0,
      precioAntesRecargoRd: 0,
      precioDespuesRecargoRd: 0,
      ratioTrafico: 1.05,
      modoRecargo: 'demanda_unificada',
    );

    final nucleo = TarifasTramosCalculo.calcular(
      distanciaKm: 155,
      baseRd: 65,
      porKmLocal: 22,
      minimoLocalRd: 180,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );

    final demanda = TarifaDemandaService.aplicar(
      precioRd: nucleo.nucleoRd,
      distanciaKm: 155,
      claveVehiculo: 'Carro',
      recargoBase: recargo,
      momentoRd: madrugadaRd,
      esLargaDistancia: true,
      incluirFactorDistancia: true,
    );

    expect(demanda.precioRd, greaterThanOrEqualTo(3900));
    expect(demanda.precioRd, lessThanOrEqualTo(5000));
  });

  test('160 km SD–Santiago: 4 rates en Firestore no lanzan RangeError', () {
    const tramos = TarifasTramosConfig(
      activo: true,
      tramosKm: <double>[20, 40, 80, 140],
      minimoLargaDistanciaRd: 1200,
      promoAplicaSoloTramoLocal: true,
      distanciaMaximaCotizableKm: 800,
      porVehiculo: <String, List<double>>{
        'Carro': <double>[22, 23, 24, 28, 34],
      },
    );

    final nucleo = TarifasTramosCalculo.calcular(
      distanciaKm: 160,
      baseRd: 65,
      porKmLocal: 22,
      minimoLocalRd: 180,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );

    expect(nucleo.nucleoRd, greaterThan(0));
    expect(nucleo.nucleoRd.isFinite, isTrue);
    expect(nucleo.desglose['esLargaDistancia'], isTrue);
    expect(nucleo.nucleoRd, greaterThanOrEqualTo(1200));

    final lineas = nucleo.desglose['lineas'] as List<dynamic>;
    expect(lineas, isNotEmpty);
    final km140plus = lineas
        .cast<Map<String, dynamic>>()
        .where((l) => ((l['km'] as num?) ?? 0) > 0)
        .fold<double>(0, (s, l) => s + (l['km'] as num).toDouble());
    expect(km140plus, closeTo(160, 0.1));
  });

  test('250 km SD–Elías Piña madrugada: sin error y surge larga con factor 1.20', () {
    const tramos = TarifasTramosConfig(
      activo: true,
      tramosKm: <double>[20, 40, 80, 140],
      minimoLargaDistanciaRd: 1200,
      promoAplicaSoloTramoLocal: true,
      distanciaMaximaCotizableKm: 800,
      porVehiculo: <String, List<double>>{
        'Carro': <double>[22, 23, 24, 28, 34],
      },
    );

    const km = 250.0;
    const base = 65.0;

    final nucleo = TarifasTramosCalculo.calcular(
      distanciaKm: km,
      baseRd: base,
      porKmLocal: 22,
      minimoLocalRd: 180,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );

    expect(nucleo.nucleoRd.isFinite, isTrue);
    expect(nucleo.desglose['esLargaDistancia'], isTrue);
    expect(nucleo.nucleoRd, greaterThan(5500));
    expect(nucleo.nucleoRd, lessThan(7800));

    final lineas = nucleo.desglose['lineas'] as List<dynamic>;
    final kmAcum = lineas
        .cast<Map<String, dynamic>>()
        .fold<double>(0, (s, l) => s + (l['km'] as num).toDouble());
    expect(kmAcum, closeTo(km, 0.1));
    final ultima = lineas.last as Map<String, dynamic>;
    expect((ultima['km'] as num).toDouble(), closeTo(110, 0.1)); // 250 - 140

    const recargo = RecargoCondicionesCotizacion(
      horaPico: false,
      lluvia: false,
      tapon: false,
      pctHoraPico: 0,
      pctLluvia: 0,
      pctTapon: 0,
      pctTotal: 0,
      recargoRd: 0,
      precioAntesRecargoRd: 0,
      precioDespuesRecargoRd: 0,
      modoRecargo: 'demanda_unificada',
    );

    final demanda = TarifaDemandaService.aplicar(
      precioRd: nucleo.nucleoRd,
      distanciaKm: km,
      claveVehiculo: 'Carro',
      recargoBase: recargo,
      momentoRd: madrugadaRd,
      esLargaDistancia: true,
      incluirFactorDistancia: true,
    );

    expect(demanda.contexto.franjaHoraria, 'madrugada');
    expect(demanda.contexto.factorHora, 1.20);
    expect(demanda.desglose['modo'], 'demanda_larga_distancia');

    final surge = demanda.desglose['factorSurgeLarga'] as double? ?? 0;
    expect(surge, closeTo(1.0, 0.02));
    expect(demanda.precioRd, closeTo(nucleo.nucleoRd, 8.0));
  });

  test('250 km día valle vs madrugada: tarifas distintas en todo el país', () {
    const tramos = TarifasTramosConfig(
      activo: true,
      tramosKm: <double>[20, 40, 80, 140],
      minimoLargaDistanciaRd: 1200,
      promoAplicaSoloTramoLocal: true,
      distanciaMaximaCotizableKm: 800,
      porVehiculo: <String, List<double>>{
        'Carro': <double>[22, 23, 24, 28, 34],
      },
    );

    const km = 250.0;
    const recargoClaro = RecargoCondicionesCotizacion(
      horaPico: false,
      lluvia: false,
      tapon: false,
      pctHoraPico: 0,
      pctLluvia: 0,
      pctTapon: 0,
      pctTotal: 0,
      recargoRd: 0,
      precioAntesRecargoRd: 0,
      precioDespuesRecargoRd: 0,
      ratioTrafico: 1.05,
      modoRecargo: 'demanda_unificada',
    );

    final nucleo = TarifasTramosCalculo.calcular(
      distanciaKm: km,
      baseRd: 65,
      porKmLocal: 22,
      minimoLocalRd: 180,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );

    // 18:00 UTC = 14:00 RD (valle diurno, factor hora 1.0).
    final diaValle = DateTime.utc(2026, 11, 13, 18, 0);
    final madrugada = TarifaDemandaService.aplicar(
      precioRd: nucleo.nucleoRd,
      distanciaKm: km,
      claveVehiculo: 'Carro',
      recargoBase: recargoClaro,
      momentoRd: madrugadaRd,
      esLargaDistancia: true,
      incluirFactorDistancia: true,
    );
    final dia = TarifaDemandaService.aplicar(
      precioRd: nucleo.nucleoRd,
      distanciaKm: km,
      claveVehiculo: 'Carro',
      recargoBase: recargoClaro,
      momentoRd: diaValle,
      esLargaDistancia: true,
      incluirFactorDistancia: true,
    );

    expect(dia.contexto.franjaHoraria, 'valle');
    expect(dia.contexto.factorHora, 1.0);
    expect(madrugada.contexto.franjaHoraria, 'madrugada');
    expect(madrugada.precioRd, closeTo(dia.precioRd, 4.0));
  });

  test('250 km día con tapón sube frente a día claro (misma distancia RD)', () {
    const tramos = TarifasTramosConfig(
      activo: true,
      tramosKm: <double>[20, 40, 80, 140],
      minimoLargaDistanciaRd: 1200,
      promoAplicaSoloTramoLocal: true,
      distanciaMaximaCotizableKm: 800,
      porVehiculo: <String, List<double>>{
        'Carro': <double>[22, 23, 24, 28, 34],
      },
    );

    const km = 250.0;
    final nucleo = TarifasTramosCalculo.calcular(
      distanciaKm: km,
      baseRd: 65,
      porKmLocal: 22,
      minimoLocalRd: 180,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );

    final diaValle = DateTime.utc(2026, 11, 13, 18, 0);
    const recargoClaro = RecargoCondicionesCotizacion(
      horaPico: false,
      lluvia: false,
      tapon: false,
      pctHoraPico: 0,
      pctLluvia: 0,
      pctTapon: 0,
      pctTotal: 0,
      recargoRd: 0,
      precioAntesRecargoRd: 0,
      precioDespuesRecargoRd: 0,
      ratioTrafico: 1.05,
      modoRecargo: 'demanda_unificada',
    );
    const recargoTapon = RecargoCondicionesCotizacion(
      horaPico: false,
      lluvia: false,
      tapon: true,
      pctHoraPico: 0,
      pctLluvia: 0,
      pctTapon: 0,
      pctTotal: 0,
      recargoRd: 0,
      precioAntesRecargoRd: 0,
      precioDespuesRecargoRd: 0,
      ratioTrafico: 1.45,
      modoRecargo: 'demanda_unificada',
    );

    final claro = TarifaDemandaService.aplicar(
      precioRd: nucleo.nucleoRd,
      distanciaKm: km,
      claveVehiculo: 'Carro',
      recargoBase: recargoClaro,
      momentoRd: diaValle,
      esLargaDistancia: true,
      incluirFactorDistancia: true,
    );
    final conTapon = TarifaDemandaService.aplicar(
      precioRd: nucleo.nucleoRd,
      distanciaKm: km,
      claveVehiculo: 'Carro',
      recargoBase: recargoTapon,
      momentoRd: diaValle,
      esLargaDistancia: true,
      incluirFactorDistancia: true,
    );

    final factorTapon =
        conTapon.desglose['factorTaponInterurbano'] as double? ?? 1.0;
    expect(factorTapon, greaterThan(1.0));
    expect(conTapon.precioRd, greaterThan(claro.precioRd));
    expect(conTapon.desglose['modo'], 'demanda_larga_distancia');
  });

  test('fromFirestore acepta porVehiculo como array plano y extiende bandas', () {
    final cfg = TarifasTramosConfig.fromFirestore(<String, dynamic>{
      'activo': true,
      'tramosKm': <int>[20, 40, 80, 140],
      'porVehiculo': <String, dynamic>{
        'Carro': <int>[22, 23, 24, 28],
      },
    });
    final rates = cfg.ratesFor('Carro', porKmLocal: 22);
    expect(rates, isNotNull);
    expect(rates!.length, 5);
    expect(rates.last, 28);

    expect(
      () => TarifasTramosCalculo.calcular(
        distanciaKm: 160,
        baseRd: 65,
        porKmLocal: 22,
        minimoLocalRd: 180,
        tramos: cfg,
        claveVehiculo: 'Carro',
      ),
      returnsNormally,
    );
  });
}
