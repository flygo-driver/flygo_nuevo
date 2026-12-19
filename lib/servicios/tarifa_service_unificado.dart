import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
// ✅ Eliminado import no utilizado de turismo_catalogo_rd.dart

import '../modelo/tarifas_dinamicas_config.dart';
import 'tarifas_dinamicas_config_service.dart';
import '../modelo/tarifas_tramos_config.dart';
import '../modelo/recargo_condiciones_cotizacion.dart';
import 'directions_service.dart';
import 'recargo_condiciones_service.dart';
import '../modelo/franjas_horarias_tarifa.dart';
import 'tarifa_demanda_service.dart';
import 'tarifa_urbana_tiempo.dart';
import 'tarifas_tramos_calculo.dart';
import 'tarifa_interurbano_seguridad_service.dart';
import 'tarifa_inteligente_service.dart';
import '../modelo/zonas_premium_rd.dart';
import 'tarifa_trayecto_geo_orquestador.dart';
import 'tarifa_mercado_rd_service.dart';

class TarifaServiceUnificado {
  static final TarifaServiceUnificado _instance =
      TarifaServiceUnificado._internal();
  factory TarifaServiceUnificado() => _instance;
  TarifaServiceUnificado._internal();

  // Caché en memoria
  Map<String, dynamic>? _cacheGeneral;
  Map<String, dynamic>? _cacheTurismo;
  Map<String, dynamic>? _cachePromo;
  TarifasTramosConfig? _cacheTramos;
  DateTime? _lastFetchGeneral;
  DateTime? _lastFetchTurismo;
  DateTime? _lastFetchTramos;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _promoConfigSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _tramosConfigSub;

  /// Último desglose de cotización (solo lectura; se resetea en cada cálculo).
  Map<String, dynamic>? ultimoDesgloseCotizacion;

  static const Duration _cacheDuration = Duration(minutes: 5);

  /// Interpreta `activa` del doc `config/promociones` (bool, string o num).
  static bool promoActivaDesdeConfig(Map<String, dynamic> cfg) {
    final v = cfg['activa'];
    if (v is bool) return v;
    if (v is String) return v.trim().toLowerCase() == 'true';
    if (v is num) return v != 0;
    return false;
  }

  static Map<String, dynamic> _promoInactivaDefault() => <String, dynamic>{
        'activa': false,
        'm': 3,
        'k': 1,
        'porcentaje': 15,
        'modo': '3x1',
        'tipo': 'mxk',
      };

  void _ensurePromoConfigListener() {
    if (_promoConfigSub != null) return;
    _promoConfigSub = FirebaseFirestore.instance
        .collection('config')
        .doc('promociones')
        .snapshots()
        .listen(
      (doc) {
        if (doc.exists && doc.data() != null) {
          _cachePromo = Map<String, dynamic>.from(doc.data()!);
        } else {
          _cachePromo = Map<String, dynamic>.from(_promoInactivaDefault());
        }
      },
      onError: (_) {},
    );
  }

  // ==============================================================
  // TARIFAS POR TIPO DE VEHÍCULO PARA SERVICIOS NORMALES
  // ==============================================================
  static const Map<String, Map<String, double>> _tarifasVehiculos = {
    'Carro': {'base': 50.0, 'porKm': 22.0, 'minimo': 150.0},
    'Jeepeta': {'base': 80.0, 'porKm': 30.0, 'minimo': 200.0},
    'Minibús': {'base': 85.0, 'porKm': 32.0, 'minimo': 280.0},
    'Minivan': {'base': 100.0, 'porKm': 31.0, 'minimo': 250.0},
    'AutobusGuagua': {'base': 95.0, 'porKm': 34.0, 'minimo': 320.0},
  };

  // Fallbacks para servicios generales (combinado)
  static const Map<String, Map<String, double>> _fallbackGeneral = {
    'Carro': {'base': 50.0, 'porKm': 22.0, 'minimo': 150.0},
    'Jeepeta': {'base': 80.0, 'porKm': 30.0, 'minimo': 200.0},
    'Minibús': {'base': 85.0, 'porKm': 32.0, 'minimo': 280.0},
    'Minivan': {'base': 100.0, 'porKm': 31.0, 'minimo': 250.0},
    'AutobusGuagua': {'base': 95.0, 'porKm': 34.0, 'minimo': 320.0},
    'motor': {'base': 30.0, 'porKm': 12.0, 'minimo': 80.0},
  };

  // Fallbacks para turismo (cada vehículo con sus propios campos)
  static const Map<String, Map<String, dynamic>> _fallbackTurismo = {
    'carro': {
      'activo': true,
      'tarifaBase': 100.0,
      'tarifaKm': 25.0,
      'cobraPeaje': true,
      'precioMinimo': 300.0,
    },
    'jeepeta': {
      'activo': true,
      'tarifaBase': 150.0,
      'tarifaKm': 30.0,
      'cobraPeaje': true,
      'precioMinimo': 400.0,
    },
    'minivan': {
      'activo': true,
      'tarifaBase': 200.0,
      'tarifaKm': 35.0,
      'cobraPeaje': true,
      'precioMinimo': 500.0,
    },
    'bus': {
      'activo': true,
      'tarifaBase': 300.0,
      'tarifaKm': 40.0,
      'cobraPeaje': true,
      'precioMinimo': 600.0,
    },
  };

  // ==============================================================
  // 🔥 MAPEO DE SUBTIPOS DE DESTINO A TIPOS DE VEHÍCULO
  // ==============================================================
  static const Map<String, String> _mapeoSubtipoAVehiculo = {
    // Aeropuertos y transporte - usar carro por defecto
    'AEROPUERTO': 'carro',
    'MUELLE': 'carro',

    // Zonas urbanas - carro
    'ZONA_COLONIAL': 'carro',
    'CIUDAD': 'carro',

    // Playas - jeepeta es mejor para terrenos playeros
    'PLAYA': 'jeepeta',
    'RESORT': 'jeepeta',

    // Hoteles - carro
    'HOTEL': 'carro',

    // Tours - según el tipo pueden variar, pero jeepeta es versátil
    'TOUR': 'jeepeta',

    // Parques y naturaleza - jeepeta para terrenos variados
    'PARQUE': 'jeepeta',
    'MONTANA': 'jeepeta',
    'CASCADA': 'jeepeta',
    'LAGO': 'jeepeta',

    // Museos y atracciones urbanas - carro
    'MUSEO': 'carro',
    'ATRACCION': 'carro',
  };

  Future<Map<String, dynamic>> _getTarifasGenerales() async {
    if (_cacheGeneral != null &&
        _lastFetchGeneral != null &&
        DateTime.now().difference(_lastFetchGeneral!) < _cacheDuration) {
      return _cacheGeneral!;
    }
    return _recargarGenerales();
  }

  Future<Map<String, dynamic>> _getTarifasTurismo() async {
    if (_cacheTurismo != null &&
        _lastFetchTurismo != null &&
        DateTime.now().difference(_lastFetchTurismo!) < _cacheDuration) {
      return _cacheTurismo!;
    }
    return _recargarTurismo();
  }

  Future<Map<String, dynamic>> _getConfigPromo() async {
    _ensurePromoConfigListener();
    if (_cachePromo != null) return _cachePromo!;
    return _recargarPromo();
  }

  /// Limpia caché en memoria (no toca listeners).
  void invalidarCacheTarifas() {
    _cacheGeneral = null;
    _cacheTurismo = null;
    _lastFetchGeneral = null;
    _lastFetchTurismo = null;
    _cacheTramos = null;
    _lastFetchTramos = null;
  }

  /// Invalida y vuelve a leer servidor (tramos, general, turismo, promo).
  Future<void> recargarConfiguracionTarifas() async {
    _ensureTramosConfigListener();
    invalidarCacheTarifas();
    await recargar();
    await TarifasDinamicasConfigService.ensureStarted();
  }

  /// Siempre servidor antes de cotizar — sin ventana de 5 min.
  Future<void> prepararConfigParaCotizacion() async {
    _ensureTramosConfigListener();
    _cacheTramos = null;
    _lastFetchTramos = null;
    _cacheGeneral = null;
    _lastFetchGeneral = null;
    await Future.wait([
      _recargarTramos(),
      _recargarGenerales(),
      TarifasDinamicasConfigService.refrescarDesdeServidor(),
    ]);
  }

  static bool _esLargaParaCotizacion({
    required double distanciaKm,
    required TarifasTramosConfig tramos,
    required Map<String, dynamic> desgloseNucleo,
  }) {
    return desgloseNucleo['esLargaDistancia'] == true ||
        TarifasTramosConfig.esLargaDistanciaKm(distanciaKm, tramos.tramosKm);
  }

  /// Resumen corto para snack debug (Programar Viaje).
  String resumenDebugConfigTarifas() {
    final t = _cacheTramos ?? TarifasTramosConfig.defaultsPrueba();
    final carro = t.porVehiculo['Carro'];
    final modo = ultimoDesgloseCotizacion?['modo']?.toString() ?? '—';
    final origen = ultimoDesgloseCotizacion?['nucleoOrigen']?.toString();
    final td = ultimoDesgloseCotizacion?['tarifaDemanda'];
    final surge = td is Map ? td['factorSurgeLarga'] : null;
    final nucleo = ultimoDesgloseCotizacion?['nucleoRd'];
    final km = ultimoDesgloseCotizacion?['distanciaCotizadaKm'];
    final activoCalculo = ultimoDesgloseCotizacion?['tramosActivoEnCalculo'];
    return 'tramos activo=${t.activo} calc=$activoCalculo Carro=$carro | '
        'km=$km modo=$modo${origen != null ? ' ($origen)' : ''} | '
        'núcleo=$nucleo | surge=$surge | total=${ultimoDesgloseCotizacion?['totalRd']}';
  }

  TarifasTramosConfig? get tramosConfigEnMemoria => _cacheTramos;

  Future<void> recargar() async {
    await Future.wait([
      _recargarGenerales(),
      _recargarTurismo(),
      _recargarPromo(),
      _recargarTramos(),
    ]);
  }

  void _ensureTramosConfigListener() {
    if (_tramosConfigSub != null) return;
    _tramosConfigSub = FirebaseFirestore.instance
        .collection('config')
        .doc('tarifas_tramos')
        .snapshots()
        .listen(
      (doc) {
        final raw = doc.data();
        if (!doc.exists || raw == null || raw.isEmpty) {
          _cacheTramos = TarifasTramosConfig.defaultsPrueba();
        } else {
          _cacheTramos = _parseTramosConfig(raw);
        }
        _lastFetchTramos = DateTime.now();
      },
      onError: (_) {},
    );
  }

  TarifasTramosConfig _parseTramosConfig(Map<String, dynamic> data) {
    final parsed = TarifasTramosConfig.fromFirestore(data);
    return parsed.fusionadoConDefaultsNacional(
      forzarActivo: parsed.activo,
    );
  }

  Future<Map<String, dynamic>> _recargarGenerales() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('tarifas')
          .doc('general')
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 8));

      if (doc.exists) {
        _cacheGeneral = Map<String, dynamic>.from(doc.data()!);
      } else {
        _cacheGeneral = Map<String, dynamic>.from(_fallbackGeneral);
        await FirebaseFirestore.instance
            .collection('tarifas')
            .doc('general')
            .set(_fallbackGeneral);
      }
    } catch (e) {
      _cacheGeneral = Map<String, dynamic>.from(_fallbackGeneral);
    }
    _lastFetchGeneral = DateTime.now();
    return _cacheGeneral!;
  }

  Future<Map<String, dynamic>> _recargarTurismo() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('tarifa_turismo')
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 8));

      if (snapshot.docs.isNotEmpty) {
        final Map<String, dynamic> mapa = {};
        for (final doc in snapshot.docs) {
          mapa[doc.id] = doc.data();
        }
        _cacheTurismo = mapa;
      } else {
        final batch = FirebaseFirestore.instance.batch();
        for (final entry in _fallbackTurismo.entries) {
          final docRef = FirebaseFirestore.instance
              .collection('tarifa_turismo')
              .doc(entry.key);
          batch.set(docRef, entry.value);
        }
        await batch.commit();
        _cacheTurismo = Map<String, dynamic>.from(_fallbackTurismo);
      }
    } catch (e) {
      _cacheTurismo = Map<String, dynamic>.from(_fallbackTurismo);
    }
    _lastFetchTurismo = DateTime.now();
    return _cacheTurismo!;
  }

  Future<Map<String, dynamic>> _recargarPromo() async {
    _ensurePromoConfigListener();
    try {
      final doc = await FirebaseFirestore.instance
          .collection('config')
          .doc('promociones')
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 8));

      if (doc.exists) {
        _cachePromo = Map<String, dynamic>.from(doc.data()!);
      } else {
        _cachePromo = Map<String, dynamic>.from(_promoInactivaDefault());
      }
    } catch (e) {
      _cachePromo = Map<String, dynamic>.from(_promoInactivaDefault());
    }
    return _cachePromo!;
  }

  Future<TarifasTramosConfig> _getTarifasTramos({
    bool forzarServidor = false,
  }) async {
    if (!forzarServidor &&
        _cacheTramos != null &&
        _lastFetchTramos != null &&
        DateTime.now().difference(_lastFetchTramos!) < _cacheDuration) {
      return _cacheTramos!;
    }
    return _recargarTramos();
  }

  Future<TarifasTramosConfig> _recargarTramos() async {
    _ensureTramosConfigListener();
    try {
      final doc = await FirebaseFirestore.instance
          .collection('config')
          .doc('tarifas_tramos')
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 8));
      final data = doc.data();
      if (!doc.exists || data == null || data.isEmpty) {
        _cacheTramos = TarifasTramosConfig.defaultsPrueba();
      } else {
        _cacheTramos = _parseTramosConfig(data);
      }
    } catch (_) {
      _cacheTramos = TarifasTramosConfig.defaultsPrueba();
    }
    _lastFetchTramos = DateTime.now();
    return _cacheTramos!;
  }

  double get distanciaMaximaCotizableKm =>
      _cacheTramos?.distanciaMaximaCotizableKm ??
      TarifasTramosConfig.distanciaMaximaDefaultKm;

  /// Resuelve base/porKm/mínimo para taxi normal con aliases Firestore + fallback local.
  static Map<String, double> tarifaNormalVehiculo(
    String tipoVehiculo,
    Map<String, dynamic> tarifasFirestore,
  ) {
    const Map<String, double> fallbackCarro = <String, double>{
      'base': 50.0,
      'porKm': 22.0,
      'minimo': 150.0,
    };

    Map<String, double> fromRaw(Map raw) {
      double rd(String k, double fb) {
        final v = raw[k];
        if (v is num && v.isFinite) return v.toDouble();
        return fb;
      }

      return <String, double>{
        'base': rd('base', fallbackCarro['base']!),
        'porKm': rd('porKm', fallbackCarro['porKm']!),
        'minimo': rd('minimo', fallbackCarro['minimo']!),
      };
    }

    final String clave =
        TarifasTramosConfig.normalizarClaveVehiculo(tipoVehiculo);
    final Set<String> candidates = <String>{
      if (clave.isNotEmpty) clave,
      tipoVehiculo.trim(),
      if (clave == 'AutobusGuagua') ...<String>[
        'AutobusGuagua',
        'Autobús/Guagua',
        'Autobús',
        'Guagua',
      ],
    };

    for (final String k in candidates) {
      if (k.isEmpty) continue;
      final dynamic raw = tarifasFirestore[k];
      if (raw is Map) return fromRaw(Map<String, dynamic>.from(raw));
    }

    for (final MapEntry<String, Map<String, double>> e
        in _tarifasVehiculos.entries) {
      if (e.key.toLowerCase() == clave.toLowerCase()) {
        return Map<String, double>.from(e.value);
      }
    }

    return Map<String, double>.from(
      _tarifasVehiculos[clave] ??
          _tarifasVehiculos['Carro'] ??
          fallbackCarro,
    );
  }

  /// Taxi normal Carro sin promo (referencia Bola / legacy sync). Usa caché en memoria.
  static double precioNormalCarroReferenciaSync(double distanciaKm) {
    final double km =
        distanciaKm.isFinite && distanciaKm > 0 ? distanciaKm : 0.0;
    if (km <= 0) return 0.0;
    final Map<String, dynamic> tarifas =
        _instance._cacheGeneral ?? Map<String, dynamic>.from(_fallbackGeneral);
    final TarifasTramosConfig tramos =
        _instance._cacheTramos ?? TarifasTramosConfig.defaultsPrueba();
    final Map<String, double> t = tarifaNormalVehiculo('Carro', tarifas);
    final TarifaNucleoResult r = TarifasTramosCalculo.calcularConAntifalloInterurbano(
      distanciaKm: km,
      baseRd: t['base']!,
      porKmLocal: t['porKm']!,
      minimoLocalRd: t['minimo']!,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );
    return r.nucleoRd;
  }

  /// Taxi normal Carro sin promo, con tarifas frescas desde Firestore.
  static Future<double> precioNormalCarroReferencia(double distanciaKm) async {
    if (distanciaKm <= 0 || !distanciaKm.isFinite) return 0.0;
    final TarifaServiceUnificado s = TarifaServiceUnificado();
    await s.recargar();
    final ({double precio, Map<String, dynamic>? desglose}) r =
        await s.calcularPrecioConDesglose(
      tipoServicio: 'normal',
      tipoVehiculo: 'Carro',
      distanciaKm: distanciaKm,
      aplicarPromo: false,
    );
    return r.precio;
  }

  double _aplicarDescuento(double precio, int contadorViajes) {
    if (_cachePromo == null) return precio;

    final bool activa = promoActivaDesdeConfig(_cachePromo!);
    if (!activa) return precio;

    final int m = _cachePromo!['m'] ?? 3;
    final int k = _cachePromo!['k'] ?? 1;
    final int porcentaje = _cachePromo!['porcentaje'] ?? 15;

    final int mFinal = m < 1 ? 1 : m;
    final int kFinal = k < 1 ? 1 : k;
    final int porcentajeFinal = porcentaje.clamp(0, 95);

    final int ciclo = mFinal + kFinal;
    final int contadorEfectivo = contadorViajes <= 0 ? 1 : contadorViajes;
    final int posicion = (contadorEfectivo - 1) % ciclo + 1;

    if (posicion <= mFinal) {
      return precio * (100 - porcentajeFinal) / 100;
    }

    return precio;
  }

  /// Turismo: **ida** = tarifa por distancia (núcleo con mínimo). **Ida y vuelta** = esa tarifa + **½** para la vuelta (1,5× el núcleo).
  /// El **peaje** no se multiplica por ese factor: ida suma [peaje] una vez; ida y vuelta suma **2× peaje** cuando `cobraPeaje`.
  double _turismoNucleoIdaVueltaYPeaje({
    required double nucleoTrayecto,
    required bool idaVuelta,
    required double peaje,
    required bool cobraPeaje,
  }) {
    final toll = (cobraPeaje && peaje > 0) ? peaje : 0.0;
    if (!idaVuelta) {
      return nucleoTrayecto + toll;
    }
    return nucleoTrayecto + 0.5 * nucleoTrayecto + toll * 2;
  }

  /// Calcula precio final y deja [ultimoDesgloseCotizacion] con el detalle.
  ///
  /// [forzarTarifaUrbanaLocal]: multiparada compacta en ciudad — solo tarifa
  /// local (base + km × porKm), sin bandas interurbanas.
  Future<({double precio, Map<String, dynamic>? desglose})>
      calcularPrecioConDesglose({
    required String tipoServicio,
    String? tipoVehiculo,
    String? subtipoTurismo,
    required double distanciaKm,
    bool idaVuelta = false,
    double peaje = 0.0,
    int contadorViajes = 1,
    bool aplicarPromo = true,
    bool forzarTarifaUrbanaLocal = false,
    bool aplicarRecargoCondiciones = true,
    bool aplicarTopeInterurbanoSeguridad = true,
    DirectionsResult? directionsCotizacion,
    double? latOrigenCotizacion,
    double? lonOrigenCotizacion,
    double? latDestinoCotizacion,
    double? lonDestinoCotizacion,
    DateTime? momentoRecogidaHoraPico,
  }) async {
    ultimoDesgloseCotizacion = null;
    if (!forzarTarifaUrbanaLocal) {
      await prepararConfigParaCotizacion();
    }
    final TarifasTramosConfig tramosRaw = forzarTarifaUrbanaLocal
        ? await _getTarifasTramos(forzarServidor: true)
        : (_cacheTramos ?? await _getTarifasTramos(forzarServidor: true));
    final TarifasTramosConfig tramos = forzarTarifaUrbanaLocal
        ? TarifasTramosConfig.inactiva()
        : tramosRaw.fusionadoConDefaultsNacional(forzarActivo: tramosRaw.activo);
    double precioBase;
    Map<String, dynamic> desgloseNucleo;
    bool esLargaDistancia = false;
    bool promoSoloLocal = false;
    String claveVehiculoCotizacion = 'Carro';
    double baseVehiculoCot = 50;
    double porKmVehiculoCot = 22;
    double minimoVehiculoCot = 150;

    // ===== TURISMO =====
    if (tipoServicio == 'turismo') {
      final String subtipoNormalizado = _normalizarSubtipo(subtipoTurismo);
      final String vehiculoParaConfig =
          tipoVehiculo ?? _mapeoSubtipoAVehiculo[subtipoNormalizado] ?? 'carro';

      final tarifas = await _getTarifasTurismo();
      final config = tarifas[vehiculoParaConfig];

      if (config == null) {
        final fallback = await _calcularPrecioTurismoFallbackConDesglose(
          tipoVehiculo: vehiculoParaConfig,
          distanciaKm: distanciaKm,
          idaVuelta: idaVuelta,
          peaje: peaje,
          contadorViajes: contadorViajes,
          tramos: tramos,
        );
        return (precio: fallback.precio, desglose: fallback.desglose);
      }

      final activo = config['activo'] ?? true;
      if (!activo) {
        final fallback = await _calcularPrecioTurismoFallbackConDesglose(
          tipoVehiculo: vehiculoParaConfig,
          distanciaKm: distanciaKm,
          idaVuelta: idaVuelta,
          peaje: peaje,
          contadorViajes: contadorViajes,
          tramos: tramos,
        );
        return (precio: fallback.precio, desglose: fallback.desglose);
      }

      final base = (config['tarifaBase'] as num).toDouble();
      final porKm = (config['tarifaKm'] as num).toDouble();
      final minimo = (config['precioMinimo'] as num).toDouble();
      final cobraPeaje = config['cobraPeaje'] ?? true;
      claveVehiculoCotizacion = TarifasTramosConfig.normalizarClaveVehiculo(
        vehiculoParaConfig,
      );
      baseVehiculoCot = base;
      porKmVehiculoCot = porKm;

      final nucleoRes = TarifasTramosCalculo.calcularConAntifalloInterurbano(
        distanciaKm: distanciaKm,
        baseRd: base,
        porKmLocal: porKm,
        minimoLocalRd: minimo,
        tramos: tramos,
        claveVehiculo: vehiculoParaConfig,
      );
      desgloseNucleo = nucleoRes.desglose;
      esLargaDistancia = _esLargaParaCotizacion(
        distanciaKm: distanciaKm,
        tramos: tramos,
        desgloseNucleo: desgloseNucleo,
      );
      desgloseNucleo['esLargaDistancia'] = esLargaDistancia;
      promoSoloLocal = tramos.promoAplicaSoloTramoLocal;

      var nucleoTrayecto = nucleoRes.nucleoRd;
      final urbanoTurismo = _nucleoUrbanoConTrafico(
        directions: directionsCotizacion,
        esLargaDistancia: esLargaDistancia,
        distanciaKm: distanciaKm,
        tramosKm: tramos.tramosKm,
        baseRd: base,
        porKmLocal: porKm,
        minimoLocalRd: minimo,
        claveVehiculo: vehiculoParaConfig,
        precioKm: nucleoTrayecto,
        desgloseKm: desgloseNucleo,
      );
      nucleoTrayecto = urbanoTurismo.precio;
      desgloseNucleo = urbanoTurismo.desglose;
      nucleoTrayecto = _ajustarNucleoUrbanoSinDirections(
        nucleoRd: nucleoTrayecto,
        esLargaDistancia: esLargaDistancia,
        directions: directionsCotizacion,
        desglose: desgloseNucleo,
      );

      precioBase = _turismoNucleoIdaVueltaYPeaje(
        nucleoTrayecto: nucleoTrayecto,
        idaVuelta: idaVuelta,
        peaje: peaje,
        cobraPeaje: cobraPeaje,
      );
    }

    // ===== MOTOR =====
    else if (tipoServicio == 'motor') {
      final tarifas = await _getTarifasGenerales();
      final config = tarifas['motor'];

      if (config == null) {
        throw ArgumentError('Configuración de motor no encontrada');
      }

      final base = (config['base'] as num).toDouble();
      final porKm = (config['porKm'] as num).toDouble();
      final minimo = (config['minimo'] as num).toDouble();
      claveVehiculoCotizacion = 'motor';
      baseVehiculoCot = base;
      porKmVehiculoCot = porKm;
      minimoVehiculoCot = minimo;

      final nucleoRes = TarifasTramosCalculo.calcularConAntifalloInterurbano(
        distanciaKm: distanciaKm,
        baseRd: base,
        porKmLocal: porKm,
        minimoLocalRd: minimo,
        tramos: tramos,
        claveVehiculo: 'motor',
      );
      desgloseNucleo = nucleoRes.desglose;
      esLargaDistancia = _esLargaParaCotizacion(
        distanciaKm: distanciaKm,
        tramos: tramos,
        desgloseNucleo: desgloseNucleo,
      );
      desgloseNucleo['esLargaDistancia'] = esLargaDistancia;
      promoSoloLocal = tramos.promoAplicaSoloTramoLocal;
      precioBase = nucleoRes.nucleoRd;
      final urbanoMotor = _nucleoUrbanoConTrafico(
        directions: directionsCotizacion,
        esLargaDistancia: esLargaDistancia,
        distanciaKm: distanciaKm,
        tramosKm: tramos.tramosKm,
        baseRd: base,
        porKmLocal: porKm,
        minimoLocalRd: minimo,
        claveVehiculo: 'motor',
        precioKm: precioBase,
        desgloseKm: desgloseNucleo,
      );
      precioBase = _ajustarNucleoUrbanoSinDirections(
        nucleoRd: urbanoMotor.precio,
        esLargaDistancia: esLargaDistancia,
        directions: directionsCotizacion,
        desglose: urbanoMotor.desglose,
      );
      desgloseNucleo = urbanoMotor.desglose;
      if (peaje > 0) precioBase += peaje;
    }

    // ===== NORMAL =====
    else if (tipoServicio == 'normal') {
      if (tipoVehiculo == null || tipoVehiculo.trim().isEmpty) {
        throw ArgumentError(
            'tipoVehiculo es requerido para servicios normales');
      }

      final tarifas = await _getTarifasGenerales();
      final String claveNorm =
          TarifasTramosConfig.normalizarClaveVehiculo(tipoVehiculo);
      final Map<String, double> t =
          tarifaNormalVehiculo(tipoVehiculo, tarifas);
      final double base = t['base']!;
      final double porKm = t['porKm']!;
      final double minimo = t['minimo']!;
      claveVehiculoCotizacion =
          claveNorm.isNotEmpty ? claveNorm : tipoVehiculo;
      baseVehiculoCot = base;
      porKmVehiculoCot = porKm;
      minimoVehiculoCot = minimo;

      final nucleoRes = TarifasTramosCalculo.calcularConAntifalloInterurbano(
        distanciaKm: distanciaKm,
        baseRd: base,
        porKmLocal: porKm,
        minimoLocalRd: minimo,
        tramos: tramos,
        claveVehiculo: claveVehiculoCotizacion,
      );
      desgloseNucleo = nucleoRes.desglose;
      esLargaDistancia = _esLargaParaCotizacion(
        distanciaKm: distanciaKm,
        tramos: tramos,
        desgloseNucleo: desgloseNucleo,
      );
      desgloseNucleo['esLargaDistancia'] = esLargaDistancia;
      promoSoloLocal = tramos.promoAplicaSoloTramoLocal;
      precioBase = nucleoRes.nucleoRd;
      final urbanoNormal = _nucleoUrbanoConTrafico(
        directions: directionsCotizacion,
        esLargaDistancia: esLargaDistancia,
        distanciaKm: distanciaKm,
        tramosKm: tramos.tramosKm,
        baseRd: base,
        porKmLocal: porKm,
        minimoLocalRd: minimo,
        claveVehiculo: claveNorm.isNotEmpty ? claveNorm : tipoVehiculo,
        precioKm: precioBase,
        desgloseKm: desgloseNucleo,
      );
      precioBase = _ajustarNucleoUrbanoSinDirections(
        nucleoRd: urbanoNormal.precio,
        esLargaDistancia: esLargaDistancia,
        directions: directionsCotizacion,
        desglose: urbanoNormal.desglose,
      );
      desgloseNucleo = urbanoNormal.desglose;
      if (peaje > 0) precioBase += peaje;
    } else {
      throw ArgumentError('Tipo de servicio no válido: $tipoServicio');
    }

    esLargaDistancia = esLargaDistancia ||
        TarifasTramosConfig.esLargaDistanciaKm(distanciaKm, tramos.tramosKm);
    desgloseNucleo['esLargaDistancia'] = esLargaDistancia;

    final double antesIdaVuelta = precioBase;
    if (idaVuelta && tipoServicio != 'turismo') {
      precioBase *= 1.8;
    }

    RecargoCondicionesCotizacion? recargoCondiciones;
    final bool usoTarifaUrbanoTiempo =
        desgloseNucleo['modo'] == 'urbano_tiempo';
    final bool servicioConRecargoDinamico = tipoServicio == 'normal' ||
        tipoServicio == 'motor' ||
        tipoServicio == 'turismo';
    final bool recargoTurismoUrbano =
        tipoServicio == 'turismo' && !esLargaDistancia;
    final bool cotizacionRealCliente = aplicarRecargoCondiciones ||
        recargoTurismoUrbano;
    await TarifasDinamicasConfigService.ensureStarted();
    final bool puedeDemandaUnificada = servicioConRecargoDinamico &&
        cotizacionRealCliente &&
        !forzarTarifaUrbanaLocal &&
        TarifasDinamicasConfigService.demandaAutomaticaActiva;
    final bool tieneCoordsOrigen = latOrigenCotizacion != null &&
        lonOrigenCotizacion != null &&
        latOrigenCotizacion!.isFinite &&
        lonOrigenCotizacion!.isFinite;

    double? referenciaCarroInterurbanoPrecalculada;

    if (puedeDemandaUnificada) {
      final tarifasGen = await _getTarifasGenerales();
      final Map<String, double> carroRef =
          tarifaNormalVehiculo('Carro', tarifasGen);
      final DateTime momentoCotizacion =
          momentoRecogidaHoraPico ?? DateTime.now();

      RecargoCondicionesCotizacion recargoBase;
      if (tieneCoordsOrigen) {
        recargoBase = await RecargoCondicionesService.resolver(
          latOrigen: latOrigenCotizacion!,
          lonOrigen: lonOrigenCotizacion!,
          directions: directionsCotizacion,
          momentoHoraPico: momentoCotizacion,
          incluirRecargoTapon: false,
          incluirRecargoHoraPico: false,
          modoMultiplicativoUrbano: true,
        );
      } else {
        final momentoRd = FranjasHorariasTarifa.aRd(momentoCotizacion);
        final int dur = directionsCotizacion?.seconds ?? 0;
        final int? durTraf = directionsCotizacion?.secondsInTraffic;
        recargoBase = RecargoCondicionesCotizacion(
          horaPico: RecargoCondicionesService.esHoraPico(momentoRd),
          lluvia: false,
          tapon: RecargoCondicionesService.hayTapon(
            durationSeconds: dur,
            durationInTrafficSeconds: durTraf,
          ),
          pctHoraPico: 0,
          pctLluvia: 0,
          pctTapon: 0,
          pctTotal: 0,
          recargoRd: 0,
          precioAntesRecargoRd: 0,
          precioDespuesRecargoRd: 0,
          ratioTrafico: dur > 0
              ? RecargoCondicionesService.ratioTrafico(
                  durationSeconds: dur,
                  durationInTrafficSeconds: durTraf,
                )
              : null,
          cotizadoEn: DateTime.now(),
          modoRecargo: 'demanda_unificada',
        );
      }

      final double? minimoUrbanoUmbral =
          TarifasTramosCalculo.minimoDesdeUmbralUrbanoPara(
        claveVehiculoCotizacion,
      );
      final double minimoDemandaPiso =
          TarifasTramosCalculo.resolverMinimoAplicado(
        km: distanciaKm,
        minimoLocalRd: minimoVehiculoCot,
        minimoLargaDistanciaRd: minimoVehiculoCot,
        umbralLargaKm: double.infinity,
        minimoDesdeUmbralUrbano: minimoUrbanoUmbral,
      );

      double? precioTopeCarroLarga;
      if (esLargaDistancia && servicioConRecargoDinamico) {
        final carroMin =
            tarifaNormalVehiculo('Carro', tarifasGen)['minimo'] ?? 180;
        final nucleoCarro = TarifasTramosCalculo.calcularConAntifalloInterurbano(
          distanciaKm: distanciaKm,
          baseRd: carroRef['base']!,
          porKmLocal: carroRef['porKm']!,
          minimoLocalRd: carroMin,
          tramos: tramos,
          claveVehiculo: 'Carro',
        );
        final demandaCarro = TarifaDemandaService.aplicar(
          precioRd: nucleoCarro.nucleoRd,
          distanciaKm: distanciaKm,
          claveVehiculo: 'Carro',
          recargoBase: recargoBase,
          latOrigen: latOrigenCotizacion,
          lonOrigen: lonOrigenCotizacion,
          latDestino: latDestinoCotizacion,
          lonDestino: lonDestinoCotizacion,
          momentoRd: momentoCotizacion,
          baseCarro: carroRef['base']!,
          porKmCarro: carroRef['porKm']!,
          baseVehiculo: carroRef['base']!,
          porKmVehiculo: carroRef['porKm']!,
          esLargaDistancia: true,
          incluirFactorDistancia: !usoTarifaUrbanoTiempo,
          urbanoTiempo: usoTarifaUrbanoTiempo,
          minimoLocalRd: carroMin,
          tramosKmCortes: tramos.tramosKm,
        );
        precioTopeCarroLarga = demandaCarro.precioRd;
        referenciaCarroInterurbanoPrecalculada = precioTopeCarroLarga;
      }

      final demanda = TarifaDemandaService.aplicar(
        precioRd: precioBase,
        distanciaKm: distanciaKm,
        claveVehiculo: claveVehiculoCotizacion,
        recargoBase: recargoBase,
        latOrigen: latOrigenCotizacion,
        lonOrigen: lonOrigenCotizacion,
        latDestino: latDestinoCotizacion,
        lonDestino: lonDestinoCotizacion,
        subtipoTurismo: tipoServicio == 'turismo' ? subtipoTurismo : null,
        momentoRd: momentoCotizacion,
        baseCarro: carroRef['base']!,
        porKmCarro: carroRef['porKm']!,
        baseVehiculo: baseVehiculoCot,
        porKmVehiculo: porKmVehiculoCot,
        esLargaDistancia: esLargaDistancia,
        incluirFactorDistancia: !usoTarifaUrbanoTiempo,
        urbanoTiempo: usoTarifaUrbanoTiempo,
        minimoLocalRd: minimoDemandaPiso,
        precioReferenciaCarroLargaRd: precioTopeCarroLarga,
        tramosKmCortes: tramos.tramosKm,
      );

      if (demanda.desglose['activo'] == true) {
        desgloseNucleo['tarifaDemanda'] = demanda.desglose;
        desgloseNucleo['antesTarifaDemandaRd'] = demanda.precioAntesRd;
        if (demanda.precioRd > precioBase + 0.5) {
          precioBase = demanda.precioRd;
        }
        recargoCondiciones = demanda.recargo;
      }
    } else if (servicioConRecargoDinamico &&
        cotizacionRealCliente &&
        !forzarTarifaUrbanaLocal &&
        !esLargaDistancia) {
      final String? subTur =
          tipoServicio == 'turismo' ? subtipoTurismo : null;
      final zonaMercado = TarifaMercadoRdService.zonaPremiumTrayecto(
        latOrigen: latOrigenCotizacion,
        lonOrigen: lonOrigenCotizacion,
        latDestino: latDestinoCotizacion,
        lonDestino: lonDestinoCotizacion,
        subtipoTurismo: subTur,
      );
      final bool enRd = TarifaMercadoRdService.coordenadasEnTerritorioRd(
        latOrigen: latOrigenCotizacion,
        lonOrigen: lonOrigenCotizacion,
        latDestino: latDestinoCotizacion,
        lonDestino: lonDestinoCotizacion,
      );
      final bool aplicarFallbackMercado =
          zonaMercado != null || (enRd && distanciaKm <= 28);

      if (aplicarFallbackMercado) {
        // Demanda OFF: mercado nacional (aeropuertos + franja horaria urbano).
        final tarifasGen = await _getTarifasGenerales();
        final Map<String, double> carroRef =
            tarifaNormalVehiculo('Carro', tarifasGen);
        final DateTime momentoCotizacion =
            momentoRecogidaHoraPico ?? DateTime.now();
        final intel = TarifaInteligenteService.aplicar(
          precioRd: precioBase,
          distanciaKm: distanciaKm,
          claveVehiculo: claveVehiculoCotizacion,
          momentoRd: momentoCotizacion,
          latOrigen: latOrigenCotizacion,
          lonOrigen: lonOrigenCotizacion,
          latDestino: latDestinoCotizacion,
          lonDestino: lonDestinoCotizacion,
          subtipoTurismo: subTur,
          baseCarro: carroRef['base']!,
          porKmCarro: carroRef['porKm']!,
          baseVehiculo: baseVehiculoCot,
          porKmVehiculo: porKmVehiculoCot,
          incluirFactorDistancia: !usoTarifaUrbanoTiempo,
          incluirFactorHorarioMercado: zonaMercado != null || enRd,
        );
        final bool subePremium = intel.desglose['zonaPremiumId'] != null &&
            intel.precioRd > precioBase + 0.5;
        final bool ajusteHorario = intel.desglose['factorHorarioEnMercado'] ==
                true &&
            intel.precioRd > precioBase + 0.5;
        if (subePremium || ajusteHorario) {
          desgloseNucleo['tarifaInteligenteSinDemanda'] = intel.desglose;
          desgloseNucleo['antesTarifaInteligenteSinDemandaRd'] =
              intel.precioAntesRd;
          precioBase = intel.precioRd;
        }
      }
    }

    if (aplicarTopeInterurbanoSeguridad &&
        servicioConRecargoDinamico &&
        TarifaInterurbanoSeguridadService.requiereProteccionInterurbana(
          distanciaKm: distanciaKm,
          tramosKm: tramos.tramosKm,
          forzarTarifaUrbanaLocal: forzarTarifaUrbanaLocal,
        )) {
      final referenciaCarro = referenciaCarroInterurbanoPrecalculada ??
          await _nucleoCarroInterurbanoReferenciaRd(
            distanciaKm: distanciaKm,
            tramos: tramos,
            tarifasGen: _cacheGeneral ?? await _getTarifasGenerales(),
          );
      final topeSeg = TarifaInterurbanoSeguridadService.aplicarTopeFinalVsCarro(
        precioRd: precioBase,
        claveVehiculo: claveVehiculoCotizacion,
        referenciaCarroRd: referenciaCarro,
      );
      desgloseNucleo['topeInterurbanoSeguridad'] = <String, dynamic>{
        'referenciaCarroRd': referenciaCarro,
        'ratioTope': topeSeg.ratioTope,
        'topeMaxRd': topeSeg.topeMaxRd,
        'aplicado': topeSeg.topeAplicado,
        'demandaEnReferencia': puedeDemandaUnificada &&
            TarifasDinamicasConfigService.demandaAutomaticaActiva,
      };
      if (topeSeg.topeAplicado) {
        precioBase = topeSeg.precioRd;
      }
    }

    await _getConfigPromo();
    final bool omitirPromo =
        !aplicarPromo ||
        (promoSoloLocal && esLargaDistancia && tramos.activo);
    final precioFinal = omitirPromo
        ? precioBase
        : _aplicarDescuento(precioBase, contadorViajes);

    final desglose = Map<String, dynamic>.from(desgloseNucleo)
      ..['distanciaCotizadaKm'] =
          double.parse(distanciaKm.toStringAsFixed(2))
      ..['tramosActivoEnCalculo'] = tramos.activo
      ..['modoNucleo'] = desgloseNucleo['modo']?.toString()
      ..['tipoServicio'] = tipoServicio
      ..['idaVuelta'] = idaVuelta
      ..['peajeRd'] = peaje > 0 ? double.parse(peaje.toStringAsFixed(2)) : 0.0
      ..['antesIdaVueltaRd'] = double.parse(antesIdaVuelta.toStringAsFixed(2))
      ..['promoOmitidaPorLargaDistancia'] = omitirPromo
      ..['forzarTarifaUrbanaLocal'] = forzarTarifaUrbanaLocal
      ..['totalRd'] = double.parse(precioFinal.toStringAsFixed(2));
    if (recargoCondiciones != null) {
      desglose['recargoCondiciones'] = recargoCondiciones.toMap();
      desglose['precioBloqueado'] = true;
    } else if (usoTarifaUrbanoTiempo) {
      desglose['precioBloqueado'] = true;
    }

    if (latOrigenCotizacion != null &&
        lonOrigenCotizacion != null &&
        latDestinoCotizacion != null &&
        lonDestinoCotizacion != null) {
      final trayectoGeo = TarifaTrayectoGeoOrquestador.clasificarParaCotizacion(
        distanciaRutaKm: distanciaKm,
        latOrigen: latOrigenCotizacion,
        lonOrigen: lonOrigenCotizacion,
        latDestino: latDestinoCotizacion,
        lonDestino: lonDestinoCotizacion,
        duracionRutaSegundos: directionsCotizacion?.seconds,
        tipoServicio: tipoServicio,
        subtipoTurismo: tipoServicio == 'turismo' ? subtipoTurismo : null,
        tramosKm: tramos.tramosKm,
      );
      TarifaTrayectoGeoOrquestador.anexarDesgloseDiagnostico(
        desglose,
        trayectoGeo,
      );
    }

    desglose['mercadoRd'] = TarifaMercadoRdService.bandaNegociacionSugerida(
      precioCerradoRd: precioFinal,
      distanciaKm: distanciaKm,
      esLargaDistancia: esLargaDistancia,
    );

    ultimoDesgloseCotizacion = desglose;
    return (precio: precioFinal, desglose: desglose);
  }

  /// Tipos cotizables en servicio normal, en el mismo orden del selector cliente.
  static const List<String> tiposVehiculoNormal = <String>[
    'Carro',
    'Jeepeta',
    'Minivan',
    'Minibús',
    'AutobusGuagua',
  ];

  /// Precio equivalente del mismo trayecto para cada tipo de vehículo.
  ///
  /// Se guarda en el viaje para poder cobrar la tarifa del vehículo que de
  /// verdad recoge al cliente cuando quien acepta no es del tipo pedido.
  /// Las alternativas se cotizan sin promo ni recargo y se escalan con el
  /// factor del precio acordado, que ya los trae aplicados.
  Future<Map<String, int>> cotizarNormalPorTipoVehiculoCents({
    required double distanciaKm,
    required String tipoVehiculoPedido,
    required int precioAcordadoCents,
    bool idaVuelta = false,
    double peaje = 0.0,
    bool forzarTarifaUrbanaLocal = false,
  }) async {
    if (!distanciaKm.isFinite || distanciaKm <= 0) return const <String, int>{};
    if (precioAcordadoCents <= 0) return const <String, int>{};
    final String pedido =
        TarifasTramosConfig.normalizarClaveVehiculo(tipoVehiculoPedido);
    if (!tiposVehiculoNormal.contains(pedido)) return const <String, int>{};

    // `calcularPrecioConDesglose` pisa el desglose que la pantalla ya mostró.
    final Map<String, dynamic>? desgloseVigente = ultimoDesgloseCotizacion;
    final Map<String, double> crudos = <String, double>{};
    try {
      for (final String tipo in tiposVehiculoNormal) {
        final res = await calcularPrecioConDesglose(
          tipoServicio: 'normal',
          tipoVehiculo: tipo,
          distanciaKm: distanciaKm,
          idaVuelta: idaVuelta,
          peaje: peaje,
          aplicarPromo: false,
          aplicarRecargoCondiciones: false,
          aplicarTopeInterurbanoSeguridad: true,
          forzarTarifaUrbanaLocal: forzarTarifaUrbanaLocal,
        );
        if (res.precio.isFinite && res.precio > 0) crudos[tipo] = res.precio;
      }
    } finally {
      ultimoDesgloseCotizacion = desgloseVigente;
    }

    final double referencia = crudos[pedido] ?? 0;
    if (referencia <= 0) return const <String, int>{};
    final double factor = (precioAcordadoCents / 100.0) / referencia;
    if (!factor.isFinite || factor < 0) return const <String, int>{};

    final Map<String, int> out = <String, int>{};
    crudos.forEach((String tipo, double rd) {
      final int cents = (rd * factor * 100).round();
      if (cents >= 0) out[tipo] = cents;
    });
    out[pedido] = precioAcordadoCents;
    return out;
  }

  double _ajustarNucleoUrbanoSinDirections({
    required double nucleoRd,
    required bool esLargaDistancia,
    required DirectionsResult? directions,
    required Map<String, dynamic> desglose,
  }) {
    if (esLargaDistancia ||
        directions != null &&
            directions.km > 0 &&
            directions.seconds > 0) {
      return nucleoRd;
    }
    final ajustado = nucleoRd * TarifasDinamicasConfig.factorSinDirectionsUrbano;
    desglose['estimadoSinDirections'] = true;
    desglose['factorSinDirections'] =
        TarifasDinamicasConfig.factorSinDirectionsUrbano;
    desglose['nucleoRd'] = double.parse(ajustado.toStringAsFixed(2));
    return double.parse(ajustado.toStringAsFixed(2));
  }

  double _aplicarPisoCondicionesAdversas({
    required double precioRd,
    required double distanciaKm,
    required Map<String, dynamic> desgloseNucleo,
    required RecargoCondicionesCotizacion recargo,
    bool enZonaDificil = false,
  }) {
    // Piso solo con lluvia o tapón real; hora pico sola no fuerza mínimo alto.
    final bool condicionesAdversas = recargo.lluvia ||
        recargo.tapon ||
        (recargo.ratioTrafico ?? 1.0) >=
            TarifasDinamicasConfig.ratioTaponModerado;
    if (!condicionesAdversas) return precioRd;

    final minimoLocal =
        (desgloseNucleo['minimoAplicadoRd'] as num?)?.toDouble() ?? 150.0;
    final piso = TarifasDinamicasConfig.pisoUrbanoCondicionesAdversas(
      km: distanciaKm,
      minimoLocalRd: minimoLocal,
      condicionesAdversas: true,
      enZonaDificil: enZonaDificil,
    );
    if (precioRd >= piso) return precioRd;
    desgloseNucleo['pisoCondicionesAdversasRd'] =
        double.parse(piso.toStringAsFixed(2));
    return piso;
  }

  /// Urbano: km por carretera + minutos con tráfico Google (zona ciudad).
  ({double precio, Map<String, dynamic> desglose}) _nucleoUrbanoConTrafico({
    required DirectionsResult? directions,
    required bool esLargaDistancia,
    required double distanciaKm,
    required List<double> tramosKm,
    required double baseRd,
    required double porKmLocal,
    required double minimoLocalRd,
    required String claveVehiculo,
    required double precioKm,
    required Map<String, dynamic> desgloseKm,
  }) {
    final double kmTrayecto = distanciaKm.isFinite && distanciaKm > 0
        ? distanciaKm
        : ((desgloseKm['distanciaKm'] as num?)?.toDouble() ??
            directions?.km ??
            0);
    final bool interurbano = esLargaDistancia ||
        TarifasTramosConfig.esLargaDistanciaKm(kmTrayecto, tramosKm);
    if (interurbano ||
        directions == null ||
        directions.km <= 0 ||
        directions.seconds <= 0) {
      return (precio: precioKm, desglose: desgloseKm);
    }
    final TarifaUrbanaTiempoResult urban = TarifaUrbanaTiempo.calcular(
      directions: directions,
      baseRd: baseRd,
      porKmLocal: porKmLocal,
      minimoLocalRd: minimoLocalRd,
      claveVehiculo: claveVehiculo,
    );
    return (precio: urban.nucleoRd, desglose: urban.desglose);
  }

  /// 🔥 Calcula el precio para un servicio dado.
  Future<double> calcularPrecio({
    required String tipoServicio,
    String? tipoVehiculo,
    String? subtipoTurismo,
    required double distanciaKm,
    bool idaVuelta = false,
    double peaje = 0.0,
    int contadorViajes = 1,
    bool aplicarPromo = true,
    bool forzarTarifaUrbanaLocal = false,
    bool aplicarRecargoCondiciones = true,
    bool aplicarTopeInterurbanoSeguridad = true,
    DirectionsResult? directionsCotizacion,
    double? latOrigenCotizacion,
    double? lonOrigenCotizacion,
    double? latDestinoCotizacion,
    double? lonDestinoCotizacion,
    DateTime? momentoRecogidaHoraPico,
  }) async {
    final r = await calcularPrecioConDesglose(
      tipoServicio: tipoServicio,
      tipoVehiculo: tipoVehiculo,
      subtipoTurismo: subtipoTurismo,
      distanciaKm: distanciaKm,
      idaVuelta: idaVuelta,
      peaje: peaje,
      contadorViajes: contadorViajes,
      aplicarPromo: aplicarPromo,
      forzarTarifaUrbanaLocal: forzarTarifaUrbanaLocal,
      aplicarRecargoCondiciones: aplicarRecargoCondiciones,
      aplicarTopeInterurbanoSeguridad: aplicarTopeInterurbanoSeguridad,
      directionsCotizacion: directionsCotizacion,
      latOrigenCotizacion: latOrigenCotizacion,
      lonOrigenCotizacion: lonOrigenCotizacion,
      latDestinoCotizacion: latDestinoCotizacion,
      lonDestinoCotizacion: lonDestinoCotizacion,
      momentoRecogidaHoraPico: momentoRecogidaHoraPico,
    );
    return r.precio;
  }

  /// Núcleo carro interurbano (antifallo tramos); sin tope XL ni referencia circular.
  Future<double> _nucleoCarroInterurbanoReferenciaRd({
    required double distanciaKm,
    required TarifasTramosConfig tramos,
    required Map<String, dynamic> tarifasGen,
  }) async {
    final Map<String, double> carroRef =
        tarifaNormalVehiculo('Carro', tarifasGen);
    final carroMin = carroRef['minimo'] ?? 180;
    final nucleoCarro = TarifasTramosCalculo.calcularConAntifalloInterurbano(
      distanciaKm: distanciaKm,
      baseRd: carroRef['base']!,
      porKmLocal: carroRef['porKm']!,
      minimoLocalRd: carroMin,
      tramos: tramos,
      claveVehiculo: 'Carro',
    );
    return nucleoCarro.nucleoRd;
  }

  /// 🔥 Función de normalización de subtipos
  String _normalizarSubtipo(String? subtipo) {
    if (subtipo == null) return 'CIUDAD';

    // Convertir a mayúsculas para comparar con las constantes
    final subtipoUpper = subtipo.toUpperCase();

    // Lista de subtipos válidos
    const subtiposValidos = [
      'AEROPUERTO',
      'MUELLE',
      'ZONA_COLONIAL',
      'CIUDAD',
      'PLAYA',
      'RESORT',
      'HOTEL',
      'TOUR',
      'PARQUE',
      'MONTANA',
      'CASCADA',
      'LAGO',
      'MUSEO',
      'ATRACCION',
    ];

    // Si ya es válido, devolverlo
    if (subtiposValidos.contains(subtipoUpper)) {
      return subtipoUpper;
    }

    // Mapeo de strings comunes
    if (subtipoUpper.contains('AEROPUERTO') ||
        subtipoUpper.contains('AIRPORT') ||
        subtipoUpper.contains('SDQ') ||
        subtipoUpper.contains('PUJ') ||
        subtipoUpper.contains('STI')) {
      return 'AEROPUERTO';
    }
    if (subtipoUpper.contains('PLAYA') || subtipoUpper.contains('BEACH')) {
      return 'PLAYA';
    }
    if (subtipoUpper.contains('MUELLE') || subtipoUpper.contains('PUERTO')) {
      return 'MUELLE';
    }
    if (subtipoUpper.contains('ZONA') && subtipoUpper.contains('COLONIAL')) {
      return 'ZONA_COLONIAL';
    }
    if (subtipoUpper.contains('CIUDAD') || subtipoUpper.contains('CENTRO')) {
      return 'CIUDAD';
    }
    if (subtipoUpper.contains('RESORT')) {
      return 'RESORT';
    }
    if (subtipoUpper.contains('HOTEL')) {
      return 'HOTEL';
    }
    if (subtipoUpper.contains('TOUR') || subtipoUpper.contains('EXCURSION')) {
      return 'TOUR';
    }
    if (subtipoUpper.contains('PARQUE') || subtipoUpper.contains('PARK')) {
      return 'PARQUE';
    }
    if (subtipoUpper.contains('MONTANA') || subtipoUpper.contains('MONTAÑA')) {
      return 'MONTANA';
    }
    if (subtipoUpper.contains('CASCADA') || subtipoUpper.contains('SALTO')) {
      return 'CASCADA';
    }
    if (subtipoUpper.contains('LAGO') || subtipoUpper.contains('LAGUNA')) {
      return 'LAGO';
    }
    if (subtipoUpper.contains('MUSEO')) {
      return 'MUSEO';
    }

    // Fallback
    return 'CIUDAD';
  }

  Future<({double precio, Map<String, dynamic>? desglose})>
      _calcularPrecioTurismoFallbackConDesglose({
    required String tipoVehiculo,
    required double distanciaKm,
    required bool idaVuelta,
    required double peaje,
    required int contadorViajes,
    required TarifasTramosConfig tramos,
  }) async {
    const fallbackPorVehiculo = {
      'carro': {'base': 100.0, 'km': 25.0, 'minimo': 300.0},
      'jeepeta': {'base': 150.0, 'km': 30.0, 'minimo': 400.0},
      'minivan': {'base': 200.0, 'km': 35.0, 'minimo': 500.0},
      'bus': {'base': 300.0, 'km': 40.0, 'minimo': 600.0},
    };

    final key = tipoVehiculo.toLowerCase();
    final config =
        fallbackPorVehiculo[key] ?? fallbackPorVehiculo['carro']!;

    final nucleoRes = TarifasTramosCalculo.calcularConAntifalloInterurbano(
      distanciaKm: distanciaKm,
      baseRd: config['base']!,
      porKmLocal: config['km']!,
      minimoLocalRd: config['minimo']!,
      tramos: tramos,
      claveVehiculo: tipoVehiculo,
    );

    var precioBase = _turismoNucleoIdaVueltaYPeaje(
      nucleoTrayecto: nucleoRes.nucleoRd,
      idaVuelta: idaVuelta,
      peaje: peaje,
      cobraPeaje: true,
    );

    await _getConfigPromo();
    final esLarga = nucleoRes.desglose['esLargaDistancia'] == true;
    final omitirPromo =
        tramos.promoAplicaSoloTramoLocal && esLarga && tramos.activo;
    final precioFinal = omitirPromo
        ? precioBase
        : _aplicarDescuento(precioBase, contadorViajes);

    final desglose = Map<String, dynamic>.from(nucleoRes.desglose)
      ..['tipoServicio'] = 'turismo'
      ..['idaVuelta'] = idaVuelta
      ..['peajeRd'] = peaje > 0 ? double.parse(peaje.toStringAsFixed(2)) : 0.0
      ..['promoOmitidaPorLargaDistancia'] = omitirPromo
      ..['totalRd'] = double.parse(precioFinal.toStringAsFixed(2));

    ultimoDesgloseCotizacion = desglose;
    return (precio: precioFinal, desglose: desglose);
  }

  /// Obtiene la descripción de la promoción actual
  Future<String> getDescripcionPromocion() async {
    await _getConfigPromo();
    if (_cachePromo == null) return 'Sin promoción';

    final bool activa = promoActivaDesdeConfig(_cachePromo!);
    if (!activa) return 'Promoción inactiva';

    final int m = _cachePromo!['m'] ?? 3;
    final int k = _cachePromo!['k'] ?? 1;
    final int porcentaje = _cachePromo!['porcentaje'] ?? 15;

    return '${m}x$k - $porcentaje% descuento';
  }

  /// Verifica si un viaje aplica descuento según el contador
  Future<bool> aplicaDescuento(int contadorViajes) async {
    await _getConfigPromo();
    if (_cachePromo == null) return false;

    final bool activa = promoActivaDesdeConfig(_cachePromo!);
    if (!activa) return false;

    final int m = _cachePromo!['m'] ?? 3;
    final int k = _cachePromo!['k'] ?? 1;
    final int ciclo = m + k;
    final int contadorEfectivo = contadorViajes <= 0 ? 1 : contadorViajes;
    final int posicion = (contadorEfectivo - 1) % ciclo + 1;

    return posicion <= m;
  }

  /// Snapshot auditable de la promo aplicada para un contador concreto.
  Future<Map<String, dynamic>> construirPromoSnapshot(
      int contadorViajes) async {
    await _getConfigPromo();
    final cfg = _cachePromo ?? <String, dynamic>{};

    final bool activa = promoActivaDesdeConfig(cfg);
    final int m = ((cfg['m'] as num?)?.toInt() ?? 3).clamp(1, 999);
    final int k = ((cfg['k'] as num?)?.toInt() ?? 1).clamp(1, 999);
    final int porcentaje =
        ((cfg['porcentaje'] as num?)?.toInt() ?? 15).clamp(0, 95);
    final int ciclo = m + k;
    final int contadorEfectivo = contadorViajes <= 0 ? 1 : contadorViajes;
    final int posicion = (contadorEfectivo - 1) % ciclo + 1;
    final bool aplica = activa && (posicion <= m);

    return <String, dynamic>{
      'activa': activa,
      'tipo': (cfg['tipo'] ?? 'mxk').toString(),
      'modo': (cfg['modo'] ?? '${m}x$k').toString(),
      'm': m,
      'k': k,
      'porcentaje': porcentaje,
      'ciclo': ciclo,
      'contadorViajesEvaluado': contadorEfectivo,
      'posicionCiclo': posicion,
      'aplicaDescuento': aplica,
      'version': 1,
      'calculadoEn': DateTime.now().toIso8601String(),
    };
  }

  /// Obtiene los tipos de vehículo disponibles para servicios normales
  List<String> getTiposVehiculoNormales() {
    return _tarifasVehiculos.keys.toList();
  }

  /// Verifica si un tipo de vehículo es válido para servicios normales
  bool esTipoVehiculoValido(String tipoVehiculo) {
    return _tarifasVehiculos.containsKey(tipoVehiculo);
  }

  Future<Map<String, dynamic>> getConfigGeneral() => _getTarifasGenerales();
  Future<Map<String, dynamic>> getConfigTurismo() => _getTarifasTurismo();
  Future<Map<String, dynamic>> getConfigPromo() => _getConfigPromo();
  Future<TarifasTramosConfig> getConfigTramos() => _getTarifasTramos();
}
