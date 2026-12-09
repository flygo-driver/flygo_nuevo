import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/utils/recarga_prepago_referencia.dart';

void main() {
  test('mismo recargaId genera la misma referencia RAI-R', () {
    const id = 'abc123xyz789';
    final a = RecargaPrepagoReferencia.generar(id);
    final b = RecargaPrepagoReferencia.generar(id);
    expect(a, b);
    expect(RecargaPrepagoReferencia.esFormatoValido(a), isTrue);
    expect(a.startsWith('RAI-R-'), isTrue);
  });

  test('ids distintos generan referencias distintas', () {
    final a = RecargaPrepagoReferencia.generar('docA111');
    final b = RecargaPrepagoReferencia.generar('docB222');
    expect(a, isNot(equals(b)));
  });
}