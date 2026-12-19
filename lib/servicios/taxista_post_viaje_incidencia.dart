import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'package:flygo_nuevo/servicios/taxista_recibo_pendiente_store.dart';

/// Espejo ligero en `usuarios/{uid}` para admin / soporte (sin bloquear operación).
abstract final class TaxistaPostViajeIncidencia {
  TaxistaPostViajeIncidencia._();

  static Future<void> syncUsuarioActual() async {
    try {
      Firebase.app();
    } catch (_) {
      return;
    }
    final String? uid = FirebaseAuth.instance.currentUser?.uid?.trim();
    if (uid == null || uid.isEmpty) return;
    await TaxistaReciboPendienteStore.instance.hydrate();
    final List<TaxistaReciboPendiente> pendientes =
        TaxistaReciboPendienteStore.instance.pendingList;
    final int count = pendientes.length;
    try {
      if (count == 0) {
        await FirebaseFirestore.instance.collection('usuarios').doc(uid).set(
          <String, dynamic>{
            'taxistaPostViajePendienteCount': 0,
            'taxistaPostViajePendienteIds': <String>[],
            'taxistaPostViajePendienteCobroManual': false,
          },
          SetOptions(merge: true),
        );
        return;
      }
      final List<String> ids = pendientes
          .map((TaxistaReciboPendiente p) => p.viajeId)
          .take(8)
          .toList();
      final bool cobroManual = pendientes.any(
        (TaxistaReciboPendiente p) => p.cobroManualPendiente,
      );
      await FirebaseFirestore.instance.collection('usuarios').doc(uid).set(
        <String, dynamic>{
          'taxistaPostViajePendienteCount': count,
          'taxistaPostViajePendienteIds': ids,
          'taxistaPostViajePendienteCobroManual': cobroManual,
          'taxistaPostViajePendienteAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint('[TaxistaPostViajeIncidencia] sync $e');
    }
  }

  static void syncUsuarioActualEnSegundoPlano() {
    unawaited(syncUsuarioActual());
  }
}