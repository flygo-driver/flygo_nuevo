import 'tarifa_modelo_nacional_rd.dart';

/// Configuración admin de tarifas por tramos de distancia (`config/tarifas_tramos`).
class TarifasTramosConfig {
  const TarifasTramosConfig({
    required this.activo,
    required this.tramosKm,
    required this.minimoLargaDistanciaRd,
    required this.promoAplicaSoloTramoLocal,
    required this.porVehiculo,
    required this.distanciaMaximaCotizableKm,
  });

  final bool activo;
  final List<double> tramosKm;
  final double minimoLargaDistanciaRd;
  final bool promoAplicaSoloTramoLocal;
  /// Tope de seguridad RD (carretera); no es tope comercial — tramo 140+ sigue sin límite inferior.
  final double distanciaMaximaCotizableKm;

  /// Clave vehículo → lista RD$/km por tramo (longitud = tramosKm.length + 1).
  final Map<String, List<double>> porVehiculo;

  /// Nacional RD: 0–20, 20–50, 50–100, 100–250, 250+ km.
  static const List<double> tramosKmDefault = <double>[20, 50, 100, 250];
  static const double distanciaMaximaDefaultKm = 800;

  /// A partir de este km deja de ser tarifa solo urbana (bandas / interurbano).
  static double umbralInterurbanoKm(List<double> tramosKm) {
    if (tramosKm.length >= 2) return tramosKm[1];
    if (tramosKm.isNotEmpty) return tramosKm.first;
    return 50;
  }

  static bool esLargaDistanciaKm(double km, List<double> tramosKm) {
    if (!km.isFinite || km <= 0) return false;
    return km > umbralInterurbanoKm(tramosKm);
  }

  /// Si `activo` está apagado en Firebase pero hay bandas, interurbano sigue por tramos.
  bool debeCalcularConTramos({
    required double distanciaKm,
    required String claveVehiculo,
    required double porKmLocal,
  }) {
    final km = distanciaKm.isFinite && distanciaKm > 0 ? distanciaKm : 0.0;
    if (km <= 0) return false;
    if (activo) return true;
    if (km <= umbralInterurbanoKm(tramosKm)) return false;
    if (porVehiculo.isEmpty) return false;
    final rates = ratesFor(claveVehiculo, porKmLocal: porKmLocal);
    return rates != null && rates.isNotEmpty;
  }

  /// Completa vehículos faltantes con defaults nacionales (Minibús, Guagua, etc.).
  TarifasTramosConfig fusionadoConDefaultsNacional({bool forzarActivo = false}) {
    final defs = TarifasTramosConfig.defaultsPrueba();
    final merged = Map<String, List<double>>.from(defs.porVehiculo);
    for (final e in porVehiculo.entries) {
      if (e.value.isNotEmpty) {
        merged[e.key] = List<double>.from(e.value);
      }
    }
    return TarifasTramosConfig(
      activo: forzarActivo ? true : (activo || defs.activo),
      tramosKm: tramosKm.isNotEmpty ? tramosKm : defs.tramosKm,
      minimoLargaDistanciaRd: minimoLargaDistanciaRd,
      promoAplicaSoloTramoLocal: promoAplicaSoloTramoLocal,
      distanciaMaximaCotizableKm: distanciaMaximaCotizableKm,
      porVehiculo: merged,
    );
  }

  static TarifasTramosConfig inactiva() => const TarifasTramosConfig(
        activo: false,
        tramosKm: tramosKmDefault,
        minimoLargaDistanciaRd: 1200,
        promoAplicaSoloTramoLocal: true,
        porVehiculo: <String, List<double>>{},
        distanciaMaximaCotizableKm: distanciaMaximaDefaultKm,
      );

  /// Defaults locales si Firestore falla: tramos nacionales activos (evita lineal 27×km).
  static TarifasTramosConfig defaultsPrueba() => const TarifasTramosConfig(
        activo: true,
        tramosKm: tramosKmDefault,
        minimoLargaDistanciaRd: 1200,
        promoAplicaSoloTramoLocal: true,
        distanciaMaximaCotizableKm: distanciaMaximaDefaultKm,
        porVehiculo: <String, List<double>>{
          'Carro': TarifaModeloNacionalRd.porKmCarro,
          'Jeepeta': TarifaModeloNacionalRd.porKmJeepeta,
          'Minivan': TarifaModeloNacionalRd.porKmMinivan,
          'Minibús': TarifaModeloNacionalRd.porKmMinibus,
          'AutobusGuagua': TarifaModeloNacionalRd.porKmGuagua,
          'motor': TarifaModeloNacionalRd.porKmMotor,
          'carro': TarifaModeloNacionalRd.porKmCarro,
          'jeepeta': TarifaModeloNacionalRd.porKmJeepeta,
          'minivan': TarifaModeloNacionalRd.porKmMinivan,
          'bus': TarifaModeloNacionalRd.porKmGuagua,
        },
      );

  static TarifasTramosConfig fromFirestore(Map<String, dynamic>? data) {
    if (data == null || data.isEmpty) return inactiva();

    final tramosRaw = data['tramosKm'];
    final List<double> tramos = <double>[];
    if (tramosRaw is List) {
      for (final v in tramosRaw) {
        if (v is num && v.isFinite && v > 0) tramos.add(v.toDouble());
      }
      tramos.sort();
    }
    if (tramos.isEmpty) tramos.addAll(tramosKmDefault);

    final porVehiculo = _fusionarPorVehiculoDesdeFirestore(
      data['porVehiculo'],
      tramos.length + 1,
    );

    final minLarga = (data['minimoLargaDistanciaRd'] as num?)?.toDouble();
    final maxKm = (data['distanciaMaximaCotizableKm'] as num?)?.toDouble();
    final activo = _resolverActivoDesdeFirestore(data, porVehiculo);
    return TarifasTramosConfig(
      activo: activo,
      tramosKm: tramos,
      minimoLargaDistanciaRd:
          (minLarga != null && minLarga > 0) ? minLarga : 1200,
      promoAplicaSoloTramoLocal: data['promoAplicaSoloTramoLocal'] != false,
      porVehiculo: porVehiculo,
      distanciaMaximaCotizableKm: (maxKm != null && maxKm >= 100)
          ? maxKm
          : distanciaMaximaDefaultKm,
    );
  }

  Map<String, dynamic> toFirestore() {
    final porVehiculoMap = <String, dynamic>{};
    for (final e in porVehiculo.entries) {
      porVehiculoMap[e.key] = <String, dynamic>{'porKmPorTramo': e.value};
    }
    return <String, dynamic>{
      'activo': activo,
      'tramosKm': tramosKm,
      'minimoLargaDistanciaRd': minimoLargaDistanciaRd,
      'promoAplicaSoloTramoLocal': promoAplicaSoloTramoLocal,
      'distanciaMaximaCotizableKm': distanciaMaximaCotizableKm,
      'porVehiculo': porVehiculoMap,
      'version': 1,
    };
  }

  /// Etiquetas legibles por tramo (último = "140+ km" si el límite es 140).
  List<String> etiquetasTramos() {
    if (tramosKm.isEmpty) return const <String>['Total'];
    final out = <String>[];
    var desde = 0.0;
    for (var i = 0; i < tramosKm.length; i++) {
      final hasta = tramosKm[i];
      out.add('${desde.toStringAsFixed(0)}–${hasta.toStringAsFixed(0)} km');
      desde = hasta;
    }
    out.add('${desde.toStringAsFixed(0)}+ km');
    return out;
  }

  static String normalizarClaveVehiculo(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return t;
    final lower = t.toLowerCase();
    if (lower.contains('motor') || lower.contains('moto')) return 'motor';
    if (lower.contains('jeep')) return 'Jeepeta';
    if (lower.contains('minivan')) return 'Minivan';
    if (lower.contains('minib')) return 'Minibús';
    if (lower.contains('guagua') ||
        lower.contains('autobus') ||
        lower.contains('autobús') ||
        lower.contains('bus')) {
      return 'AutobusGuagua';
    }
    if (lower == 'carro' || lower.contains('carro')) return 'Carro';
    return t;
  }

  List<double>? ratesFor(String claveVehiculo, {required double porKmLocal}) {
    final key = normalizarClaveVehiculo(claveVehiculo);
    if (key.isEmpty) return null;
    final direct = porVehiculo[key];
    if (direct != null && direct.isNotEmpty) return direct;

    final lower = key.toLowerCase();
    for (final e in porVehiculo.entries) {
      if (e.key.toLowerCase() == lower) return e.value;
    }
    return null;
  }

  bool distanciaCotizable(double km) =>
      km.isFinite && km > 0 && km <= distanciaMaximaCotizableKm + 1e-6;

  /// Fusiona claves duplicadas (`Carro` vs `carro` admin legacy).
  /// Admin legacy dejó `activo: false` con bandas nacionales — interurbano debe usar tramos.
  static bool _resolverActivoDesdeFirestore(
    Map<String, dynamic> data,
    Map<String, List<double>> porVehiculo,
  ) {
    if (data['activo'] != false) return true;
    final carro = porVehiculo['Carro'];
    if (carro != null &&
        carro.length >= tramosKmDefault.length + 1 &&
        carro.isNotEmpty &&
        carro.first >= 26 &&
        carro.first <= 28) {
      return true;
    }
    return false;
  }

  static Map<String, List<double>> _fusionarPorVehiculoDesdeFirestore(
    Object? pv,
    int expectedBands,
  ) {
    final porVehiculo = <String, List<double>>{};
    if (pv is! Map) return porVehiculo;
    for (final entry in pv.entries) {
      final key = entry.key.toString().trim();
      if (key.isEmpty) continue;
      final rates = _parseRates(entry.value, expectedBands);
      if (rates == null || rates.isEmpty) continue;
      final canon = normalizarClaveVehiculo(key);
      if (canon.isEmpty) continue;
      final prev = porVehiculo[canon];
      if (prev == null || _prefiereRatesParaBandas(canon, rates, prev)) {
        porVehiculo[canon] = rates;
      }
    }
    return porVehiculo;
  }

  static bool _prefiereRatesParaBandas(
    String canon,
    List<double> candidate,
    List<double> incumbent,
  ) {
    if (canon == 'Carro') {
      final candNacional = candidate.isNotEmpty && candidate.first == 27;
      final incNacional = incumbent.isNotEmpty && incumbent.first == 27;
      if (candNacional && !incNacional) return true;
      if (!candNacional && incNacional) return false;
    }
    final sumC = candidate.fold<double>(0, (a, b) => a + b);
    final sumI = incumbent.fold<double>(0, (a, b) => a + b);
    return sumC <= sumI;
  }

  static List<double>? _parseRates(Object? raw, int expectedLen) {
    List<double>? leerLista(List list) {
      final out = <double>[];
      for (final v in list) {
        if (v is num && v.isFinite && v >= 0) out.add(v.toDouble());
      }
      return out.isEmpty ? null : out;
    }

    if (raw is List) {
      final out = leerLista(raw);
      if (out == null) return null;
      return extenderRatesABandas(out, expectedLen);
    }

    if (raw is! Map) return null;
    final listRaw = raw['porKmPorTramo'];
    if (listRaw is! List) return null;
    final out = leerLista(listRaw);
    if (out == null) return null;
    return extenderRatesABandas(out, expectedLen);
  }

  /// Rellena con el último $/km o recorta para coincidir con `tramosKm.length + 1`.
  static List<double> extenderRatesABandas(
    List<double> rates,
    int expectedLen,
  ) {
    if (expectedLen <= 0 || rates.isEmpty) return List<double>.from(rates);
    if (rates.length == expectedLen) return List<double>.from(rates);
    if (rates.length > expectedLen) {
      return rates.sublist(0, expectedLen);
    }
    final last = rates.last;
    final out = List<double>.from(rates);
    while (out.length < expectedLen) {
      out.add(last);
    }
    return out;
  }

  /// Alinea tarifas por banda (admin, defaults o Firestore incompleto).
  static List<double> normalizarRatesParaBandas({
    required List<double> rates,
    required int expectedBands,
    required double porKmLocal,
    required List<double> tramosKm,
  }) {
    if (rates.isEmpty) {
      return defaultRatesFor(porKmLocal: porKmLocal, tramos: tramosKm);
    }
    return extenderRatesABandas(rates, expectedBands);
  }

  static List<double> defaultRatesFor({
    required double porKmLocal,
    List<double> tramos = tramosKmDefault,
  }) {
    final n = tramos.length + 1;
    const factors = <double>[1.0, 1.8, 2.4, 2.88, 3.15, 3.4];
    final out = <double>[];
    for (var i = 0; i < n; i++) {
      final factor = i < factors.length ? factors[i] : factors.last;
      out.add(double.parse((porKmLocal * factor).toStringAsFixed(4)));
    }
    return out;
  }
}
