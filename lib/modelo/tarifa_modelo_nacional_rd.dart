/// Modelo nacional RD$: precio ≈ f(distancia Google), no por ruta fija.
///
/// Referencia mercado (Ensanche Luperón → destino, RD$ todo incluido típico).
abstract final class TarifaModeloNacionalRd {
  TarifaModeloNacionalRd._();

  /// Cortes de km (5 bandas). `esLargaDistancia` cuando km > [1] (50).
  static const List<double> tramosKm = <double>[20, 50, 100, 250];

  static const double baseCarroRd = 55;
  static const double baseMotorRd = 30;

  /// RD$/km por banda: 0–20, 20–50, 50–100, 100–250, 250+.
  static const List<double> porKmCarro = <double>[27, 25, 23, 26, 31];
  static const List<double> porKmMotor = <double>[14, 13, 12, 14, 17];

  /// Multiplicador máx. vs carro (misma ruta/hora) en interurbano largo.
  static const Map<String, double> ratioTopeFinalVsCarroInterurbano =
      <String, double>{
    'motor': 1.0,
    'Carro': 1.0,
    'Jeepeta': 1.12,
    'Minivan': 1.16,
    'Minibús': 1.35,
    'AutobusGuagua': 1.48,
  };

  /// Tope RD$/km por banda vs tarifas carro (evita guagua/minibús ×2 en 100+ km).
  static const Map<String, double> ratioMaxPorKmBandaVsCarro = <String, double>{
    'Jeepeta': 1.10,
    'Minivan': 1.14,
    'Minibús': 1.32,
    'AutobusGuagua': 1.42,
  };

  static List<double> porKmDesdeCarro(List<double> carro, double factor) {
    return carro
        .map(
          (e) => double.parse((e * factor).toStringAsFixed(2)),
        )
        .toList();
  }

  static List<double> porKmInterurbanoCompetitivo(String claveVehiculo) {
    final factor = ratioMaxPorKmBandaVsCarro[claveVehiculo];
    if (factor == null) return porKmCarro;
    return porKmDesdeCarro(porKmCarro, factor);
  }

  /// Bandas derivadas de [porKmCarro] (const para defaults locales).
  static const List<double> porKmJeepeta = <double>[
    29.7,
    27.5,
    25.3,
    28.6,
    34.1,
  ];
  static const List<double> porKmMinivan = <double>[
    30.78,
    28.5,
    26.22,
    29.64,
    35.34,
  ];
  static const List<double> porKmMinibus = <double>[
    35.64,
    33.0,
    30.36,
    34.32,
    40.92,
  ];
  static const List<double> porKmGuagua = <double>[
    38.34,
    35.5,
    32.66,
    36.92,
    44.02,
  ];

  /// Anclas observadas (km → precio mercado RD$), ordenadas por km.
  static const List<(double km, double precioRd)> anclasMercado = <(double, double)>[
    (10, 480),
    (25, 950),
    (35, 1042),
    (40, 1250),
    (65, 1998),
    (85, 2882),
    (100, 2320),
    (155, 4777),
    (180, 5683),
    (200, 6800),
    (230, 6700),
  ];

  /// Núcleo carro (base + tramos) sin demanda — referencia nacional.
  static double nucleoCarroSinDemanda(double km) {
    if (!km.isFinite || km <= 0) return baseCarroRd;
    final rates = porKmCarro;
    final cuts = tramosKm;
    var cursor = 0.0;
    var sub = 0.0;
    var restante = km;
    for (var i = 0; i < rates.length; i++) {
      if (restante <= 1e-9) break;
      final upper = i < cuts.length ? cuts[i] : double.infinity;
      final ancho =
          upper.isFinite ? (upper - cursor).clamp(0.0, restante) : restante;
      final uso = ancho < restante ? ancho : restante;
      sub += uso * rates[i];
      restante -= uso;
      cursor += uso;
      if (upper.isFinite && cursor >= upper - 1e-9) cursor = upper;
    }
    if (restante > 1e-9) sub += restante * rates.last;
    return baseCarroRd + sub;
  }

  /// Banda ±tolerancia alrededor del ancla más cercana o interpolación suave.
  static ({double min, double max}) bandaMercadoPrecioFinal(double km) {
    if (!km.isFinite || km <= 0) {
      return (min: 150, max: 400);
    }
    final keys = anclasMercado.map((e) => e.$1).toList();
    double precioEn(double k) {
      for (final a in anclasMercado) {
        if (a.$1 == k) return a.$2;
      }
      return anclasMercado.first.$2;
    }

    double ref;
    if (km <= keys.first) {
      ref = precioEn(keys.first) * (km / keys.first);
    } else if (km >= keys.last) {
      ref = precioEn(keys.last) * (km / keys.last);
    } else {
      var lo = keys.first;
      var hi = keys.last;
      for (final k in keys) {
        if (k <= km) lo = k;
        if (k >= km) {
          hi = k;
          break;
        }
      }
      final pLo = precioEn(lo);
      final pHi = precioEn(hi);
      final t = hi > lo ? (km - lo) / (hi - lo) : 0.0;
      ref = pLo + (pHi - pLo) * t;
    }
    // Variación por franja horaria / tapón en app real.
    return (min: ref * 0.88, max: ref * 1.22);
  }
}