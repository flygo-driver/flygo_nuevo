import '../modelo/tarifa_modelo_nacional_rd.dart';
import '../modelo/tarifas_tramos_config.dart';
import 'tarifa_interurbano_seguridad_service.dart';

/// Resultado del núcleo tarifario (antes peaje, ida/vuelta y promo).
class TarifaNucleoResult {
  const TarifaNucleoResult({
    required this.nucleoRd,
    required this.desglose,
    required this.usoTramos,
  });

  final double nucleoRd;
  final Map<String, dynamic> desglose;
  final bool usoTramos;
}

/// Cálculo puro de tramos — no toca Firestore ni promos.
abstract final class TarifasTramosCalculo {
  /// Si hay bandas activas, interurbano no debe quedar en modo lineal.
  static TarifaNucleoResult calcularConAntifalloInterurbano({
    required double distanciaKm,
    required double baseRd,
    required double porKmLocal,
    required double minimoLocalRd,
    required TarifasTramosConfig tramos,
    required String claveVehiculo,
    double? minimoDesdeUmbralUrbanoRd,
    double umbralMinimoUrbanoKm = kmUmbralMinimoUrbano,
  }) {
    final listo = tramos.fusionadoConDefaultsNacional();
    var res = calcular(
      distanciaKm: distanciaKm,
      baseRd: baseRd,
      porKmLocal: porKmLocal,
      minimoLocalRd: minimoLocalRd,
      tramos: listo,
      claveVehiculo: claveVehiculo,
      minimoDesdeUmbralUrbanoRd: minimoDesdeUmbralUrbanoRd,
      umbralMinimoUrbanoKm: umbralMinimoUrbanoKm,
    );
    final debiaTramos = listo.debeCalcularConTramos(
      distanciaKm: distanciaKm,
      claveVehiculo: claveVehiculo,
      porKmLocal: porKmLocal,
    );
    final interurbano = TarifasTramosConfig.esLargaDistanciaKm(
      distanciaKm,
      listo.tramosKm,
    );
    if ((debiaTramos || (listo.activo && interurbano)) &&
        res.desglose['modo'] != 'tramos') {
      final forzado = listo.fusionadoConDefaultsNacional(forzarActivo: true);
      final segundo = calcular(
        distanciaKm: distanciaKm,
        baseRd: baseRd,
        porKmLocal: porKmLocal,
        minimoLocalRd: minimoLocalRd,
        tramos: forzado,
        claveVehiculo: claveVehiculo,
        minimoDesdeUmbralUrbanoRd: minimoDesdeUmbralUrbanoRd,
        umbralMinimoUrbanoKm: umbralMinimoUrbanoKm,
      );
      final desglose = Map<String, dynamic>.from(segundo.desglose);
      desglose['nucleoOrigen'] = 'tramos_antifallo';
      res = TarifaNucleoResult(
        nucleoRd: segundo.nucleoRd,
        desglose: desglose,
        usoTramos: segundo.usoTramos,
      );
    }
    return res;
  }
  /// A partir de esta distancia (km) aplica el mínimo urbano alto (Carro: RD$200).
  static const double kmUmbralMinimoUrbano = 2.0;

  static const double minimoCarroDesde2Km = 200.0;
  static const double minimoJeepetaDesde2Km = 230.0;

  static double? minimoDesdeUmbralUrbanoPara(String claveVehiculo) {
    final k = TarifasTramosConfig.normalizarClaveVehiculo(claveVehiculo);
    if (k == 'Carro') return minimoCarroDesde2Km;
    if (k == 'Jeepeta') return minimoJeepetaDesde2Km;
    return null;
  }

  static double resolverMinimoAplicado({
    required double km,
    required double minimoLocalRd,
    required double minimoLargaDistanciaRd,
    required double umbralLargaKm,
    double? minimoDesdeUmbralUrbano,
    double umbralMinimoUrbanoKm = kmUmbralMinimoUrbano,
  }) {
    if (km > umbralLargaKm) return minimoLargaDistanciaRd;
    if (minimoDesdeUmbralUrbano != null && km >= umbralMinimoUrbanoKm) {
      return minimoDesdeUmbralUrbano;
    }
    return minimoLocalRd;
  }

  static TarifaNucleoResult calcular({
    required double distanciaKm,
    required double baseRd,
    required double porKmLocal,
    required double minimoLocalRd,
    required TarifasTramosConfig tramos,
    required String claveVehiculo,
    double? minimoDesdeUmbralUrbanoRd,
    double umbralMinimoUrbanoKm = kmUmbralMinimoUrbano,
  }) {
    final km = distanciaKm.isFinite && distanciaKm > 0 ? distanciaKm : 0.0;
    final minimoUrbano = minimoDesdeUmbralUrbanoRd ??
        minimoDesdeUmbralUrbanoPara(claveVehiculo);

    final usarTramos = tramos.debeCalcularConTramos(
      distanciaKm: km,
      claveVehiculo: claveVehiculo,
      porKmLocal: porKmLocal,
    );
    if (!usarTramos || km <= 0) {
      final minimoRd = resolverMinimoAplicado(
        km: km,
        minimoLocalRd: minimoLocalRd,
        minimoLargaDistanciaRd: minimoLocalRd,
        umbralLargaKm: double.infinity,
        minimoDesdeUmbralUrbano: minimoUrbano,
        umbralMinimoUrbanoKm: umbralMinimoUrbanoKm,
      );
      final claveLineal =
          TarifasTramosConfig.normalizarClaveVehiculo(claveVehiculo);
      final carroBands = tramos.ratesFor('Carro', porKmLocal: porKmLocal);
      final porKmCarroRef = carroBands != null && carroBands.isNotEmpty
          ? carroBands.last
          : TarifaModeloNacionalRd.porKmCarro.last;
      final porKmLineal = TarifaInterurbanoSeguridadService
          .acotarPorKmLinealInterurbano(
        claveVehiculo: claveLineal,
        porKmVehiculo: porKmLocal,
        porKmCarroReferencia: porKmCarroRef,
        distanciaKm: km,
        tramosKm: tramos.tramosKm,
      );
      return _lineal(
        km: km,
        baseRd: baseRd,
        porKm: porKmLineal,
        minimoRd: minimoRd,
        modo: 'lineal',
        esLargaDistancia: TarifasTramosConfig.esLargaDistanciaKm(
          km,
          tramos.tramosKm,
        ),
        tramosKm: tramos.tramosKm,
        claveVehiculo: claveLineal,
        porKmOriginal: porKmLocal,
        porKmAcotadoInterurbano: porKmLineal != porKmLocal,
      );
    }

    final expectedBands = tramos.tramosKm.length + 1;
    final claveNorm = TarifasTramosConfig.normalizarClaveVehiculo(claveVehiculo);
    final rawRates = tramos.ratesFor(claveNorm, porKmLocal: porKmLocal) ??
        tramos.ratesFor(claveVehiculo, porKmLocal: porKmLocal) ??
        TarifasTramosConfig.defaultRatesFor(
          porKmLocal: porKmLocal,
          tramos: tramos.tramosKm,
        );
    var rates = TarifasTramosConfig.normalizarRatesParaBandas(
      rates: rawRates,
      expectedBands: expectedBands,
      porKmLocal: porKmLocal,
      tramosKm: tramos.tramosKm,
    );

    final carroRates = tramos.ratesFor('Carro', porKmLocal: porKmLocal) ??
        TarifaModeloNacionalRd.porKmCarro;
    final carroBands = TarifasTramosConfig.normalizarRatesParaBandas(
      rates: carroRates,
      expectedBands: expectedBands,
      porKmLocal: porKmLocal,
      tramosKm: tramos.tramosKm,
    );
    rates = acotarRatesInterurbanoVsCarro(
      km: km,
      claveNorm: claveNorm,
      rates: rates,
      carroRates: carroBands,
      tramosKm: tramos.tramosKm,
    );

    final lineas = <Map<String, dynamic>>[];
    var kmRestante = km;
    var cursor = 0.0;
    var subtotalKm = 0.0;

    final etiquetas = tramos.etiquetasTramos();

    for (var i = 0; i < expectedBands; i++) {
      if (kmRestante <= 1e-9) break;
      final upper = i < tramos.tramosKm.length ? tramos.tramosKm[i] : double.infinity;
      final ancho = upper.isFinite ? (upper - cursor).clamp(0.0, double.infinity) : kmRestante;
      final kmTramo = kmRestante < ancho ? kmRestante : ancho;
      if (kmTramo <= 1e-9) {
        if (upper.isFinite) cursor = upper;
        continue;
      }
      final importe = kmTramo * rates[i];
      subtotalKm += importe;
      lineas.add(<String, dynamic>{
        'indice': i,
        'etiquetaTramo': i < etiquetas.length ? etiquetas[i] : 'Tramo $i',
        'desdeKm': double.parse(cursor.toStringAsFixed(2)),
        'hastaKm': double.parse((cursor + kmTramo).toStringAsFixed(2)),
        'km': double.parse(kmTramo.toStringAsFixed(2)),
        'porKm': rates[i],
        'importeRd': double.parse(importe.toStringAsFixed(2)),
      });
      kmRestante -= kmTramo;
      cursor += kmTramo;
      if (upper.isFinite && cursor >= upper - 1e-9) cursor = upper;
    }

    if (kmRestante > 1e-9) {
      final porKmFinal = rates.last;
      final importe = kmRestante * porKmFinal;
      subtotalKm += importe;
      lineas.add(<String, dynamic>{
        'indice': rates.length - 1,
        'etiquetaTramo':
            '${tramos.tramosKm.isNotEmpty ? tramos.tramosKm.last.toStringAsFixed(0) : '250'}+ km (cola)',
        'desdeKm': double.parse(cursor.toStringAsFixed(2)),
        'hastaKm': double.parse((cursor + kmRestante).toStringAsFixed(2)),
        'km': double.parse(kmRestante.toStringAsFixed(2)),
        'porKm': porKmFinal,
        'importeRd': double.parse(importe.toStringAsFixed(2)),
        'tramoCola': true,
      });
      kmRestante = 0;
    }

    var nucleo = baseRd + subtotalKm;
    final double umbralMinimoLarga = tramos.tramosKm.length >= 2
        ? tramos.tramosKm[1]
        : tramos.tramosKm.first;
    final bool esLarga = km > umbralMinimoLarga;
    final minimoAplicado = resolverMinimoAplicado(
      km: km,
      minimoLocalRd: minimoLocalRd,
      minimoLargaDistanciaRd: tramos.minimoLargaDistanciaRd,
      umbralLargaKm: umbralMinimoLarga,
      minimoDesdeUmbralUrbano: minimoUrbano,
      umbralMinimoUrbanoKm: umbralMinimoUrbanoKm,
    );
    final antesMinimo = nucleo;
    if (nucleo < minimoAplicado) nucleo = minimoAplicado;

    return TarifaNucleoResult(
      nucleoRd: double.parse(nucleo.toStringAsFixed(2)),
      usoTramos: true,
      desglose: <String, dynamic>{
        'modo': 'tramos',
        'distanciaKm': double.parse(km.toStringAsFixed(2)),
        'distanciaMedidaKm': double.parse(km.toStringAsFixed(2)),
        'claveVehiculo': claveNorm.isNotEmpty ? claveNorm : claveVehiculo,
        'baseRd': double.parse(baseRd.toStringAsFixed(2)),
        'subtotalKmRd': double.parse(subtotalKm.toStringAsFixed(2)),
        'minimoAplicadoRd': double.parse(minimoAplicado.toStringAsFixed(2)),
        'minimoForzado': nucleo > antesMinimo + 1e-6,
        'esLargaDistancia': esLarga,
        'tramosKm': tramos.tramosKm,
        'lineas': lineas,
        'nucleoRd': double.parse(nucleo.toStringAsFixed(2)),
      },
    );
  }

  /// Misma distancia Google → mismo $/km; limita clases XL en 50+ km.
  static List<double> acotarRatesInterurbanoVsCarro({
    required double km,
    required String claveNorm,
    required List<double> rates,
    required List<double> carroRates,
    required List<double> tramosKm,
  }) {
    if (!TarifasTramosConfig.esLargaDistanciaKm(km, tramosKm)) return rates;
    final factor =
        TarifaModeloNacionalRd.ratioMaxPorKmBandaVsCarro[claveNorm];
    if (factor == null || factor <= 1.01) return rates;
    final out = <double>[];
    for (var i = 0; i < rates.length; i++) {
      final carro = i < carroRates.length ? carroRates[i] : carroRates.last;
      final cap = carro * factor;
      out.add(rates[i] > cap ? cap : rates[i]);
    }
    return out;
  }

  static TarifaNucleoResult _lineal({
    required double km,
    required double baseRd,
    required double porKm,
    required double minimoRd,
    required String modo,
    required bool esLargaDistancia,
    required List<double> tramosKm,
    String? claveVehiculo,
    double? porKmOriginal,
    bool porKmAcotadoInterurbano = false,
  }) {
    var nucleo = baseRd + (km * porKm);
    final antes = nucleo;
    if (nucleo < minimoRd) nucleo = minimoRd;
    return TarifaNucleoResult(
      nucleoRd: double.parse(nucleo.toStringAsFixed(2)),
      usoTramos: false,
      desglose: <String, dynamic>{
        'modo': modo,
        'distanciaKm': double.parse(km.toStringAsFixed(2)),
        'baseRd': double.parse(baseRd.toStringAsFixed(2)),
        'porKm': porKm,
        if (porKmOriginal != null && porKmOriginal != porKm)
          'porKmAntesAcoteInterurbano': porKmOriginal,
        if (porKmAcotadoInterurbano) 'porKmAcotadoInterurbano': true,
        if (claveVehiculo != null && claveVehiculo.isNotEmpty)
          'claveVehiculo': claveVehiculo,
        'subtotalKmRd': double.parse((km * porKm).toStringAsFixed(2)),
        'minimoAplicadoRd': double.parse(minimoRd.toStringAsFixed(2)),
        'minimoForzado': nucleo > antes + 1e-6,
        'esLargaDistancia': esLargaDistancia,
        'tramosKm': tramosKm,
        'nucleoRd': double.parse(nucleo.toStringAsFixed(2)),
      },
    );
  }
}
