import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/contexto_demanda_tarifa.dart';
import 'package:flygo_nuevo/modelo/recargo_condiciones_cotizacion.dart';
import 'package:flygo_nuevo/servicios/tarifa_demanda_service.dart';
import 'package:flygo_nuevo/servicios/tarifa_mercado_rd_service.dart';
import 'package:flygo_nuevo/servicios/tarifas_dinamicas_config_service.dart';

void main() {
  setUp(() {
    TarifasDinamicasConfigService.factorCompetitividadValleUrbano = 0.97;
  });

  test('descuento valle competitivo en demanda unificada', () {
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
      modoRecargo: 'test',
    );
    final ctx = TarifaDemandaService.construirContexto(
      recargo: recargo,
      distanciaKm: 9,
      momentoRd: DateTime.utc(2026, 6, 10, 16, 0),
      incluirFactorDistancia: false,
    );
    expect(ctx.franjaHoraria, 'valle');
    final f = TarifaDemandaService.factorDemandaUnificado(
      ctx,
      urbanoTiempo: true,
      distanciaKm: 9,
    );
    expect(f, closeTo(0.97, 0.001));
  });

  test('pico no aplica descuento competitivo', () {
    const recargo = RecargoCondicionesCotizacion(
      horaPico: true,
      lluvia: false,
      tapon: false,
      pctHoraPico: 10,
      pctLluvia: 0,
      pctTapon: 0,
      pctTotal: 10,
      recargoRd: 0,
      precioAntesRecargoRd: 0,
      precioDespuesRecargoRd: 0,
      ratioTrafico: 1.05,
      modoRecargo: 'test',
    );
    final ctx = TarifaDemandaService.construirContexto(
      recargo: recargo,
      distanciaKm: 9,
      momentoRd: DateTime.utc(2026, 6, 10, 12, 0),
      incluirFactorDistancia: false,
    );
    final f = TarifaDemandaService.factorDemandaUnificado(
      ctx,
      urbanoTiempo: true,
      distanciaKm: 9,
    );
    expect(f, greaterThan(1.0));
  });

  test('banda negociacion sugerida urbano', () {
    final b = TarifaMercadoRdService.bandaNegociacionSugerida(
      precioCerradoRd: 300,
      distanciaKm: 8,
      esLargaDistancia: false,
    );
    expect(b['modo'], 'urbano');
    expect(b['rangoMinRd'], 285);
    expect(b['rangoMaxRd'], 315);
  });

  test('premium firestore override puj', () {
    TarifasDinamicasConfigService.applyFromFirestore(<String, dynamic>{
      'premiumAeropuertos': <String, dynamic>{
        'puj': <String, dynamic>{'pisoCarroRd': 920, 'pctPremium': 20},
      },
    });
    expect(TarifasDinamicasConfigService.pisoPremiumCarro('puj', 880), 920);
    expect(
      TarifasDinamicasConfigService.factorPremiumZona('puj', 1.18),
      closeTo(1.20, 0.01),
    );
  });
}