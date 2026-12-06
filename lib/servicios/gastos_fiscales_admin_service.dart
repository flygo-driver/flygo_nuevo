import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'package:flygo_nuevo/utils/fiscal_gastos_validacion.dart';

/// Registro 606 con adjunto obligatorio (Storage + callable).
class GastosFiscalesAdminService {
  GastosFiscalesAdminService._();

  static FirebaseFunctions get _fn =>
      FirebaseFunctions.instanceFor(region: 'us-central1');

  static String nombreAdjunto({
    required DateTime fecha,
    required String rnc,
    required String ncf,
    required String ext,
  }) {
    final yyyymm =
        '${fecha.year}${fecha.month.toString().padLeft(2, '0')}';
    final rncD = FiscalGastosValidacion.soloDigitos(rnc);
    final ncfN =
        ncf.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final extL = ext.replaceAll('.', '').toLowerCase();
    return '${yyyymm}_${rncD}_$ncfN.$extL';
  }

  static String storagePath({required int anio, required String fileName}) =>
      'fiscal_606/$anio/$fileName';

  static Future<String> subirAdjunto({
    required Uint8List bytes,
    required String storagePath,
    required String contentType,
  }) async {
    final ref = FirebaseStorage.instance.ref(storagePath);
    await ref.putData(
      bytes,
      SettableMetadata(contentType: contentType),
    );
    return storagePath;
  }

  static Future<String> registrarConAdjunto({
    required DateTime fecha,
    required String rncProveedor,
    required String razonSocial,
    required String ncfGasto,
    required String concepto,
    required double montoSinItbis,
    required double itbisPagado,
    required String adjuntoStoragePath,
    required String adjuntoFileName,
    required String adjuntoContentType,
  }) async {
    final callable = _fn.httpsCallable('registrarGastoFiscal606');
    final r = await callable.call<Map<String, dynamic>>({
      'fechaIso': fecha.toIso8601String(),
      'rncProveedor': rncProveedor,
      'razonSocial': razonSocial,
      'ncfGasto': ncfGasto,
      'concepto': concepto,
      'montoSinItbis': montoSinItbis,
      'itbisPagado': itbisPagado,
      'adjuntoStoragePath': adjuntoStoragePath,
      'adjuntoFileName': adjuntoFileName,
      'adjuntoContentType': adjuntoContentType,
    });
    return (r.data['gastoId'] ?? '').toString();
  }

  static Future<String> descargarZipMes({
    required int anio,
    required int mes,
  }) async {
    final callable = _fn.httpsCallable('descargarAdjuntos606Zip');
    final r = await callable.call<Map<String, dynamic>>({
      'anio': anio,
      'mes': mes,
    });
    final url = (r.data['downloadUrl'] ?? '').toString();
    if (url.isEmpty) {
      throw StateError('URL ZIP vacía');
    }
    return url;
  }
}