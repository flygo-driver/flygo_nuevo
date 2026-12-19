import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/recargo_condiciones_cotizacion.dart';
import 'package:flygo_nuevo/servicios/tarifa_demanda_service.dart';

void main() {
  const recargoBase = RecargoCondicionesCotizacion(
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
    ratioTrafico: 1.0,
    modoRecargo: 'demanda_unificada',
  );

  test('valle claro sin recargos mantiene precio base', () {
    final res = TarifaDemandaService.aplicar(
      precioRd: 265,
      distanciaKm: 9,
      claveVehiculo: 'Carro',
      recargoBase: recargoBase,
      momentoRd: DateTime.utc(2026, 9, 17, 18, 0),
      latOrigen: 18.486,
      lonOrigen: -69.905,
      latDestino: 18.505,
      lonDestino: -70.025,
      urbanoTiempo: true,
    );
    expect(res.precioRd, lessThan(320));
    expect(res.precioRd, greaterThan(240));
    expect(res.contexto.factorHora, 1.0);
  });

  test('aeropuerto dia normal sube hacia referencia mercado', () {
    final res = TarifaDemandaService.aplicar(
      precioRd: 667,
      distanciaKm: 28,
      claveVehiculo: 'Carro',
      recargoBase: recargoBase,
      momentoRd: DateTime.utc(2026, 9, 17, 18, 0),
      latDestino: 18.4297,
      lonDestino: -69.6689,
    );
    expect(res.precioRd, greaterThan(1020));
    expect(res.precioRd, lessThan(1120));
  });

  test('lluvia y tapon suben mas que dia claro', () {
    final claro = TarifaDemandaService.aplicar(
      precioRd: 667,
      distanciaKm: 15,
      claveVehiculo: 'Carro',
      recargoBase: recargoBase,
      momentoRd: DateTime.utc(2026, 9, 17, 18, 0),
      latOrigen: 18.48,
      lonOrigen: -69.93,
      latDestino: 18.505,
      lonDestino: -70.025,
    );
    const malTiempo = RecargoCondicionesCotizacion(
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
      ratioTrafico: 1.45,
      modoRecargo: 'demanda_unificada',
    );
    final tormenta = TarifaDemandaService.aplicar(
      precioRd: 667,
      distanciaKm: 15,
      claveVehiculo: 'Carro',
      recargoBase: malTiempo,
      momentoRd: DateTime.utc(2026, 9, 17, 12, 0),
      latOrigen: 18.48,
      lonOrigen: -69.93,
      latDestino: 18.505,
      lonDestino: -70.025,
    );
    expect(tormenta.precioRd, greaterThan(claro.precioRd * 1.35));
    expect(tormenta.contexto.diaComplicado, isTrue);
  });

  test('minibus aeropuerto cerca referencia vehiculo grande', () {
    final res = TarifaDemandaService.aplicar(
      precioRd: 1100,
      distanciaKm: 28,
      claveVehiculo: 'Minibús',
      recargoBase: recargoBase,
      momentoRd: DateTime.utc(2026, 9, 17, 18, 0),
      latDestino: 18.4297,
      lonDestino: -69.6689,
      baseCarro: 50,
      porKmCarro: 22,
      baseVehiculo: 120,
      porKmVehiculo: 35,
    );
    expect(res.precioRd, greaterThan(1680));
    expect(res.precioRd, lessThan(1870));
  });
}
