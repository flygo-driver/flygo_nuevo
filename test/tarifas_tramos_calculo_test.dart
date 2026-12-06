import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/tarifas_tramos_config.dart';
import 'package:flygo_nuevo/servicios/tarifas_tramos_calculo.dart';

void main() {
  final tramos = TarifasTramosConfig.defaultsPrueba().copyWithActivo(true);

  test('viaje local 12 km mantiene precio bajo', () {
    final r = TarifasTramosCalculo.calcular(
      distanciaKm: 12,
      baseRd: 50,
      porKmLocal: 22,
      minimoLocalRd: 150,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );
    // Nacional: 27 RD$/km en 0–20 (base test 50).
    expect(r.nucleoRd, 374);
    expect(r.desglose['esLargaDistancia'], false);
  });

  test('viaje corto bajo 2 km aplica minimo 150', () {
    final r = TarifasTramosCalculo.calcular(
      distanciaKm: 1.5,
      baseRd: 50,
      porKmLocal: 22,
      minimoLocalRd: 150,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );
    expect(r.nucleoRd, 150);
    expect(r.desglose['minimoAplicadoRd'], 150);
  });

  test('viaje desde 2 km aplica minimo 200', () {
    final r = TarifasTramosCalculo.calcular(
      distanciaKm: 2,
      baseRd: 50,
      porKmLocal: 22,
      minimoLocalRd: 150,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );
    expect(r.nucleoRd, 200);
    expect(r.desglose['minimoAplicadoRd'], 200);
  });

  test('viaje 3 km sube al minimo 200 si calculo queda bajo', () {
    final r = TarifasTramosCalculo.calcular(
      distanciaKm: 3,
      baseRd: 50,
      porKmLocal: 22,
      minimoLocalRd: 150,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );
    expect(r.nucleoRd, 200);
    expect(r.desglose['minimoAplicadoRd'], 200);
  });

  test('viaje 165 km aplica tramo 140+ sin tope artificial', () {
    final r = TarifasTramosCalculo.calcular(
      distanciaKm: 165,
      baseRd: 50,
      porKmLocal: 22,
      minimoLocalRd: 150,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );
    expect(r.desglose['esLargaDistancia'], true);
    expect(r.nucleoRd, greaterThan(4000));
    expect(r.nucleoRd, lessThan(6200));
    final lineas = r.desglose['lineas'] as List;
    expect(lineas.length, greaterThanOrEqualTo(4));
    final ultima = lineas.last as Map;
    expect((ultima['km'] as num).toDouble(), 65); // 165-100 (tramo 250+)
  });

  test('viaje 250 km sigue acumulando en tramo final', () {
    final r = TarifasTramosCalculo.calcular(
      distanciaKm: 250,
      baseRd: 50,
      porKmLocal: 22,
      minimoLocalRd: 150,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );
    expect(r.nucleoRd, greaterThan(6000));
    expect(r.nucleoRd, lessThan(8500));
    final lineas = r.desglose['lineas'] as List;
    final ultima = lineas.last as Map;
    expect((ultima['km'] as num).toDouble(), 150); // 250-100
  });
}

extension on TarifasTramosConfig {
  TarifasTramosConfig copyWithActivo(bool activo) => TarifasTramosConfig(
        activo: activo,
        tramosKm: tramosKm,
        minimoLargaDistanciaRd: minimoLargaDistanciaRd,
        promoAplicaSoloTramoLocal: promoAplicaSoloTramoLocal,
        porVehiculo: porVehiculo,
        distanciaMaximaCotizableKm: distanciaMaximaCotizableKm,
      );
}
