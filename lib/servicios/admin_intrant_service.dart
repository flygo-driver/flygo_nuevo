import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

class AdminIntrantService {
  AdminIntrantService._();

  static FirebaseFunctions get _fn =>
      FirebaseFunctions.instanceFor(region: 'us-central1');

  static String _mensajeError(Object e) {
    if (e is FirebaseFunctionsException) {
      final msg = e.message?.trim();
      if (msg != null && msg.isNotEmpty) return msg;
      return e.code;
    }
    return e.toString();
  }

  static Future<Map<String, dynamic>> validarConductorIntrant(
    String taxistaId,
  ) async {
    try {
      final r = await _fn.httpsCallable('validarConductorIntrant').call(
        <String, dynamic>{'taxistaUid': taxistaId.trim()},
      );
      return Map<String, dynamic>.from(r.data as Map);
    } catch (e) {
      if (kDebugMode) debugPrint('[AdminIntrant] validarConductorIntrant $e');
      throw Exception(_mensajeError(e));
    }
  }

  static Future<void> aprobarVerificacionIdentidad({
    required String taxistaId,
    required bool aprobado,
    String? motivoRechazo,
  }) async {
    try {
      await _fn.httpsCallable('aprobarVerificacionIdentidad').call(
        <String, dynamic>{
          'taxistaUid': taxistaId.trim(),
          'aprobar': aprobado,
          if (!aprobado && (motivoRechazo ?? '').trim().isNotEmpty)
            'motivoRechazo': motivoRechazo!.trim(),
        },
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[AdminIntrant] aprobarVerificacionIdentidad $e');
      }
      throw Exception(_mensajeError(e));
    }
  }

  static Future<void> setIntrantBloqueoActivo({
    required bool intrantBloqueoActivo,
  }) async {
    try {
      await _fn.httpsCallable('setIntrantBloqueoActivo').call(
        <String, dynamic>{'intrantBloqueoActivo': intrantBloqueoActivo},
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[AdminIntrant] setIntrantBloqueoActivo $e');
      throw Exception(_mensajeError(e));
    }
  }

  static Future<Map<String, dynamic>> generarPadronIntrant({
    required String periodo,
  }) async {
    try {
      final r = await _fn.httpsCallable('generarPadronIntrant').call(
        <String, dynamic>{'periodo': periodo.trim()},
      );
      return Map<String, dynamic>.from(r.data as Map);
    } catch (e) {
      if (kDebugMode) debugPrint('[AdminIntrant] generarPadronIntrant $e');
      throw Exception(_mensajeError(e));
    }
  }

  static Future<Map<String, dynamic>> getIntrantConfig() async {
    try {
      final r = await _fn.httpsCallable('getIntrantConfig').call();
      return Map<String, dynamic>.from(r.data as Map);
    } catch (e) {
      if (kDebugMode) debugPrint('[AdminIntrant] getIntrantConfig $e');
      throw Exception(_mensajeError(e));
    }
  }
}