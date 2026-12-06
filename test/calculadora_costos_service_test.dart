import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/servicios/calculadora_costos_service.dart';

void main() {
  group('CalculadoraCostosService', () {
    test('tarifa 1000 → fee 45 y total 1045', () {
      expect(CalculadoraCostosService.serviceFeeTarjeta(1000), 45);
      expect(CalculadoraCostosService.totalPasajero(1000, 'tarjeta'), 1045);
    });

    test('tarifa 100 → fee mínimo 15', () {
      expect(CalculadoraCostosService.serviceFeeTarjeta(100), 15);
      expect(CalculadoraCostosService.totalPasajero(100, 'tarjeta'), 115);
    });

    test('efectivo y transferencia sin fee', () {
      expect(CalculadoraCostosService.totalPasajero(1000, 'efectivo'), 1000);
      expect(CalculadoraCostosService.totalPasajero(1000, 'transferencia'), 1000);
    });
  });
}
