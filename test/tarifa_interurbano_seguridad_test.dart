import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/recargo_condiciones_cotizacion.dart';
import 'package:flygo_nuevo/modelo/tarifa_modelo_nacional_rd.dart';
import 'package:flygo_nuevo/modelo/tarifas_tramos_config.dart';
import 'package:flygo_nuevo/servicios/tarifa_demanda_service.dart';
import 'package:flygo_nuevo/servicios/tarifa_interurbano_seguridad_service.dart';
import 'package:flygo_nuevo/servicios/tarifas_dinamicas_config_service.dart';
import 'package:flygo_nuevo/servicios/tarifas_tramos_calculo.dart';

void main() {
  final tramosActivos =
      TarifasTramosConfig.defaultsPrueba().copyWithActivo(true);
  final tramosInactivos =
      TarifasTramosConfig.defaultsPrueba().copyWithActivo(false);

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

  double nucleo({
    required double km,
    required String clave,
    required TarifasTramosConfig tramos,
    double base = 55,
    double porKm = 27,
    double minimo = 180,
  }) {
    return TarifasTramosCalculo.calcularConAntifalloInterurbano(
      distanciaKm: km,
      baseRd: base,
      porKmLocal: porKm,
      minimoLocalRd: minimo,
      tramos: tramos,
      claveVehiculo: clave,
    ).nucleoRd;
  }

  group('umbral metropolitano 50 km', () {
    for (final km in <double>[49.9, 50.0, 50.1, 51.0]) {
      test('esLargaDistancia km=$km', () {
        final larga = TarifasTramosConfig.esLargaDistanciaKm(
          km,
          TarifaModeloNacionalRd.tramosKm,
        );
        if (km <= 50) {
          expect(larga, isFalse);
        } else {
          expect(larga, isTrue);
        }
      });
    }

    test('protección interurbana solo si km mayor 50', () {
      expect(
        TarifaInterurbanoSeguridadService.requiereProteccionInterurbana(
          distanciaKm: 50.0,
          tramosKm: TarifaModeloNacionalRd.tramosKm,
          forzarTarifaUrbanaLocal: false,
        ),
        isFalse,
      );
      expect(
        TarifaInterurbanoSeguridadService.requiereProteccionInterurbana(
          distanciaKm: 50.1,
          tramosKm: TarifaModeloNacionalRd.tramosKm,
          forzarTarifaUrbanaLocal: false,
        ),
        isTrue,
      );
    });
  });

  group('tope final vs carro', () {
    test('minibús no supera 1.35x referencia', () {
      const refCarro = 8000.0;
      const precioAlto = 15000.0;
      final r = TarifaInterurbanoSeguridadService.aplicarTopeFinalVsCarro(
        precioRd: precioAlto,
        claveVehiculo: 'Minibús',
        referenciaCarroRd: refCarro,
      );
      expect(r.topeAplicado, isTrue);
      expect(r.precioRd, closeTo(refCarro * 1.35, 1));
    });

    test('motor no supera referencia carro', () {
      const refCarro = 7000.0;
      final r = TarifaInterurbanoSeguridadService.aplicarTopeFinalVsCarro(
        precioRd: 9000,
        claveVehiculo: 'motor',
        referenciaCarroRd: refCarro,
      );
      expect(r.precioRd, closeTo(refCarro, 1));
    });

    test('demanda desactivada sigue permitiendo tope manual', () {
      final prev = TarifasDinamicasConfigService.demandaAutomaticaActiva;
      TarifasDinamicasConfigService.demandaAutomaticaActiva = false;
      addTearDown(() {
        TarifasDinamicasConfigService.demandaAutomaticaActiva = prev;
      });
      const km = 230.0;
      final carroN = nucleo(km: km, clave: 'Carro', tramos: tramosActivos);
      final guaguaN = nucleo(
        km: km,
        clave: 'AutobusGuagua',
        tramos: tramosActivos,
        base: 95,
        porKm: 90,
        minimo: 320,
      );
      final d = TarifaDemandaService.aplicar(
        precioRd: guaguaN,
        distanciaKm: km,
        claveVehiculo: 'AutobusGuagua',
        recargoBase: recargoClaro,
        esLargaDistancia: true,
        tramosKmCortes: TarifaModeloNacionalRd.tramosKm,
      );
      expect(d.desglose['activo'], isFalse);
      final cap = TarifaInterurbanoSeguridadService.aplicarTopeFinalVsCarro(
        precioRd: guaguaN,
        claveVehiculo: 'AutobusGuagua',
        referenciaCarroRd: carroN,
      );
      expect(cap.precioRd, lessThanOrEqualTo(carroN * 1.48 + 1));
    });
  });

  group('núcleo lineal y tramos inactivos', () {
    test('lineal interurbano acota porKm guagua', () {
      const km = 100.0;
      final inactiva = TarifasTramosConfig.inactiva();
      final lineal = TarifasTramosCalculo.calcular(
        distanciaKm: km,
        baseRd: 200,
        porKmLocal: 90,
        minimoLocalRd: 500,
        tramos: inactiva,
        claveVehiculo: 'AutobusGuagua',
      );
      expect(lineal.desglose['modo'], 'lineal');
      expect(lineal.desglose['porKmAcotadoInterurbano'], isTrue);
      expect(lineal.desglose['porKmAntesAcoteInterurbano'], 90.0);
      final porKm =
          (lineal.desglose['porKm'] as num?)?.toDouble() ?? 0.0;
      expect(porKm, lessThanOrEqualTo(31 * 1.42 + 0.01));
    });

    test('tramos antifallo con activo false y rates carro', () {
      const km = 230.0;
      final tramosLegacy = TarifasTramosConfig(
        activo: false,
        tramosKm: TarifaModeloNacionalRd.tramosKm,
        minimoLargaDistanciaRd: 1200,
        promoAplicaSoloTramoLocal: true,
        distanciaMaximaCotizableKm: 800,
        porVehiculo: <String, List<double>>{
          'Carro': TarifaModeloNacionalRd.porKmCarro,
          'Minibús': const <double>[70, 70, 70, 70, 70],
        },
      );
      final mini = TarifasTramosCalculo.calcularConAntifalloInterurbano(
        distanciaKm: km,
        baseRd: 85,
        porKmLocal: 70,
        minimoLocalRd: 280,
        tramos: tramosLegacy,
        claveVehiculo: 'Minibús',
      );
      final carro = TarifasTramosCalculo.calcularConAntifalloInterurbano(
        distanciaKm: km,
        baseRd: 55,
        porKmLocal: 27,
        minimoLocalRd: 180,
        tramos: tramosLegacy,
        claveVehiculo: 'Carro',
      );
      expect(mini.nucleoRd, lessThan(carro.nucleoRd * 1.36));
    });
  });

  group('demanda umbral alineado con tramos custom', () {
    test('modo interurbano demanda usa tramosKmCortes', () {
      const cortesCustom = <double>[20, 60, 100, 250];
      final largaCustom = TarifaDemandaService.aplicar(
        precioRd: 2000,
        distanciaKm: 61,
        claveVehiculo: 'Carro',
        recargoBase: recargoClaro,
        esLargaDistancia: false,
        urbanoTiempo: false,
        tramosKmCortes: cortesCustom,
      );
      expect(largaCustom.desglose['modo'], 'demanda_larga_distancia');

      final metroConUmbral60 = TarifaDemandaService.aplicar(
        precioRd: 2000,
        distanciaKm: 55,
        claveVehiculo: 'Carro',
        recargoBase: recargoClaro,
        esLargaDistancia: false,
        urbanoTiempo: false,
        tramosKmCortes: cortesCustom,
      );
      expect(metroConUmbral60.desglose['modo'], isNot('demanda_larga_distancia'));
    });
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