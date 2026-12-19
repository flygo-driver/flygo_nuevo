import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/recargo_condiciones_cotizacion.dart';
import 'package:flygo_nuevo/modelo/tarifas_premium_overrides.dart';
import 'package:flygo_nuevo/modelo/zonas_premium_rd.dart';
import 'package:flygo_nuevo/servicios/tarifa_demanda_service.dart';
import 'package:flygo_nuevo/servicios/tarifa_inteligente_service.dart';
import 'package:flygo_nuevo/servicios/tarifas_dinamicas_config_service.dart';

void main() {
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
    ratioTrafico: 1.0,
    modoRecargo: 'demanda_unificada',
  );

  /// Centro SDQ (AILA).
  const double sdqLat = 18.4297;
  const double sdqLon = -69.6689;

  /// Santo Domingo urbano (fuera de 7.5 km de SDQ).
  const double sdCentroLat = 18.486;
  const double sdCentroLon = -69.905;

  /// ~7.4 km al norte del centro SDQ (dentro de radio 7.5).
  const double cercaSdqLat = 18.496;
  const double cercaSdqLon = -69.6689;

  /// ~8 km al norte (fuera de 7.5).
  const double lejosSdqLat = 18.501;
  const double lejosSdqLon = -69.6689;

  final DateTime valleUtc = DateTime.utc(2026, 9, 17, 18, 0);
  /// 23:11 RD → 03:11 UTC día siguiente.
  final DateTime nocheUtc = DateTime.utc(2026, 9, 18, 3, 11);

  setUp(() {
    TarifasDinamicasConfigService.pisoAeropuertoSdqCarro = 1055;
    TarifasDinamicasConfigService.factorPremiumSdq = 1.24;
    TarifasPremiumOverrides.radioSdqKm = 7.5;
    TarifasDinamicasConfigService.demandaAutomaticaActiva = true;
  });

  TarifaInteligenteResult intelSinDemanda({
    required double nucleo,
    double? latOrigen,
    double? lonOrigen,
    double? latDestino,
    double? lonDestino,
    DateTime? momento,
    bool horarioMercado = true,
  }) {
    return TarifaInteligenteService.aplicar(
      precioRd: nucleo,
      distanciaKm: 25,
      claveVehiculo: 'Carro',
      momentoRd: momento ?? valleUtc,
      latOrigen: latOrigen,
      lonOrigen: lonOrigen,
      latDestino: latDestino,
      lonDestino: lonDestino,
      incluirFactorDistancia: false,
      incluirFactorHorarioMercado: horarioMercado,
    );
  }

  group('geocerca SDQ zonaEnTrayecto', () {
    test('origen fuera destino dentro', () {
      expect(
        ZonasPremiumRd.zonaEnTrayecto(
          latOrigen: sdCentroLat,
          lonOrigen: sdCentroLon,
          latDestino: sdqLat,
          lonDestino: sdqLon,
        )?.id,
        'sdq',
      );
    });

    test('origen dentro destino fuera', () {
      expect(
        ZonasPremiumRd.zonaEnTrayecto(
          latOrigen: sdqLat,
          lonOrigen: sdqLon,
          latDestino: sdCentroLat,
          lonDestino: sdCentroLon,
        )?.id,
        'sdq',
      );
    });

    test('ambos dentro', () {
      expect(
        ZonasPremiumRd.zonaEnTrayecto(
          latOrigen: sdqLat,
          lonOrigen: sdqLon,
          latDestino: cercaSdqLat,
          lonDestino: cercaSdqLon,
        )?.id,
        'sdq',
      );
    });

    test('ambos fuera', () {
      expect(
        ZonasPremiumRd.zonaEnTrayecto(
          latOrigen: sdCentroLat,
          lonOrigen: sdCentroLon,
          latDestino: sdCentroLat + 0.01,
          lonDestino: sdCentroLon + 0.01,
        ),
        isNull,
      );
    });

    test('punto dentro 7.5 km', () {
      expect(
        ZonasPremiumRd.zonaEnPunto(lat: cercaSdqLat, lon: cercaSdqLon)?.id,
        'sdq',
      );
    });

    test('punto fuera 7.5 km', () {
      expect(
        ZonasPremiumRd.zonaEnPunto(lat: lejosSdqLat, lon: lejosSdqLon),
        isNull,
      );
    });

    test('radio desde overrides', () {
      TarifasPremiumOverrides.radioSdqKm = 4.0;
      expect(
        ZonasPremiumRd.zonaEnPunto(lat: cercaSdqLat, lon: cercaSdqLon),
        isNull,
      );
      TarifasPremiumOverrides.radioSdqKm = 7.5;
    });

    test('coords nulas sin premium', () {
      expect(
        ZonasPremiumRd.zonaEnTrayecto(
          latOrigen: null,
          lonOrigen: null,
          latDestino: null,
          lonDestino: null,
        ),
        isNull,
      );
    });
  });

  group('demanda ON proteccion SDQ', () {
    test('hacia AILA nucleo 800 → 1055', () {
      final r = TarifaDemandaService.aplicar(
        precioRd: 800,
        distanciaKm: 25,
        claveVehiculo: 'Carro',
        recargoBase: recargoClaro,
        momentoRd: valleUtc,
        latDestino: sdqLat,
        lonDestino: sdqLon,
        urbanoTiempo: true,
        incluirFactorDistancia: false,
      );
      expect(r.precioRd, 1055);
      expect(r.desglose['factorDemanda'], closeTo(1.24, 0.01));
    });

    test('desde AILA nucleo 800 → 1055', () {
      final r = TarifaDemandaService.aplicar(
        precioRd: 800,
        distanciaKm: 25,
        claveVehiculo: 'Carro',
        recargoBase: recargoClaro,
        momentoRd: valleUtc,
        latOrigen: sdqLat,
        lonOrigen: sdqLon,
        latDestino: sdCentroLat,
        lonDestino: sdCentroLon,
        urbanoTiempo: true,
        incluirFactorDistancia: false,
      );
      expect(r.precioRd, 1055);
    });

    test('ambos fuera sin premium valle urbano ajuste competitivo', () {
      final r = TarifaDemandaService.aplicar(
        precioRd: 800,
        distanciaKm: 9,
        claveVehiculo: 'Carro',
        recargoBase: recargoClaro,
        momentoRd: valleUtc,
        latOrigen: sdCentroLat,
        lonOrigen: sdCentroLon,
        latDestino: sdCentroLat,
        lonDestino: sdCentroLon,
        urbanoTiempo: true,
        incluirFactorDistancia: false,
      );
      expect(r.precioRd, closeTo(800 * 0.97, 1));
    });

    test('nucleo 1100 → 1364', () {
      final r = TarifaDemandaService.aplicar(
        precioRd: 1100,
        distanciaKm: 25,
        claveVehiculo: 'Carro',
        recargoBase: recargoClaro,
        momentoRd: valleUtc,
        latDestino: sdqLat,
        lonDestino: sdqLon,
        urbanoTiempo: true,
        incluirFactorDistancia: false,
      );
      expect(r.precioRd, closeTo(1364, 1));
    });
  });

  group('demanda OFF fallback inteligente (equivalente flujo)', () {
    setUp(() {
      TarifasDinamicasConfigService.demandaAutomaticaActiva = false;
    });

    test('origen AILA destino centro nucleo 800 → 1055', () {
      final r = intelSinDemanda(
        nucleo: 800,
        latOrigen: sdqLat,
        lonOrigen: sdqLon,
        latDestino: sdCentroLat,
        lonDestino: sdCentroLon,
      );
      expect(r.desglose['zonaPremiumId'], 'sdq');
      expect(r.precioRd, 1055);
    });

    test('hacia AILA nucleo 800 → 1055', () {
      final r = intelSinDemanda(
        nucleo: 800,
        latOrigen: sdCentroLat,
        lonOrigen: sdCentroLon,
        latDestino: sdqLat,
        lonDestino: sdqLon,
      );
      expect(r.precioRd, 1055);
    });

    test('ambos fuera nucleo 800 sin cambio', () {
      final r = intelSinDemanda(
        nucleo: 800,
        latOrigen: sdCentroLat,
        lonOrigen: sdCentroLon,
        latDestino: sdCentroLat,
        lonDestino: sdCentroLon,
      );
      expect(r.desglose['zonaPremiumId'], isNull);
      expect(r.precioRd, 800);
    });

    test('nucleo 1100 → 1364', () {
      final r = intelSinDemanda(
        nucleo: 1100,
        latDestino: sdqLat,
        lonDestino: sdqLon,
      );
      expect(r.precioRd, closeTo(1364, 1));
    });

    test('noche factor horario sin duplicar premium', () {
      final r = intelSinDemanda(
        nucleo: 800,
        latOrigen: sdqLat,
        lonOrigen: sdqLon,
        latDestino: sdCentroLat,
        lonDestino: sdCentroLon,
        momento: nocheUtc,
      );
      expect(r.desglose['factorHorarioEnMercado'], isTrue);
      expect(r.desglose['factorZonaPremium'], closeTo(1.24, 0.01));
      expect(r.precioRd, closeTo(1111.04, 1));
    });

    test('jeepeta piso escalado 1055 x 1.20', () {
      final r = TarifaInteligenteService.aplicar(
        precioRd: 800,
        distanciaKm: 25,
        claveVehiculo: 'Jeepeta',
        momentoRd: valleUtc,
        latOrigen: sdqLat,
        lonOrigen: sdqLon,
        latDestino: sdCentroLat,
        lonDestino: sdCentroLon,
        baseCarro: 50,
        porKmCarro: 22,
        baseVehiculo: 60,
        porKmVehiculo: 26,
        incluirFactorDistancia: false,
        incluirFactorHorarioMercado: true,
      );
      expect(r.precioRd, greaterThanOrEqualTo(1055 * 1.20 - 1));
    });
  });

  group('demanda OFF no altera cuando inactiva', () {
    test('TarifaDemandaService devuelve nucleo sin tocar', () {
      TarifasDinamicasConfigService.demandaAutomaticaActiva = false;
      final r = TarifaDemandaService.aplicar(
        precioRd: 800,
        distanciaKm: 25,
        claveVehiculo: 'Carro',
        recargoBase: recargoClaro,
        latOrigen: sdqLat,
        lonOrigen: sdqLon,
        latDestino: sdCentroLat,
        lonDestino: sdCentroLon,
      );
      expect(r.desglose['activo'], isFalse);
      expect(r.precioRd, 800);
    });
  });

  group('interurbano >50 km sin mezcla SDQ urbano', () {
    test('demanda larga no usa piso SDQ urbano en este helper', () {
      TarifasDinamicasConfigService.demandaAutomaticaActiva = true;
      final r = TarifaDemandaService.aplicar(
        precioRd: 6000,
        distanciaKm: 230,
        claveVehiculo: 'Carro',
        recargoBase: recargoClaro,
        momentoRd: valleUtc,
        latDestino: sdqLat,
        lonDestino: sdqLon,
        esLargaDistancia: true,
        urbanoTiempo: false,
      );
      expect(r.desglose['modo'], 'demanda_larga_distancia');
      expect(r.precioRd, isNot(1055));
    });
  });
}