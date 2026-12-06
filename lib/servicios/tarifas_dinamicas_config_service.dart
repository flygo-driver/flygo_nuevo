import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

/// `config/tarifas_dinamicas` — lluvia, pico, tapón y pisos (admin + automático).
abstract final class TarifasDinamicasConfigService {
  TarifasDinamicasConfigService._();

  static const String docPath = 'config/tarifas_dinamicas';

  static bool demandaAutomaticaActiva = true;

  static int picoMananaInicioMin = 7 * 60 + 30;
  static int picoMananaFinMin = 9 * 60;
  static int picoTardeInicioMin = 16 * 60 + 30;
  static int picoTardeFinMin = 19 * 60 + 30;

  static double porMinutoFluidoCarro = 2.4;
  static double porMinutoLeveCarro = 3.2;
  static double porMinutoModeradoCarro = 4.2;
  static double porMinutoFuerteCarro = 5.2;
  static double porMinutoFluidoMotor = 1.3;
  static double porMinutoLeveMotor = 1.7;
  static double porMinutoModeradoMotor = 2.2;
  static double porMinutoFuerteMotor = 2.8;

  static double ratioTraficoFluidoMax = 1.10;
  static double ratioPorMinutoLeve = 1.15;
  static double ratioTaponModerado = 1.25;
  static double ratioTaponFuerte = 1.40;
  static double ratioTaponMinimoUrbano = 1.15;
  static double ratioTaponMinimo = 1.20;

  static double descuentoTraficoFluidoPct = 5.0;
  static double factorSinDirectionsUrbano = 1.05;

  static double factorLluvia = 1.14;
  static double factorHoraPico = 1.10;
  static double factorTaponMultiplicativo = 1.05;
  static double factorPeriferiaTrafico = 1.12;
  static double factorMaximoUrbano = 1.45;
  static double factorMaximoUrbanoConZona = 1.58;
  static double factorMaximoMercadoUrbano = 1.72;
  static double factorMaximoMercadoConPremium = 1.85;
  static double factorSinergiaLluviaTapon = 1.04;
  static double factorMaximoDemandaUrbano = 1.92;
  static double factorMaximoDemandaPremium = 2.05;
  static double factorMaximoDemandaConZona = 2.12;
  static double factorMaximoDemandaExtremo = 2.28;
  /// Tope de surge en interurbano largo (fallback si Firestore no carga).
  static double factorMaximoDemandaLargaDistancia = 1.22;
  static double factorZonaDificilMalTiempo = 1.18;
  static double kmMinimoZonaPeriferica = 10.0;

  static double pctLluviaAditivo = 18.0;
  static double pctHoraPicoAditivo = 14.0;
  static double pctMaximoAditivo = 55.0;

  /// Umbral Open-Meteo para marcar lluvia (mm/h).
  static double precipitacionLluviaMm = 0.3;

  static double pisoAeropuertoSdqCarro = 980;
  static double factorPremiumSdq = 1.22;

  static StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;
  static bool _started = false;

  static Future<void> ensureStarted() async {
    if (_started) return;
    _started = true;
    try {
      final snap = await FirebaseFirestore.instance.doc(docPath).get();
      applyFromFirestore(snap.data());
    } catch (_) {}
    _sub = FirebaseFirestore.instance.doc(docPath).snapshots().listen(
      (snap) => applyFromFirestore(snap.data()),
    );
  }

  /// Lectura servidor antes de cotizar (no espera solo al listener).
  static Future<void> refrescarDesdeServidor() async {
    await ensureStarted();
    try {
      final snap = await FirebaseFirestore.instance
          .doc(docPath)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 8));
      applyFromFirestore(snap.data());
    } catch (_) {}
  }

  static void applyFromFirestore(Map<String, dynamic>? data) {
    if (data == null || data.isEmpty) return;

    demandaAutomaticaActiva =
        _boolOr(data['demandaAutomaticaActiva'], demandaAutomaticaActiva);

    picoMananaInicioMin =
        _intOr(data['picoMananaInicioMin'], picoMananaInicioMin);
    picoMananaFinMin = _intOr(data['picoMananaFinMin'], picoMananaFinMin);
    picoTardeInicioMin =
        _intOr(data['picoTardeInicioMin'], picoTardeInicioMin);
    picoTardeFinMin = _intOr(data['picoTardeFinMin'], picoTardeFinMin);

    factorLluvia = _factorOrPct(
      data,
      factorKey: 'factorLluvia',
      pctKey: 'pctLluvia',
      fallback: factorLluvia,
    );
    factorHoraPico = _factorOrPct(
      data,
      factorKey: 'factorHoraPico',
      pctKey: 'pctHoraPico',
      fallback: factorHoraPico,
    );
    factorTaponMultiplicativo = _factorOrPct(
      data,
      factorKey: 'factorTaponMultiplicativo',
      pctKey: 'pctTaponMultiplicativo',
      fallback: factorTaponMultiplicativo,
    );
    factorZonaDificilMalTiempo = _factorOrPct(
      data,
      factorKey: 'factorZonaDificilMalTiempo',
      pctKey: 'pctZonaDificil',
      fallback: factorZonaDificilMalTiempo,
    );
    factorSinergiaLluviaTapon = _factorOrPct(
      data,
      factorKey: 'factorSinergiaLluviaTapon',
      pctKey: 'pctSinergiaLluviaTapon',
      fallback: factorSinergiaLluviaTapon,
    );
    factorPremiumSdq = _factorOrPct(
      data,
      factorKey: 'factorPremiumSdq',
      pctKey: 'pctPremiumSdq',
      fallback: factorPremiumSdq,
    );
    factorMaximoDemandaLargaDistancia = _factorOrPct(
      data,
      factorKey: 'factorMaximoDemandaLargaDistancia',
      pctKey: 'pctMaximoDemandaLargaDistancia',
      fallback: factorMaximoDemandaLargaDistancia,
    );

    ratioTaponMinimo = _ratioOrPctExtra(
      data['ratioTaponMinimo'],
      data['pctTaponMinimoExtra'],
      ratioTaponMinimo,
    );
    ratioTaponMinimoUrbano = _ratioOrPctExtra(
      data['ratioTaponMinimoUrbano'],
      data['pctTaponMinimoUrbanoExtra'],
      ratioTaponMinimoUrbano,
    );
    ratioTaponModerado =
        _doubleOr(data['ratioTaponModerado'], ratioTaponModerado);
    ratioTaponFuerte = _doubleOr(data['ratioTaponFuerte'], ratioTaponFuerte);
    ratioPorMinutoLeve =
        _doubleOr(data['ratioPorMinutoLeve'], ratioPorMinutoLeve);
    ratioTraficoFluidoMax =
        _doubleOr(data['ratioTraficoFluidoMax'], ratioTraficoFluidoMax);
    descuentoTraficoFluidoPct = _doubleOr(
      data['descuentoTraficoFluidoPct'],
      descuentoTraficoFluidoPct,
    );
    precipitacionLluviaMm =
        _doubleOr(data['precipitacionLluviaMm'], precipitacionLluviaMm);
    pisoAeropuertoSdqCarro =
        _doubleOr(data['pisoAeropuertoSdqCarro'], pisoAeropuertoSdqCarro);
    kmMinimoZonaPeriferica =
        _doubleOr(data['kmMinimoZonaPeriferica'], kmMinimoZonaPeriferica);

    porMinutoFluidoCarro =
        _doubleOr(data['porMinutoFluidoCarro'], porMinutoFluidoCarro);
    porMinutoLeveCarro =
        _doubleOr(data['porMinutoLeveCarro'], porMinutoLeveCarro);
    porMinutoModeradoCarro =
        _doubleOr(data['porMinutoModeradoCarro'], porMinutoModeradoCarro);
    porMinutoFuerteCarro =
        _doubleOr(data['porMinutoFuerteCarro'], porMinutoFuerteCarro);
    porMinutoFluidoMotor =
        _doubleOr(data['porMinutoFluidoMotor'], porMinutoFluidoMotor);
    porMinutoLeveMotor =
        _doubleOr(data['porMinutoLeveMotor'], porMinutoLeveMotor);
    porMinutoModeradoMotor =
        _doubleOr(data['porMinutoModeradoMotor'], porMinutoModeradoMotor);
    porMinutoFuerteMotor =
        _doubleOr(data['porMinutoFuerteMotor'], porMinutoFuerteMotor);
  }

  static Map<String, dynamic> toFirestoreMap() {
    return <String, dynamic>{
      'demandaAutomaticaActiva': demandaAutomaticaActiva,
      'picoMananaInicioMin': picoMananaInicioMin,
      'picoMananaFinMin': picoMananaFinMin,
      'picoTardeInicioMin': picoTardeInicioMin,
      'picoTardeFinMin': picoTardeFinMin,
      'pctHoraPico': pctDesdeFactor(factorHoraPico),
      'pctLluvia': pctDesdeFactor(factorLluvia),
      'pctTaponMultiplicativo': pctDesdeFactor(factorTaponMultiplicativo),
      'pctZonaDificil': pctDesdeFactor(factorZonaDificilMalTiempo),
      'pctSinergiaLluviaTapon': pctDesdeFactor(factorSinergiaLluviaTapon),
      'pctPremiumSdq': pctDesdeFactor(factorPremiumSdq),
      'factorMaximoDemandaLargaDistancia': factorMaximoDemandaLargaDistancia,
      'pctMaximoDemandaLargaDistancia':
          pctDesdeFactor(factorMaximoDemandaLargaDistancia),
      'pctTaponMinimoExtra': pctExtraDesdeRatio(ratioTaponMinimo),
      'pctTaponMinimoUrbanoExtra': pctExtraDesdeRatio(ratioTaponMinimoUrbano),
      'ratioTaponModerado': ratioTaponModerado,
      'ratioTaponFuerte': ratioTaponFuerte,
      'ratioPorMinutoLeve': ratioPorMinutoLeve,
      'ratioTraficoFluidoMax': ratioTraficoFluidoMax,
      'descuentoTraficoFluidoPct': descuentoTraficoFluidoPct,
      'precipitacionLluviaMm': precipitacionLluviaMm,
      'pisoAeropuertoSdqCarro': pisoAeropuertoSdqCarro,
      'kmMinimoZonaPeriferica': kmMinimoZonaPeriferica,
      'porMinutoFluidoCarro': porMinutoFluidoCarro,
      'porMinutoLeveCarro': porMinutoLeveCarro,
      'porMinutoModeradoCarro': porMinutoModeradoCarro,
      'porMinutoFuerteCarro': porMinutoFuerteCarro,
      'porMinutoFluidoMotor': porMinutoFluidoMotor,
      'porMinutoLeveMotor': porMinutoLeveMotor,
      'porMinutoModeradoMotor': porMinutoModeradoMotor,
      'porMinutoFuerteMotor': porMinutoFuerteMotor,
    };
  }

  static double pisoPremiumCarro(String zonaId, double? catalogoPiso) {
    if (zonaId == 'sdq') return pisoAeropuertoSdqCarro;
    return catalogoPiso ?? 0;
  }

  static double factorPremiumZona(String zonaId, double catalogoFactor) {
    if (zonaId == 'sdq') return factorPremiumSdq;
    return catalogoFactor;
  }

  static double pctDesdeFactor(double factor) =>
      double.parse(((factor - 1.0) * 100.0).toStringAsFixed(1));

  static double factorDesdePct(double pct) =>
      double.parse((1.0 + pct / 100.0).toStringAsFixed(3));

  static double pctExtraDesdeRatio(double ratio) =>
      double.parse(((ratio - 1.0) * 100.0).toStringAsFixed(1));

  static double ratioDesdePctExtra(double pct) =>
      double.parse((1.0 + pct / 100.0).toStringAsFixed(3));

  static bool _boolOr(dynamic v, bool fallback) {
    if (v is bool) return v;
    if (v is String) return v.trim().toLowerCase() == 'true';
    if (v is num) return v != 0;
    return fallback;
  }

  static int _intOr(dynamic v, int fallback) {
    if (v is int) return v;
    if (v is num) return v.round();
    return fallback;
  }

  static double _doubleOr(dynamic v, double fallback) {
    if (v is num) return v.toDouble();
    if (v is String) {
      return double.tryParse(v.trim().replaceAll(',', '.')) ?? fallback;
    }
    return fallback;
  }

  static double _factorOrPct(
    Map<String, dynamic> data, {
    required String factorKey,
    required String pctKey,
    required double fallback,
  }) {
    if (data.containsKey(pctKey)) {
      return factorDesdePct(_doubleOr(data[pctKey], pctDesdeFactor(fallback)));
    }
    return _doubleOr(data[factorKey], fallback);
  }

  static double _ratioOrPctExtra(
    dynamic ratioRaw,
    dynamic pctRaw,
    double fallback,
  ) {
    if (pctRaw != null) {
      return ratioDesdePctExtra(_doubleOr(pctRaw, pctExtraDesdeRatio(fallback)));
    }
    return _doubleOr(ratioRaw, fallback);
  }
}
