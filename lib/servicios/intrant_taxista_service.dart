import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

class IntrantTaxistaService {
  IntrantTaxistaService._();

  static const String configPath = 'config/intrant';

  static FirebaseFunctions get _fn =>
      FirebaseFunctions.instanceFor(region: 'us-central1');

  static Stream<DocumentSnapshot<Map<String, dynamic>>> streamConfig() {
    return FirebaseFirestore.instance.doc(configPath).snapshots();
  }

  static bool bloqueoActivoDesdeSnapshot(
    DocumentSnapshot<Map<String, dynamic>>? snap,
  ) {
    return snap?.data()?['intrantBloqueoActivo'] == true;
  }

  static bool intrantCumple(Map<String, dynamic>? userData) {
    return userData?['intrantCumple'] == true;
  }

  /// Solo bloquea aceptar en pool cuando el flag global está activo.
  static bool bloqueaAceptarViajes({
    required bool intrantBloqueoActivo,
    required Map<String, dynamic>? userData,
  }) {
    return intrantBloqueoActivo && !intrantCumple(userData);
  }

  static Future<Map<String, dynamic>> getIntrantConfigRemota() async {
    final r = await _fn.httpsCallable('getIntrantConfig').call();
    final data = Map<String, dynamic>.from(r.data as Map);
    return data;
  }

  static Future<void> guardarDatos({
    Map<String, dynamic>? intrantCarnet,
    Map<String, dynamic>? intrantDocumentos,
    Map<String, dynamic>? intrantVehiculo,
  }) async {
    await _fn.httpsCallable('guardarDatosIntrantTaxista').call({
      if (intrantCarnet != null) 'intrantCarnet': intrantCarnet,
      if (intrantDocumentos != null) 'intrantDocumentos': intrantDocumentos,
      if (intrantVehiculo != null) 'intrantVehiculo': intrantVehiculo,
    });
  }

  static Future<String> subirImagen({
    required String tipo,
    required List<int> jpegBytes,
  }) async {
    final r = await _fn.httpsCallable('subirArchivoIntrantSeguro').call({
      'tipo': tipo,
      'imageBase64': base64Encode(jpegBytes),
    });
    final data = Map<String, dynamic>.from(r.data as Map);
    return (data['url'] ?? '').toString();
  }

  static Future<void> verificarIdentidad({required String nombreDeclaradoCedula}) async {
    await _fn.httpsCallable('verificarIdentidadTaxista').call({
      'nombreDeclaradoCedula': nombreDeclaradoCedula,
    });
  }

  static Future<void> solicitarRevision() async {
    await _fn.httpsCallable('solicitarRevisionIntrant').call();
  }

  static String estadoRevisionLabel(Map<String, dynamic>? userData) {
    final e = (userData?['intrantEstadoRevision'] ?? '').toString();
    switch (e) {
      case 'aprobado':
        return 'Cumplimiento aprobado';
      case 'en_revision':
        return 'En revisión administrativa';
      case 'pendiente_aprobacion':
        return 'Identidad pendiente de aprobación';
      case 'identidad_rechazada':
        return 'Identidad rechazada — vuelve a enviar';
      default:
        return 'Completa tu expediente INTRANT';
    }
  }

  static void logError(String tag, Object e, [StackTrace? st]) {
    if (kDebugMode) {
      debugPrint('[$tag] $e');
      if (st != null) debugPrint(st.toString());
    }
  }
}