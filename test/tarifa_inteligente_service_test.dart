import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/servicios/tarifa_inteligente_service.dart';

void main() {
  // Valle tarde 14:00 RD (UTC-4 → 18:00 UTC)
  final DateTime valleUtc = DateTime.utc(2026, 9, 17, 18, 0);

  test('aeropuerto SDQ carro ~1099 desde nucleo 667', () {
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
    expect(res.precioRd, greaterThan(1040));
    expect(res.precioRd, lessThan(1180));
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
    expect(res.precioRd, greaterThan(1850));
    expect(res.precioRd, lessThan(2050));
  });

  test('franja pico sube mas que valle', () {
    final picoUtc = DateTime.utc(2026, 9, 17, 12, 0); // 08:00 RD
    final valleRes = TarifaInteligenteService.aplicar(
      precioRd: 667,
      distanciaKm: 28,
      claveVehiculo: 'Carro',
      momentoRd: valleUtc,
      latDestino: 18.4297,
      lonDestino: -69.6689,
    );
    final picoRes = TarifaInteligenteService.aplicar(
      precioRd: 667,
      distanciaKm: 28,
      claveVehiculo: 'Carro',
      momentoRd: picoUtc,
      latDestino: 18.4297,
      lonDestino: -69.6689,
    );
    expect(picoRes.precioRd, greaterThan(valleRes.precioRd));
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
