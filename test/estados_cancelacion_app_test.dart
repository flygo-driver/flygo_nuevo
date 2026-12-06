import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/utils/calculos/estados.dart';

void main() {
  test('estados cancelables antes de abordar incluyen corporativo y pickup', () {
    expect(
      EstadosViaje.estadoEsCancelableApp(EstadosViaje.aceptado),
      isTrue,
    );
    expect(
      EstadosViaje.estadoEsCancelableApp(EstadosViaje.enCaminoPickup),
      isTrue,
    );
    expect(
      EstadosViaje.estadoEsCancelableApp(
        EstadosViaje.enOrigenEsperandoCodigo,
      ),
      isTrue,
    );
    expect(
      EstadosViaje.estadoEsCancelableApp(EstadosViaje.aBordo),
      isFalse,
    );
    expect(
      EstadosViaje.estadoEsCancelableApp(EstadosViaje.enCurso),
      isFalse,
    );
    expect(
      EstadosViaje.clientePuedeCancelarViajeDesdeApp(EstadosViaje.aBordo),
      isFalse,
    );
  });
}
