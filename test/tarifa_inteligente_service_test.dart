import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/recargo_condiciones_cotizacion.dart';
import 'package:flygo_nuevo/servicios/tarifa_demanda_service.dart';
import 'package:flygo_nuevo/servicios/tarifa_inteligente_service.dart';

void main() {
  // Valle tarde 14:00 RD (UTC-4 → 18:00 UTC)
  final DateTime valleUtc = DateTime.utc(2026, 9, 17, 18, 0);

  test('aeropuerto SDQ carro ~1055 piso desde nucleo 667', () {
    final res = TarifaInteligenteService.aplicar(
      precioRd: 667,
      distanciaKm: 28,
      claveVehiculo: 'Carro',
      momentoRd: valleUtc,
      latDestino: 18.4297,
      lonDestino: -69.6689,
      baseCarro: 50,
      porKmCarro: 22,
      baseVehiculo: 50,
      porKmVehiculo: 22,
    );
    expect(res.precioRd, greaterThan(1020));
    expect(res.precioRd, lessThan(1120));
  });

  test('aeropuerto SDQ minibus ~1940 desde nucleo 1100', () {
    final res = TarifaInteligenteService.aplicar(
      precioRd: 1100,
      distanciaKm: 28,
      claveVehiculo: 'Minibús',
      momentoRd: valleUtc,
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

  test('hora pico sube mas que valle en trayecto urbano', () {
    const valle = RecargoCondicionesCotizacion(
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
    const pico = RecargoCondicionesCotizacion(
      horaPico: true,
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
    final valleRes = TarifaDemandaService.aplicar(
      precioRd: 380,
      distanciaKm: 8,
      claveVehiculo: 'Carro',
      recargoBase: valle,
      momentoRd: DateTime.utc(2026, 9, 17, 18, 0),
      latOrigen: 18.48,
      lonOrigen: -69.93,
      latDestino: 18.47,
      lonDestino: -69.89,
      urbanoTiempo: true,
    );
    final picoRes = TarifaDemandaService.aplicar(
      precioRd: 380,
      distanciaKm: 8,
      claveVehiculo: 'Carro',
      recargoBase: pico,
      momentoRd: DateTime.utc(2026, 9, 17, 12, 0),
      latOrigen: 18.48,
      lonOrigen: -69.93,
      latDestino: 18.47,
      lonDestino: -69.89,
      urbanoTiempo: true,
    );
    expect(picoRes.precioRd, greaterThan(valleRes.precioRd * 1.08));
  });

  test('viaje corto sin premium no sube mucho', () {
    final res = TarifaInteligenteService.aplicar(
      precioRd: 200,
      distanciaKm: 2.5,
      claveVehiculo: 'Carro',
      momentoRd: valleUtc,
      latOrigen: 18.48,
      lonOrigen: -69.93,
      latDestino: 18.47,
      lonDestino: -69.89,
    );
    expect(res.precioRd, lessThan(250));
  });
}
