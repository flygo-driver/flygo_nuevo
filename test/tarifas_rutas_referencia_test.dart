import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/recargo_condiciones_cotizacion.dart';
import 'package:flygo_nuevo/servicios/directions_service.dart';
import 'package:flygo_nuevo/servicios/recargo_condiciones_service.dart';
import 'package:flygo_nuevo/servicios/recargo_zona_dificil_service.dart';
import 'package:flygo_nuevo/servicios/tarifa_demanda_service.dart';
import 'package:flygo_nuevo/servicios/tarifa_inteligente_service.dart';
import 'package:flygo_nuevo/servicios/tarifa_urbana_tiempo.dart';

void main() {
  DirectionsResult ruta({
    required double km,
    required int minLibre,
    required int minTrafico,
  }) {
    return DirectionsResult(
      km: km,
      seconds: minLibre * 60,
      secondsInTraffic: minTrafico * 60,
    );
  }

  test('luperon a km 9 duarte dia claro cerca mercado 249-309', () {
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
      ratioTrafico: 1.08,
      minutosSinTrafico: 16,
      minutosConTrafico: 18,
      modoRecargo: 'demanda_unificada',
    );
    final urbano = TarifaUrbanaTiempo.calcular(
      directions: ruta(km: 9.0, minLibre: 16, minTrafico: 18),
      baseRd: 50,
      porKmLocal: 22,
      minimoLocalRd: 150,
      claveVehiculo: 'Carro',
    );
    final demanda = TarifaDemandaService.aplicar(
      precioRd: urbano.nucleoRd,
      distanciaKm: 9,
      claveVehiculo: 'Carro',
      recargoBase: recargoClaro,
      momentoRd: DateTime.utc(2026, 9, 17, 18, 0),
      latOrigen: 18.486,
      lonOrigen: -69.905,
      latDestino: 18.505,
      lonDestino: -70.025,
      urbanoTiempo: true,
    );
    expect(demanda.precioRd, greaterThanOrEqualTo(240));
    expect(demanda.precioRd, lessThanOrEqualTo(320));
    expect(demanda.contexto.aplicaZonaDificil, isFalse);
  });

  test('luperon a juan baron corto acerca minimo 200', () {
    final res = TarifaUrbanaTiempo.calcular(
      directions: ruta(km: 2.6, minLibre: 8, minTrafico: 11),
      baseRd: 50,
      porKmLocal: 22,
      minimoLocalRd: 150,
      claveVehiculo: 'Carro',
    );
    expect(res.nucleoRd, greaterThanOrEqualTo(200));
    expect(res.nucleoRd, lessThan(240));
  });

  test('alcarrizos con tapón y pico sube con recargos', () {
    final urbano = TarifaUrbanaTiempo.calcular(
      directions: ruta(km: 15, minLibre: 28, minTrafico: 42),
      baseRd: 50,
      porKmLocal: 22,
      minimoLocalRd: 150,
      claveVehiculo: 'Carro',
    );
    expect(urbano.nucleoRd, greaterThan(400));

    const baseRecargo = RecargoCondicionesCotizacion(
      horaPico: true,
      lluvia: true,
      tapon: true,
      pctHoraPico: 0,
      pctLluvia: 0,
      pctTapon: 0,
      pctTotal: 0,
      recargoRd: 0,
      precioAntesRecargoRd: 0,
      precioDespuesRecargoRd: 0,
      ratioTrafico: 1.5,
      modoRecargo: 'multiplicativo',
    );
    final conRecargo = RecargoCondicionesService.aplicar(
      base: baseRecargo,
      precioRd: urbano.nucleoRd,
      enZonaDificil: true,
    );
    final conZona = RecargoZonaDificilService.aplicar(
      precioRd: conRecargo.precioDespuesRecargoRd,
      recargo: conRecargo,
      distanciaKm: 15,
      latOrigen: 18.487,
      lonOrigen: -69.922,
      latDestino: 18.505,
      lonDestino: -70.025,
    );
    expect(conZona.precioRd, greaterThan(650));
    expect(conZona.precioRd, lessThan(900));
  });

  test('aeropuerto las americas con tarifa inteligente', () {
    final urbano = TarifaUrbanaTiempo.calcular(
      directions: ruta(km: 28, minLibre: 32, minTrafico: 38),
      baseRd: 50,
      porKmLocal: 22,
      minimoLocalRd: 150,
      claveVehiculo: 'Carro',
    );
    final inteligente = TarifaInteligenteService.aplicar(
      precioRd: urbano.nucleoRd,
      distanciaKm: 28,
      claveVehiculo: 'Carro',
      latDestino: 18.4297,
      lonDestino: -69.6689,
      baseCarro: 50,
      porKmCarro: 22,
      baseVehiculo: 50,
      porKmVehiculo: 22,
      incluirFactorDistancia: false,
    );
    expect(inteligente.precioRd, greaterThan(1020));
    expect(inteligente.precioRd, lessThan(1120));

    final minibus = TarifaInteligenteService.aplicar(
      precioRd: 120 + 28 * 35,
      distanciaKm: 28,
      claveVehiculo: 'Minibús',
      momentoRd: DateTime.utc(2026, 9, 17, 18, 0),
      latDestino: 18.4297,
      lonDestino: -69.6689,
      baseCarro: 50,
      porKmCarro: 22,
      baseVehiculo: 120,
      porKmVehiculo: 35,
    );
    expect(minibus.precioRd, greaterThan(1680));
    expect(minibus.precioRd, lessThan(1870));
  });
}
