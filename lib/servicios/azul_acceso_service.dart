import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'package:flygo_nuevo/servicios/finance_config_service.dart';

/// Tarjeta AZUL: flag global en `config/finance` o usuario de validación E-Commerce.
class AzulAccesoService {
  AzulAccesoService._();

  static bool _usuarioAzulValidacion = false;
  static StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _subUsuario;
  static String? _uidEscuchado;

  static Future<void> ensureStarted() async {
    await FinanceConfigService.ensureStarted();
    final String? uid = FirebaseAuth.instance.currentUser?.uid?.trim();
    if (uid == null || uid.isEmpty) {
      await _subUsuario?.cancel();
      _subUsuario = null;
      _uidEscuchado = null;
      _usuarioAzulValidacion = false;
      return;
    }
    if (_uidEscuchado == uid && _subUsuario != null) return;
    await _subUsuario?.cancel();
    _uidEscuchado = uid;
    _subUsuario = FirebaseFirestore.instance
        .collection('usuarios')
        .doc(uid)
        .snapshots()
        .listen((DocumentSnapshot<Map<String, dynamic>> snap) {
      final bool v = snap.data()?['azulEcommerceValidacion'] == true;
      if (_usuarioAzulValidacion != v) {
        _usuarioAzulValidacion = v;
        debugPrint('[AzulAcceso] usuario validacion=$v uid=$uid');
      }
    }, onError: (_) {});
    try {
      final DocumentSnapshot<Map<String, dynamic>> snap =
          await FirebaseFirestore.instance.collection('usuarios').doc(uid).get();
      _usuarioAzulValidacion = snap.data()?['azulEcommerceValidacion'] == true;
    } catch (_) {}
  }

  static bool _uidEnListaValidacion(String uid) {
    return FinanceConfigService.azulEcommerceValidacionUids.contains(uid.trim());
  }

  static bool pagosViajeHabilitadosParaSesionActual() {
    if (FinanceConfigService.pagosConTarjetaAzulHabilitados) return true;
    if (!FinanceConfigService.azulEcommerceValidacionActiva) return false;
    final String? uid = FirebaseAuth.instance.currentUser?.uid?.trim();
    if (uid == null || uid.isEmpty) return false;
    if (_uidEnListaValidacion(uid)) return true;
    return _usuarioAzulValidacion;
  }

  static bool recargaPrepagoHabilitadaParaSesionActual() {
    if (FinanceConfigService.recargaPrepagoAzulHabilitados) return true;
    if (!FinanceConfigService.azulEcommerceValidacionActiva) return false;
    final String? uid = FirebaseAuth.instance.currentUser?.uid?.trim();
    if (uid == null || uid.isEmpty) return false;
    if (_uidEnListaValidacion(uid)) return true;
    return _usuarioAzulValidacion;
  }

  static void disposeService() {
    unawaited(_subUsuario?.cancel());
    _subUsuario = null;
    _uidEscuchado = null;
    _usuarioAzulValidacion = false;
  }
}