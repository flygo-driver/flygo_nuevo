import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Wallet prepago / deuda comisión de agencia giras (`agencias/{organizadorUid}`).
abstract final class AgenciaWalletService {
  static DocumentReference<Map<String, dynamic>> ref(String organizadorUid) {
    return FirebaseFirestore.instance
        .collection('agencias')
        .doc(organizadorUid.trim());
  }

  static Stream<DocumentSnapshot<Map<String, dynamic>>> streamAgenciaActual() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      return const Stream<DocumentSnapshot<Map<String, dynamic>>>.empty();
    }
    return ref(uid).snapshots();
  }

  static double saldoPrepago(Map<String, dynamic>? data) {
    final v = data?['saldoPrepagoComisionRd'];
    if (v is num) return v.toDouble();
    return double.tryParse('$v') ?? 0;
  }

  static double deudaComision(Map<String, dynamic>? data) {
    final v = data?['deudaComisionRd'];
    if (v is num) return v.toDouble();
    return double.tryParse('$v') ?? 0;
  }

  static bool publicacionBloqueada(Map<String, dynamic>? data) {
    return data?['publicacionBloqueada'] == true;
  }
}