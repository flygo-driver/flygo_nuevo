// Referencia única por solicitud de recarga prepago (transferencia → cuenta RAI).
// Formato: RAI-R-{slug8}-{checksum2} — alineado con viajes (RAI-V-) y pools (RAI-P-).

/// Genera y valida referencias de depósito para [recargas_comision_taxista].
class RecargaPrepagoReferencia {
  RecargaPrepagoReferencia._();

  static final RegExp _formato =
      RegExp(r'^RAI-R-[A-Z0-9]{1,8}-[0-9A-F]{2}$');

  /// Idempotente: mismo [recargaId] de Firestore → misma referencia.
  static String generar(String recargaId) {
    final id = recargaId.trim();
    if (id.isEmpty) {
      throw ArgumentError('recargaId vacío');
    }
    final slugRaw = (id.length <= 8 ? id : id.substring(0, 8)).toUpperCase();
    final slug = slugRaw.replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final slugSafe = slug.isEmpty ? 'R' : slug.substring(0, slug.length.clamp(0, 8));
    final cs = _checksum2Hex(id);
    return 'RAI-R-$slugSafe-$cs';
  }

  static String normalizar(String? raw) => (raw ?? '').trim().toUpperCase();

  static bool esFormatoValido(String? raw) {
    final ref = normalizar(raw);
    return ref.isNotEmpty && _formato.hasMatch(ref);
  }

  static String _checksum2Hex(String id) {
    var sum = 0;
    for (final unit in id.codeUnits) {
      sum = (sum + unit) & 0xff;
    }
    return sum.toRadixString(16).padLeft(2, '0').toUpperCase();
  }
}