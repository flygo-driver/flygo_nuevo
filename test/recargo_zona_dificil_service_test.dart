import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/recargo_condiciones_cotizacion.dart';
import 'package:flygo_nuevo/servicios/recargo_zona_dificil_service.dart';

void main() {
  const recargoLluviaPico = RecargoCondicionesCotizacion(
    horaPico: true,
    lluvia: true,
    tapon: true,
    pctHoraPico: 8,
    pctLluvia: 12,
    pctTapon: 0,
    pctTotal: 20,
    recargoRd: 80,
    precioAntesRecargoRd: 400,
    precioDespuesRecargoRd: 480,
    modoRecargo: 'multiplicativo',
    factorMultiplicador: 1.21,
  );

  test('aplica recargo zona en sabana perdida con mal tiempo', () {
    final res = RecargoZonaDificilService.aplicar(
      precioRd: 480,
      recargo: recargoLluviaPico,
      distanciaKm: 12,
      latOrigen: 18.512,
      lonOrigen: -69.848,
    );
    expect(res.recargo.zonaDificil, isTrue);
    expect(res.recargo.zonaDificilId, 'sabana_perdida');
    expect(res.precioRd, greaterThan(480));
    expect(res.precioRd, closeTo(480 * 1.18, 2.0));
  });

  test('no aplica zona sin mal tiempo', () {
    const recargoNormal = RecargoCondicionesCotizacion(
      horaPico: false,
      lluvia: false,
      tapon: false,
      pctHoraPico: 0,
      pctLluvia: 0,
      pctTapon: 0,
      pctTotal: 0,
      recargoRd: 0,
      precioAntesRecargoRd: 400,
      precioDespuesRecargoRd: 400,
    );
    final res = RecargoZonaDificilService.aplicar(
      precioRd: 400,
      recargo: recargoNormal,
      distanciaKm: 12,
      latOrigen: 18.512,
      lonOrigen: -69.848,
    );
    expect(res.recargo.zonaDificil, isFalse);
    expect(res.precioRd, 400);
  });

  test('no aplica zona dificil en punto central sin barrio', () {
    final res = RecargoZonaDificilService.aplicar(
      precioRd: 480,
      recargo: recargoLluviaPico,
      distanciaKm: 12,
      latOrigen: 18.463,
      lonOrigen: -69.937,
    );
    expect(res.recargo.zonaDificil, isFalse);
    expect(res.precioRd, 480);
  });
}
