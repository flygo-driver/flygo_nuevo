import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

/// `config/giras_agencia` — comisión % giras (default 15).
class GirasAgenciaConfigService {
  GirasAgenciaConfigService._();

  static const double comisionPctDefault = 15;

  static double comisionPct = comisionPctDefault;
  static bool poolPagoTarjetaAzulHabilitado = false;

  static StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;
  static bool _started = false;

  static Future<void> ensureStarted() async {
    if (_started) return;
    _started = true;
    try {
      final snap = await FirebaseFirestore.instance
          .collection('config')
          .doc('giras_agencia')
          .get();
      _apply(snap.data());
    } catch (_) {}
    _sub = FirebaseFirestore.instance
        .collection('config')
        .doc('giras_agencia')
        .snapshots()
        .listen((snap) => _apply(snap.data()));
  }

  static void _apply(Map<String, dynamic>? data) {
    if (data == null) return;
    final raw = data['comisionPct'];
    if (raw is num && raw.isFinite) {
      comisionPct = raw.toDouble().clamp(0, 100);
    }
    if (data['poolPagoTarjetaAzulHabilitado'] == true) {
      poolPagoTarjetaAzulHabilitado = true;
    } else if (data['poolPagoTarjetaAzulHabilitado'] == false) {
      poolPagoTarjetaAzulHabilitado = false;
    }
  }

  static void disposeService() {
    _sub?.cancel();
    _sub = null;
    _started = false;
  }
}