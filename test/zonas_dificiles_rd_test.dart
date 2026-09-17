import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/zonas_dificiles_rd.dart';

void main() {
  test('detecta sabana perdida en centro aproximado', () {
    final z = ZonasDificilesRd.zonaEnPunto(
      lat: 18.512,
      lon: -69.848,
    );
    expect(z, isNotNull);
    expect(z!.id, 'sabana_perdida');
  });

  test('detecta zona por destino pantoja', () {
    final z = ZonasDificilesRd.zonaEnTrayecto(
      latDestino: 18.448,
      lonDestino: -70.072,
    );
    expect(z, isNotNull);
    expect(z!.id, 'pantoja');
  });

  test('zona colonial no esta en catalogo dificil', () {
    final z = ZonasDificilesRd.zonaEnPunto(
      lat: 18.463,
      lon: -69.937,
    );
    expect(z, isNull);
  });
}
