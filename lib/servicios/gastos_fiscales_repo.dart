import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Gastos operativos Formato 606 (admin).
class GastosFiscalesRepo {
  GastosFiscalesRepo._();

  static CollectionReference<Map<String, dynamic>> get _col =>
      FirebaseFirestore.instance.collection('gastos_fiscales');

  static Stream<QuerySnapshot<Map<String, dynamic>>> streamTodos({
    int limite = 200,
  }) {
    return _col.orderBy('fecha', descending: true).limit(limite).snapshots();
  }

  static bool enMes(Timestamp? fecha, DateTime mes) {
    if (fecha == null) return false;
    final d = fecha.toDate();
    return d.year == mes.year && d.month == mes.month;
  }

  @Deprecated('Usar GastosFiscalesAdminService.registrarConAdjunto (adjunto obligatorio).')
  static Future<void> registrar({
    required DateTime fecha,
    required String rncProveedor,
    required String razonSocial,
    required String ncfGasto,
    required String concepto,
    required double montoSinItbis,
    required double itbisPagado,
  }) async {
    throw UnsupportedError(
      'Los gastos 606 requieren comprobante adjunto. '
      'Use GastosFiscalesAdminService.',
    );
  }

  static Future<void> eliminar(String id) async {
    await _col.doc(id).delete();
  }
}