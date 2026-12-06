import 'package:flutter_test/flutter_test.dart';

import 'package:flygo_nuevo/config/retiro_billetera_constantes.dart';
import 'package:flygo_nuevo/utils/retiro_monto_validacion.dart';

void main() {
  test('vacío devuelve error', () {
    final r = RetiroMontoValidacion.evaluar(raw: '', saldoDisponible: 1500);
    expect(r.monto, isNull);
    expect(r.error, isNotNull);
  });

  test('rechaza por debajo del mínimo', () {
    final r = RetiroMontoValidacion.evaluar(
      raw: '499',
      saldoDisponible: 2000,
    );
    expect(r.monto, isNull);
    expect(r.error, contains('retiro mínimo'));
  });

  test('rechaza si monto supera saldo (sin sumar fee al débito)', () {
    final r = RetiroMontoValidacion.evaluar(
      raw: '501',
      saldoDisponible: 500,
    );
    expect(r.monto, isNull);
    expect(r.error, contains('saldo disponible'));
  });

  test('acepta retirar todo el saldo 500 → neto 475', () {
    final r = RetiroMontoValidacion.evaluar(
      raw: '500',
      saldoDisponible: 500,
    );
    expect(r.error, isNull);
    expect(r.monto, 500);
    expect(RetiroBilleteraConstantes.montoNetoBanco(r.monto!), 475);
  });

  test('monto válido redondeado', () {
    final r = RetiroMontoValidacion.evaluar(
      raw: '600,50',
      saldoDisponible: 700,
    );
    expect(r.error, isNull);
    expect(r.monto, 600.5);
    expect(RetiroBilleteraConstantes.montoNetoBanco(600.5), 575.5);
  });
}
