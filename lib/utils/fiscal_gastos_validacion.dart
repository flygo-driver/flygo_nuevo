/// Validaciones cliente (espajan servidor 606).
class FiscalGastosValidacion {
  FiscalGastosValidacion._();

  static String soloDigitos(String valor) =>
      valor.replaceAll(RegExp(r'\D'), '');

  static String? errorRncOCedula(String raw) {
    final d = soloDigitos(raw.trim());
    if (d.length == 9 || d.length == 11) return null;
    return 'RNC (9 dígitos) o cédula (11 dígitos) inválidos.';
  }

  static String? errorNcf(String raw) {
    final n = raw.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (n.isEmpty) return 'NCF requerido.';
    final serieB =
        n.length == 11 && RegExp(r'^[A-Z]\d{10}$').hasMatch(n);
    final serieE =
        n.length == 13 && RegExp(r'^E\d{12}$').hasMatch(n);
    if (serieB || serieE) return null;
    return 'NCF inválido: serie B (11) o e-NCF E (13 caracteres).';
  }
}