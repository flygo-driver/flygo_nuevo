import 'package:cloud_functions/cloud_functions.dart';

import 'package:flygo_nuevo/legal/terms_data.dart';

/// Auditoría Ley 126-02 — registro en `terms_acceptances` vía callable (IP en servidor).
class TermsAcceptanceService {
  TermsAcceptanceService._();

  static FirebaseFunctions get _fn =>
      FirebaseFunctions.instanceFor(region: 'us-central1');

  static Future<void> registrarViaCallable({
    String termsVersion = kTermsAuditVersion,
  }) async {
    final callable = _fn.httpsCallable('registrarAceptacionTerminosLegal');
    await callable.call<Map<String, dynamic>>({
      'termsVersion': termsVersion,
    });
  }
}