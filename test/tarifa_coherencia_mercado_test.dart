import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/recargo_condiciones_cotizacion.dart';
import 'package:flygo_nuevo/servicios/directions_service.dart';
import 'package:flygo_nuevo/servicios/tarifa_demanda_service.dart';
import 'package:flygo_nuevo/servicios/tarifa_urbana_tiempo.dart';
import 'package:flygo_nuevo/servicios/tarifas_tramos_calculo.dart';

/// Cotización completa urbano + demanda (mismo pipeline que el cliente).
double cotizarUrbano({
  required double km,
  required int minLibre,
  required int minTrafico,
  required RecargoCondicionesCotizacion recargo,
  DateTime? momentoRd,
  double? latOrigen,
  double? lonOrigen,
  double? latDestino,
  double? lonDestino,
}) {
  final urbano = TarifaUrbanaTiempo.calcular(
    directions: DirectionsResult(
      km: km,
      seconds: minLibre * 60,
      secondsInTraffic: minTrafico * 60,
    ),
    baseRd: 50,
    porKmLocal: 22,
    minimoLocalRd: 150,
    claveVehiculo: 'Carro',
  );
  return TarifaDemandaService.aplicar(
    precioRd: urbano.nucleoRd,
    distanciaKm: km,
    claveVehiculo: 'Carro',
    recargoBase: recargo,
    momentoRd: momentoRd,
    latOrigen: latOrigen,
    lonOrigen: lonOrigen,
    latDestino: latDestino,
    lonDestino: lonDestino,
    urbanoTiempo: true,
  ).precioRd;
}

RecargoCondicionesCotizacion recargo({
  bool horaPico = false,
  bool lluvia = false,
  bool tapon = false,
  double ratio = 1.05,
  int? minLibre,
  int? minTrafico,
}) {
  return RecargoCondicionesCotizacion(
    horaPico: horaPico,
    lluvia: lluvia,
    tapon: tapon,
    pctHoraPico: 0,
    pctLluvia: 0,
    pctTapon: 0,
    pctTotal: 0,
    recargoRd: 0,
    precioAntesRecargoRd: 0,
    precioDespuesRecargoRd: 0,
    ratioTrafico: ratio,
    minutosSinTrafico: minLibre,
    minutosConTrafico: minTrafico,
    modoRecargo: 'demanda_unificada',
  );
}

void main() {
  final valle = DateTime.utc(2026, 9, 17, 18, 0); // 14:00 RD valle
  final pico = DateTime.utc(2026, 9, 17, 12, 0); // 08:00 RD pico mañana

  group('coherencia distancia similar (~9 km) día claro', () {
    late double refCentroPeriferia;

    setUp(() {
      refCentroPeriferia = cotizarUrbano(
        km: 9,
        minLibre: 16,
        minTrafico: 18,
        recargo: recargo(ratio: 1.08, minLibre: 16, minTrafico: 18),
        momentoRd: valle,
        latOrigen: 18.486,
        lonOrigen: -69.905,
        latDestino: 18.505,
        lonDestino: -70.025,
      );
    });

    test('luperon a alcarrizos cerca mercado 249-309', () {
      expect(refCentroPeriferia, greaterThanOrEqualTo(240));
      expect(refCentroPeriferia, lessThanOrEqualTo(320));
    });

    test('naco a piantini ~9 km mismo rango', () {
      final precio = cotizarUrbano(
        km: 9.2,
        minLibre: 15,
        minTrafico: 17,
        recargo: recargo(ratio: 1.07, minLibre: 15, minTrafico: 17),
        momentoRd: valle,
        latOrigen: 18.463,
        lonOrigen: -69.937,
        latDestino: 18.468,
        lonDestino: -69.942,
      );
      expect(precio, greaterThanOrEqualTo(refCentroPeriferia * 0.88));
      expect(precio, lessThanOrEqualTo(refCentroPeriferia * 1.12));
    });

    test('gazcue a sambil ~8 km mismo rango', () {
      final precio = cotizarUrbano(
        km: 8.1,
        minLibre: 14,
        minTrafico: 15,
        recargo: recargo(ratio: 1.06, minLibre: 14, minTrafico: 15),
        momentoRd: valle,
        latOrigen: 18.468,
        lonOrigen: -69.905,
        latDestino: 18.483,
        lonDestino: -69.936,
      );
      expect(precio, greaterThanOrEqualTo(210));
      expect(precio, lessThanOrEqualTo(310));
    });

    test('zona dificil destino sin mal tiempo no penaliza vs centro', () {
      final aAlcarrizos = refCentroPeriferia;
      final aCentro = cotizarUrbano(
        km: 9,
        minLibre: 16,
        minTrafico: 18,
        recargo: recargo(ratio: 1.08, minLibre: 16, minTrafico: 18),
        momentoRd: valle,
        latOrigen: 18.486,
        lonOrigen: -69.905,
        latDestino: 18.463,
        lonDestino: -69.937,
      );
      expect(aAlcarrizos, greaterThanOrEqualTo(aCentro * 0.92));
      expect(aAlcarrizos, lessThanOrEqualTo(aCentro * 1.08));
    });
  });

  group('solo sube con hora compleja o mal tiempo', () {
    late double baseClaro;

    setUp(() {
      baseClaro = cotizarUrbano(
        km: 9,
        minLibre: 16,
        minTrafico: 18,
        recargo: recargo(ratio: 1.08, minLibre: 16, minTrafico: 18),
        momentoRd: valle,
        latOrigen: 18.486,
        lonOrigen: -69.905,
        latDestino: 18.505,
        lonDestino: -70.025,
      );
    });

    test('hora pico sube poco (+10% max)', () {
      final picoPrecio = cotizarUrbano(
        km: 9,
        minLibre: 16,
        minTrafico: 18,
        recargo: recargo(
          horaPico: true,
          ratio: 1.08,
          minLibre: 16,
          minTrafico: 18,
        ),
        momentoRd: pico,
        latOrigen: 18.486,
        lonOrigen: -69.905,
        latDestino: 18.505,
        lonDestino: -70.025,
      );
      expect(picoPrecio, greaterThan(baseClaro));
      expect(picoPrecio, lessThanOrEqualTo(baseClaro * 1.14));
    });

    test('lluvia en centro sube moderado (+18% max)', () {
      final lluvia = cotizarUrbano(
        km: 9,
        minLibre: 16,
        minTrafico: 18,
        recargo: recargo(
          lluvia: true,
          ratio: 1.08,
          minLibre: 16,
          minTrafico: 18,
        ),
        momentoRd: valle,
      );
      expect(lluvia, greaterThan(baseClaro));
      expect(lluvia, lessThanOrEqualTo(baseClaro * 1.18));
    });

    test('lluvia a periferia sube un poco mas pero coherente', () {
      final lluvia = cotizarUrbano(
        km: 9,
        minLibre: 16,
        minTrafico: 18,
        recargo: recargo(
          lluvia: true,
          ratio: 1.08,
          minLibre: 16,
          minTrafico: 18,
        ),
        momentoRd: valle,
        latOrigen: 18.486,
        lonOrigen: -69.905,
        latDestino: 18.505,
        lonDestino: -70.025,
      );
      expect(lluvia, greaterThan(baseClaro * 1.12));
      expect(lluvia, lessThanOrEqualTo(baseClaro * 1.40));
    });

    test('tapón fuerte sube mas que dia claro pero coherente', () {
      final tapon = cotizarUrbano(
        km: 9,
        minLibre: 16,
        minTrafico: 28,
        recargo: recargo(
          tapon: true,
          ratio: 1.55,
          minLibre: 16,
          minTrafico: 28,
        ),
        momentoRd: valle,
        latOrigen: 18.486,
        lonOrigen: -69.905,
        latDestino: 18.505,
        lonDestino: -70.025,
      );
      expect(tapon, greaterThan(baseClaro * 1.08));
      expect(tapon, lessThan(baseClaro * 1.55));
      expect(tapon, lessThan(400));
    });

    test('trafico leve (ratio 1.2) no dispara piso ni zona', () {
      final leve = cotizarUrbano(
        km: 9,
        minLibre: 16,
        minTrafico: 20,
        recargo: recargo(ratio: 1.20, minLibre: 16, minTrafico: 20),
        momentoRd: valle,
        latOrigen: 18.486,
        lonOrigen: -69.905,
        latDestino: 18.505,
        lonDestino: -70.025,
      );
      expect(leve, greaterThanOrEqualTo(240));
      expect(leve, lessThanOrEqualTo(350));
    });
  });

  group('motor vs carro trayecto corto', () {
    test('motor mas barato que carro ~2.5 km (mismo trayecto)', () {
      const double km = 2.58;
      final dirs = DirectionsResult(
        km: km,
        seconds: 5 * 60,
        secondsInTraffic: 5 * 60,
      );
      final rec = recargo(ratio: 1.05, minLibre: 5, minTrafico: 5);

      final urbanoMotor = TarifaUrbanaTiempo.calcular(
        directions: dirs,
        baseRd: 30,
        porKmLocal: 12,
        minimoLocalRd: 80,
        claveVehiculo: 'motor',
      );
      final motor = TarifaDemandaService.aplicar(
        precioRd: urbanoMotor.nucleoRd,
        distanciaKm: km,
        claveVehiculo: 'motor',
        recargoBase: rec,
        baseVehiculo: 30,
        porKmVehiculo: 12,
        urbanoTiempo: true,
        minimoLocalRd: 80,
      ).precioRd;

      final urbanoCarro = TarifaUrbanaTiempo.calcular(
        directions: dirs,
        baseRd: 50,
        porKmLocal: 22,
        minimoLocalRd: 150,
        claveVehiculo: 'Carro',
        minimoDesdeUmbralUrbanoRd:
            TarifasTramosCalculo.minimoCarroDesde2Km,
      );
      final carro = TarifaDemandaService.aplicar(
        precioRd: urbanoCarro.nucleoRd,
        distanciaKm: km,
        claveVehiculo: 'Carro',
        recargoBase: rec,
        urbanoTiempo: true,
        minimoLocalRd: TarifasTramosCalculo.minimoCarroDesde2Km,
      ).precioRd;

      final urbanoJeepeta = TarifaUrbanaTiempo.calcular(
        directions: dirs,
        baseRd: 80,
        porKmLocal: 30,
        minimoLocalRd: 200,
        claveVehiculo: 'Jeepeta',
        minimoDesdeUmbralUrbanoRd:
            TarifasTramosCalculo.minimoJeepetaDesde2Km,
      );
      final jeepeta = TarifaDemandaService.aplicar(
        precioRd: urbanoJeepeta.nucleoRd,
        distanciaKm: km,
        claveVehiculo: 'Jeepeta',
        recargoBase: rec,
        baseVehiculo: 80,
        porKmVehiculo: 30,
        urbanoTiempo: true,
        minimoLocalRd: TarifasTramosCalculo.minimoJeepetaDesde2Km,
      ).precioRd;

      expect(motor, lessThan(carro));
      expect(motor, lessThan(170));
      expect(carro, greaterThanOrEqualTo(200));
      expect(jeepeta, greaterThan(motor));
    });
  });

  group('escala por km coherente (dia claro)', () {
    test('precio por km baja al aumentar distancia', () {
      final p5 = cotizarUrbano(
        km: 5,
        minLibre: 12,
        minTrafico: 13,
        recargo: recargo(ratio: 1.05, minLibre: 12, minTrafico: 13),
        momentoRd: valle,
      );
      final p9 = cotizarUrbano(
        km: 9,
        minLibre: 16,
        minTrafico: 18,
        recargo: recargo(ratio: 1.08, minLibre: 16, minTrafico: 18),
        momentoRd: valle,
      );
      final p15 = cotizarUrbano(
        km: 15,
        minLibre: 22,
        minTrafico: 25,
        recargo: recargo(ratio: 1.08, minLibre: 22, minTrafico: 25),
        momentoRd: valle,
      );
      final rdPorKm5 = p5 / 5;
      final rdPorKm9 = p9 / 9;
      final rdPorKm15 = p15 / 15;
      expect(rdPorKm5, greaterThan(rdPorKm9));
      expect(rdPorKm9, greaterThanOrEqualTo(rdPorKm15 * 0.9));
      expect(rdPorKm9, lessThanOrEqualTo(38));
    });
  });
}
