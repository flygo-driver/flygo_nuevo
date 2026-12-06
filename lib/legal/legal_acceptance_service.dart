import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'package:flygo_nuevo/legal/terms_acceptance_service.dart';
import 'package:flygo_nuevo/legal/terms_data.dart';

class LegalAcceptanceService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Requiere Términos v2.0 y auditoría `kTermsAuditVersion` (re-aceptación tras v1.x).
  static Future<bool> hasAccepted(String uid) async {
    try {
      final snap = await _db.collection('usuarios').doc(uid).get();
      final data = snap.data();
      final aceptacion = data?['aceptacionTerminos'];
      if (aceptacion is! Map) return false;
      final audit = (aceptacion['auditVersion'] ?? '').toString().trim();
      if (audit == kTermsAuditVersion) return true;
      final ver = (aceptacion['version'] ?? '').toString().trim();
      return ver == kTermsVersion;
    } catch (_) {
      return false;
    }
  }

  static Future<void> saveAcceptance({
    required String uid,
    String version = kTermsVersion,
    String termsAuditVersion = kTermsAuditVersion,
  }) async {
    final now = Timestamp.now();
    await _db.collection('usuarios').doc(uid).set(
      {
        'aceptacionTerminos': {
          'fecha': now,
          'version': version,
          'auditVersion': termsAuditVersion,
        },
        'updatedAt': FieldValue.serverTimestamp(),
        'actualizadoEn': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    try {
      await TermsAcceptanceService.registrarViaCallable(
        termsVersion: termsAuditVersion,
      );
    } catch (e, st) {
      // Firestore ya tiene aceptacionTerminos; no bloquear entrada a la app si falla auditoría.
      debugPrint('[LEGAL] terms_acceptances callable (no bloquea): $e\n$st');
    }
  }

  static Future<void> saveAcceptanceForCurrentUser({
    String version = kTermsVersion,
    String termsAuditVersion = kTermsAuditVersion,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    await saveAcceptance(
      uid: uid,
      version: version,
      termsAuditVersion: termsAuditVersion,
    );
  }
}