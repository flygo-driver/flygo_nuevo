import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/tarifa_modelo_nacional_rd.dart';
import 'package:flygo_nuevo/modelo/tarifas_tramos_config.dart';
import 'package:flygo_nuevo/modelo/zonas_premium_rd.dart';
import 'package:flygo_nuevo/servicios/directions_service.dart';
import 'package:flygo_nuevo/servicios/tarifa_demanda_service.dart';
import 'package:flygo_nuevo/servicios/tarifa_inteligente_service.dart';
import 'package:flygo_nuevo/servicios/tarifa_interurbano_seguridad_service.dart';
import 'package:flygo_nuevo/servicios/tarifa_mercado_rd_service.dart';
import 'package:flygo_nuevo/servicios/tarifa_trayecto_geo_orquestador.dart';
import 'package:flygo_nuevo/servicios/tarifa_urbana_tiempo.dart';
import 'package:flygo_nuevo/servicios/tarifas_dinamicas_config_service.dart';
import 'package:flygo_nuevo/servicios/tarifas_tramos_calculo.dart';
import 'package:flygo_nuevo/modelo/recargo_condiciones_cotizacion.dart';

/// Checklist pre-Play (motor local + defaults admin). No reemplaza 2 teléfonos en calle.
void main() {
  const recargoValle = RecargoCondicionesCotizacion(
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
    ratioTrafico: 1.06,
    minutosSinTrafico: 16,
    minutosConTrafico: 18,
    modoRecargo: 'checklist',
  );

  DirectionsResult dir({
    required double km,
    int minLibre = 16,
    int minTraf = 18,
  }) =>
      DirectionsResult(
        km: km,
        seconds: minLibre * 60,
        secondsInTraffic: minTraf * 60,
      );

  setUp(() {
    TarifasDinamicasConfigService.demandaAutomaticaActiva = true;
    TarifasDinamicasConfigService.pisoAeropuertoSdqCarro = 1055;
    TarifasDinamicasConfigService.factorPremiumSdq = 1.24;
    TarifasDinamicasConfigService.factorCompetitividadValleUrbano = 0.97;
  });

  group('checklist lanzamiento — config mínima', () {
    test('referencia firestore dinamicas carga sin error', () {
      TarifasDinamicasConfigService.applyFromFirestore(<String, dynamic>{
        'demandaAutomaticaActiva': true,
        'pisoAeropuertoSdqCarro': 1055,
        'radioPremiumSdqKm': 7.5,
        'pctPremiumSdq': 24,
        'factorCompetitividadValleUrbano': 0.97,
      });
      expect(TarifasDinamicasConfigService.demandaAutomaticaActiva, isTrue);
      expect(TarifasDinamicasConfigService.pisoAeropuertoSdqCarro, 1055);
    });

    test('tramos nacionales activos por defecto modelo', () {
      final tramos = TarifasTramosConfig.defaultsPrueba();
      expect(tramos.activo, isTrue);
      expect(tramos.tramosKm, TarifaModeloNacionalRd.tramosKm);
    });
  });

  group('checklist lanzamiento — 8 rutas tipo dispositivo', () {
    test('1 metro ~9 km día claro', () {
      final u = TarifaUrbanaTiempo.calcular(
        directions: dir(km: 9),
        baseRd: 55,
        porKmLocal: 27,
        minimoLocalRd: 180,
        claveVehiculo: 'Carro',
      );
      final d = TarifaDemandaService.aplicar(
        precioRd: u.nucleoRd,
        distanciaKm: 9,
        claveVehiculo: 'Carro',
        recargoBase: recargoValle,
        momentoRd: DateTime.utc(2026, 9, 17, 18, 0),
        latOrigen: 18.486,
        lonOrigen: -69.905,
        latDestino: 18.471,
        lonDestino: -69.918,
        urbanoTiempo: true,
        incluirFactorDistancia: false,
      );
      expect(d.precioRd, inInclusiveRange(230, 340));
    });

    test('2 SDQ pin destino urbano ~28 km', () {
      final u = TarifaUrbanaTiempo.calcular(
        directions: dir(km: 28, minLibre: 32, minTraf: 36),
        baseRd: 55,
        porKmLocal: 27,
        minimoLocalRd: 180,
        claveVehiculo: 'Carro',
      );
      final d = TarifaDemandaService.aplicar(
        precioRd: u.nucleoRd,
        distanciaKm: 28,
        claveVehiculo: 'Carro',
        recargoBase: recargoValle,
        momentoRd: DateTime.utc(2026, 9, 17, 18, 0),
        latDestino: 18.4297,
        lonDestino: -69.6689,
        urbanoTiempo: true,
        incluirFactorDistancia: false,
      );
      expect(d.precioRd, greaterThanOrEqualTo(1055));
      expect(d.precioRd, lessThan(1350));
    });

    test('3 PUJ detectado y premium demanda', () {
      expect(
        ZonasPremiumRd.zonaEnPunto(lat: 18.5674, lon: -68.3634)?.id,
        'puj',
      );
      final intel = TarifaInteligenteService.aplicar(
        precioRd: 750,
        distanciaKm: 22,
        claveVehiculo: 'Carro',
        latDestino: 18.5674,
        lonDestino: -68.3634,
        baseCarro: 55,
        porKmCarro: 27,
        baseVehiculo: 55,
        porKmVehiculo: 27,
        incluirFactorDistancia: false,
      );
      expect(intel.precioRd, greaterThanOrEqualTo(880));
    });

    test('4 STI aeropuerto piso catálogo', () {
      final z = ZonasPremiumRd.zonaEnPunto(lat: 19.4061, lon: -70.6047);
      expect(z?.id, 'sti');
      final intel = TarifaInteligenteService.aplicar(
        precioRd: 500,
        distanciaKm: 18,
        claveVehiculo: 'Carro',
        latDestino: 19.4061,
        lonDestino: -70.6047,
        baseCarro: 55,
        porKmCarro: 27,
        baseVehiculo: 55,
        porKmVehiculo: 27,
        incluirFactorDistancia: false,
      );
      expect(intel.precioRd, greaterThanOrEqualTo(620));
    });

    test('5 centro SD 9 km sin piso SDQ', () {
      final u = TarifaUrbanaTiempo.calcular(
        directions: dir(km: 9),
        baseRd: 55,
        porKmLocal: 27,
        minimoLocalRd: 180,
        claveVehiculo: 'Carro',
      );
      final d = TarifaDemandaService.aplicar(
        precioRd: u.nucleoRd,
        distanciaKm: 9,
        claveVehiculo: 'Carro',
        recargoBase: recargoValle,
        momentoRd: DateTime.utc(2026, 9, 17, 18, 0),
        latOrigen: 18.486,
        lonOrigen: -69.905,
        latDestino: 18.486,
        lonDestino: -69.905,
        urbanoTiempo: true,
        incluirFactorDistancia: false,
      );
      expect(d.precioRd, lessThan(900));
      expect(d.contexto.zonaPremium, isNull);
    });

    test('6 SD Santiago ~155 km carro tramos', () {
      const km = 155.0;
      final tramos = TarifasTramosConfig.defaultsPrueba();
      final nucleo = TarifasTramosCalculo.calcularConAntifalloInterurbano(
        distanciaKm: km,
        baseRd: 55,
        porKmLocal: 27,
        minimoLocalRd: 180,
        tramos: tramos,
        claveVehiculo: 'Carro',
      );
      expect(nucleo.nucleoRd, greaterThan(3800));
      expect(nucleo.nucleoRd, lessThan(7500));
      expect(
        TarifaInterurbanoSeguridadService.requiereProteccionInterurbana(
          distanciaKm: km,
          tramosKm: tramos.tramosKm,
          forzarTarifaUrbanaLocal: false,
        ),
        isTrue,
      );
    });

    test('7 SD Dajabón ~230 km minibús vs carro ratio', () {
      const km = 230.0;
      final tramos = TarifasTramosConfig.defaultsPrueba();
      final carro = TarifasTramosCalculo.calcularConAntifalloInterurbano(
        distanciaKm: km,
        baseRd: 55,
        porKmLocal: 27,
        minimoLocalRd: 180,
        tramos: tramos,
        claveVehiculo: 'Carro',
      );
      final mini = TarifasTramosCalculo.calcularConAntifalloInterurbano(
        distanciaKm: km,
        baseRd: 85,
        porKmLocal: 32,
        minimoLocalRd: 280,
        tramos: tramos,
        claveVehiculo: 'Minibús',
      );
      final refCarro = carro.nucleoRd;
      final tope = TarifaInterurbanoSeguridadService.aplicarTopeFinalVsCarro(
        precioRd: mini.nucleoRd,
        claveVehiculo: 'Minibús',
        referenciaCarroRd: refCarro,
      );
      expect(tope.precioRd / refCarro, lessThanOrEqualTo(1.36));
    });

    test('8 desglose trayectoGeo y mercadoRd', () {
      final geo = TarifaTrayectoGeoOrquestador.clasificarParaCotizacion(
        distanciaRutaKm: 22,
        latOrigen: 18.486,
        lonOrigen: -69.905,
        latDestino: 18.457,
        lonDestino: -69.614,
        origenEstructurado: null,
        destinoEstructurado: null,
      );
      expect(geo.dentroRepublicaDominicana, isTrue);
      final banda = TarifaMercadoRdService.bandaNegociacionSugerida(
        precioCerradoRd: 650,
        distanciaKm: 22,
        esLargaDistancia: false,
      );
      expect(banda['rangoMinRd'], isNotNull);
      expect(banda['rangoMaxRd'], isNotNull);
    });
  });
}