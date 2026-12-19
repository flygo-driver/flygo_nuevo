import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/franjas_horarias_tarifa.dart';
import 'package:flygo_nuevo/modelo/recargo_condiciones_cotizacion.dart';
import 'package:flygo_nuevo/modelo/tarifa_modelo_nacional_rd.dart';
import 'package:flygo_nuevo/modelo/tarifas_tramos_config.dart';
import 'package:flygo_nuevo/servicios/tarifa_demanda_service.dart';
import 'package:flygo_nuevo/servicios/tarifas_tramos_calculo.dart';

void main() {
  final tramosNacional = TarifasTramosConfig.defaultsPrueba().copyWithActivo(
    true,
    tramosKm: TarifaModeloNacionalRd.tramosKm,
  );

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

  /// 18:00 UTC = 14:00 RD (valle).
  final valleRd = DateTime.utc(2026, 11, 14, 18, 0);
  /// 07:00 UTC = 03:00 RD (madrugada).
  final madrugadaRd = DateTime.utc(2026, 11, 14, 7, 0);

  double cotizarCarro({
    required double km,
    required DateTime momento,
  }) {
    final nucleo = TarifasTramosCalculo.calcular(
      distanciaKm: km,
      baseRd: TarifaModeloNacionalRd.baseCarroRd,
      porKmLocal: TarifaModeloNacionalRd.porKmCarro.first,
      minimoLocalRd: 180,
      tramos: tramosNacional,
      claveVehiculo: 'Carro',
    );
    final d = TarifaDemandaService.aplicar(
      precioRd: nucleo.nucleoRd,
      distanciaKm: km,
      claveVehiculo: 'Carro',
      recargoBase: recargoClaro,
      momentoRd: momento,
      baseCarro: TarifaModeloNacionalRd.baseCarroRd,
      porKmCarro: 27,
      esLargaDistancia: km > 50,
      incluirFactorDistancia: true,
    );
    return d.precioRd;
  }

  double cotizarMotor({
    required double km,
    required DateTime momento,
    double? topeCarro,
  }) {
    final nucleo = TarifasTramosCalculo.calcular(
      distanciaKm: km,
      baseRd: TarifaModeloNacionalRd.baseMotorRd,
      porKmLocal: TarifaModeloNacionalRd.porKmMotor.first,
      minimoLocalRd: 80,
      tramos: tramosNacional,
      claveVehiculo: 'motor',
    );
    final d = TarifaDemandaService.aplicar(
      precioRd: nucleo.nucleoRd,
      distanciaKm: km,
      claveVehiculo: 'motor',
      recargoBase: recargoClaro,
      momentoRd: momento,
      baseCarro: TarifaModeloNacionalRd.baseCarroRd,
      porKmCarro: 27,
      baseVehiculo: TarifaModeloNacionalRd.baseMotorRd,
      porKmVehiculo: 14,
      esLargaDistancia: km > 50,
      incluirFactorDistancia: true,
      precioReferenciaCarroLargaRd: topeCarro,
    );
    return d.precioRd;
  }

  test('núcleo nacional: misma distancia mismo precio sin importar ciudad', () {
    const km = 100.0;
    final a = TarifasTramosCalculo.calcular(
      distanciaKm: km,
      baseRd: 55,
      porKmLocal: 27,
      minimoLocalRd: 180,
      tramos: tramosNacional,
      claveVehiculo: 'Carro',
    );
    final b = TarifasTramosCalculo.calcular(
      distanciaKm: km,
      baseRd: 55,
      porKmLocal: 27,
      minimoLocalRd: 180,
      tramos: tramosNacional,
      claveVehiculo: 'Carro',
    );
    expect(a.nucleoRd, b.nucleoRd);
    final banda = TarifaModeloNacionalRd.bandaMercadoPrecioFinal(km);
    final valle = cotizarCarro(km: km, momento: valleRd);
    expect(valle, greaterThanOrEqualTo(banda.min * 0.85));
    expect(valle, lessThanOrEqualTo(banda.max * 1.15));
  });

  test('~70 km proporcional mercado (ej. Santiago–Puerto Plata)', () {
    const km = 70.0;
    final precio = cotizarCarro(km: km, momento: valleRd);
    expect(precio, greaterThan(1800));
    expect(precio, lessThan(2800));
  });

  test('anclas Luperón: 25 km y 155 km en banda mercado', () {
    for (final entry in <double>[25, 65, 155]) {
      final banda = TarifaModeloNacionalRd.bandaMercadoPrecioFinal(entry);
      final precio = cotizarCarro(km: entry, momento: valleRd);
      expect(
        precio,
        greaterThanOrEqualTo(banda.min * 0.82),
        reason: 'km=$entry precio=$precio min=${banda.min}',
      );
      expect(
        precio,
        lessThanOrEqualTo(banda.max * 1.25),
        reason: 'km=$entry precio=$precio max=${banda.max}',
      );
    }
  });

  test('motor madrugada nunca supera carro misma ruta 155 km', () {
    const km = 155.0;
    final carro = cotizarCarro(km: km, momento: madrugadaRd);
    final motor = cotizarMotor(
      km: km,
      momento: madrugadaRd,
      topeCarro: carro,
    );
    expect(motor, lessThanOrEqualTo(carro + 0.01));
    expect(motor, lessThan(carro * 0.98));
  });

  TarifaDemandaResult demandaCarro({
    required double km,
    required RecargoCondicionesCotizacion recargo,
    required DateTime momento,
  }) {
    final nucleo = TarifasTramosCalculo.calcular(
      distanciaKm: km,
      baseRd: TarifaModeloNacionalRd.baseCarroRd,
      porKmLocal: 27,
      minimoLocalRd: 180,
      tramos: tramosNacional,
      claveVehiculo: 'Carro',
    );
    return TarifaDemandaService.aplicar(
      precioRd: nucleo.nucleoRd,
      distanciaKm: km,
      claveVehiculo: 'Carro',
      recargoBase: recargo,
      momentoRd: momento,
      baseCarro: TarifaModeloNacionalRd.baseCarroRd,
      porKmCarro: 27,
      esLargaDistancia: km > 50,
      incluirFactorDistancia: true,
      minimoLocalRd: 180,
    );
  }

  test('25 km (Luperón–Pedro Brand): lluvia y tapón suben sobre núcleo', () {
    const km = 25.0;
    final nucleo = TarifasTramosCalculo.calcular(
      distanciaKm: km,
      baseRd: TarifaModeloNacionalRd.baseCarroRd,
      porKmLocal: 27,
      minimoLocalRd: 180,
      tramos: tramosNacional,
      claveVehiculo: 'Carro',
    );

    final diaClaro = demandaCarro(
      km: km,
      recargo: recargoClaro,
      momento: valleRd,
    );

    const malTiempo = RecargoCondicionesCotizacion(
      horaPico: false,
      lluvia: true,
      tapon: true,
      pctHoraPico: 0,
      pctLluvia: 0,
      pctTapon: 0,
      pctTotal: 0,
      recargoRd: 0,
      precioAntesRecargoRd: 0,
      precioDespuesRecargoRd: 0,
      ratioTrafico: 1.45,
      minutosSinTrafico: 28,
      minutosConTrafico: 52,
      modoRecargo: 'demanda_unificada',
    );

    final tormenta = demandaCarro(
      km: km,
      recargo: malTiempo,
      momento: valleRd,
    );

    // Núcleo tramos = base; demanda se multiplica encima (no lo pisa).
    expect(diaClaro.precioAntesRd, closeTo(nucleo.nucleoRd, 2));
    expect(diaClaro.precioRd, greaterThanOrEqualTo(650));
    expect(diaClaro.precioRd, lessThanOrEqualTo(1050));

    final fDem = tormenta.desglose['factorDemanda'] as double? ?? 1.0;
    final fLluvia = TarifaDemandaService.factorDemandaUnificado(
      tormenta.contexto,
    );
    expect(tormenta.contexto.lluvia, isTrue);
    expect(fDem, greaterThan(1.2));
    expect(tormenta.precioRd, greaterThan(diaClaro.precioRd * 1.35));
    expect(tormenta.precioRd, greaterThan(1050));
    expect(fLluvia, closeTo(fDem, 0.05));
  });

  test('155 km larga: lluvia y tapón aplican factorSurgeLarga', () {
    const recargoLluvia = RecargoCondicionesCotizacion(
      horaPico: false,
      lluvia: true,
      tapon: true,
      pctHoraPico: 0,
      pctLluvia: 0,
      pctTapon: 0,
      pctTotal: 0,
      recargoRd: 0,
      precioAntesRecargoRd: 0,
      precioDespuesRecargoRd: 0,
      ratioTrafico: 1.42,
      modoRecargo: 'demanda_unificada',
    );
    final claro = demandaCarro(km: 155, recargo: recargoClaro, momento: valleRd);
    final lluvia = demandaCarro(
      km: 155,
      recargo: recargoLluvia,
      momento: valleRd,
    );
    expect(lluvia.desglose['modo'], 'demanda_larga_distancia');
    final surge = lluvia.desglose['factorSurgeLarga'] as double? ?? 1.0;
    expect(surge, greaterThan(1.12));
    expect(lluvia.precioRd, greaterThan(claro.precioRd));
    expect(
      lluvia.precioRd,
      closeTo(claro.precioAntesRd * surge, 12.0),
    );
  });

  test('230 km con activo false en admin: igual usa bandas si hay rates', () {
    const km = 230.0;
    final adminOff = TarifasTramosConfig(
      activo: false,
      tramosKm: TarifaModeloNacionalRd.tramosKm,
      minimoLargaDistanciaRd: 1200,
      promoAplicaSoloTramoLocal: true,
      distanciaMaximaCotizableKm: 800,
      porVehiculo: <String, List<double>>{
        'Carro': TarifaModeloNacionalRd.porKmCarro,
      },
    );
    final r = TarifasTramosCalculo.calcular(
      distanciaKm: km,
      baseRd: 55,
      porKmLocal: 27,
      minimoLocalRd: 180,
      tramos: adminOff,
      claveVehiculo: 'Carro',
    );
    expect(r.desglose['modo'], 'tramos');
    expect(r.nucleoRd, lessThan(6100));
  });

  test('283 km madrugada claro: carro no debe pegar al tope ~10.4k', () {
    /// 06:59 UTC = 02:59 RD (captura de pantalla usuario).
    final madrugada259 = DateTime.utc(2026, 11, 14, 6, 59);
    const km = 283.0;
    final nucleo = TarifasTramosCalculo.calcular(
      distanciaKm: km,
      baseRd: TarifaModeloNacionalRd.baseCarroRd,
      porKmLocal: 27,
      minimoLocalRd: 180,
      tramos: tramosNacional,
      claveVehiculo: 'Carro',
    );
    final d = TarifaDemandaService.aplicar(
      precioRd: nucleo.nucleoRd,
      distanciaKm: km,
      claveVehiculo: 'Carro',
      recargoBase: recargoClaro,
      momentoRd: madrugada259,
      baseCarro: 55,
      porKmCarro: 27,
      esLargaDistancia: true,
    );
    final surge = d.desglose['factorSurgeLarga'] as double? ?? 1.0;
    expect(surge, lessThan(1.15));
    expect(d.precioRd, lessThan(8500));
    expect(d.precioRd, greaterThan(7000));
  });

  test('230 km Dajabón: guagua y minibús no duplican carro en núcleo', () {
    const km = 230.0;
    final tramos = tramosNacional;
    final carro = TarifasTramosCalculo.calcular(
      distanciaKm: km,
      baseRd: TarifaModeloNacionalRd.baseCarroRd,
      porKmLocal: 27,
      minimoLocalRd: 180,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );
    final mini = TarifasTramosCalculo.calcular(
      distanciaKm: km,
      baseRd: 85,
      porKmLocal: 32,
      minimoLocalRd: 280,
      tramos: tramos,
      claveVehiculo: 'Minibús',
    );
    final guagua = TarifasTramosCalculo.calcular(
      distanciaKm: km,
      baseRd: 95,
      porKmLocal: 34,
      minimoLocalRd: 320,
      tramos: tramos,
      claveVehiculo: 'AutobusGuagua',
    );
    expect(mini.nucleoRd, lessThan(carro.nucleoRd * 1.36));
    expect(guagua.nucleoRd, lessThan(carro.nucleoRd * 1.5));
    expect(mini.nucleoRd, greaterThan(carro.nucleoRd * 1.15));
    expect(guagua.nucleoRd, lessThan(11000));
    expect(mini.nucleoRd, lessThan(9500));
  });

  test('230 km Dajabón: tramos activos no usan lineal 27×km (evita ~9876)', () {
    const km = 230.0;
    final activos = TarifasTramosConfig.defaultsPrueba().copyWithActivo(
      true,
      tramosKm: TarifaModeloNacionalRd.tramosKm,
    );
    final inactivos = TarifasTramosConfig.inactiva();

    final conTramos = TarifasTramosCalculo.calcular(
      distanciaKm: km,
      baseRd: 55,
      porKmLocal: 27,
      minimoLocalRd: 180,
      tramos: activos,
      claveVehiculo: 'Carro',
    );
    final lineal = TarifasTramosCalculo.calcular(
      distanciaKm: km,
      baseRd: 55,
      porKmLocal: 27,
      minimoLocalRd: 180,
      tramos: inactivos,
      claveVehiculo: 'Carro',
    );

    expect(conTramos.desglose['modo'], 'tramos');
    expect(lineal.desglose['modo'], isNot('tramos'));
    expect(lineal.nucleoRd, closeTo(6265, 1));
    expect(conTramos.nucleoRd, lessThan(6100));
    expect(conTramos.nucleoRd, greaterThan(5600));

    final valle = demandaCarro(
      km: km,
      recargo: recargoClaro,
      momento: valleRd,
    );
    expect(valle.precioRd, lessThan(7500));
    expect(valle.precioRd, greaterThan(5800));
    expect(valle.precioRd, lessThan(lineal.nucleoRd * 1.2));
  });

  test('larga distancia a partir de 50 km (tramo nacional)', () {
    final corto = TarifasTramosCalculo.calcular(
      distanciaKm: 48,
      baseRd: 55,
      porKmLocal: 27,
      minimoLocalRd: 180,
      tramos: tramosNacional,
      claveVehiculo: 'Carro',
    );
    final largo = TarifasTramosCalculo.calcular(
      distanciaKm: 52,
      baseRd: 55,
      porKmLocal: 27,
      minimoLocalRd: 180,
      tramos: tramosNacional,
      claveVehiculo: 'Carro',
    );
    expect(corto.desglose['esLargaDistancia'], isFalse);
    expect(largo.desglose['esLargaDistancia'], isTrue);
  });
}

extension on TarifasTramosConfig {
  TarifasTramosConfig copyWithActivo(
    bool activo, {
    List<double>? tramosKm,
  }) =>
      TarifasTramosConfig(
        activo: activo,
        tramosKm: tramosKm ?? this.tramosKm,
        minimoLargaDistanciaRd: minimoLargaDistanciaRd,
        promoAplicaSoloTramoLocal: promoAplicaSoloTramoLocal,
        porVehiculo: porVehiculo,
        distanciaMaximaCotizableKm: distanciaMaximaCotizableKm,
      );
}