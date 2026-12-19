import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/utils/rai_destino_desde_voz.dart';
import 'package:flygo_nuevo/servicios/rai_asistente_viaje_voz.dart';
import 'package:flygo_nuevo/utils/ux_log.dart';

void main() {
  test('cotización extrae destino Boca Chica', () {
    final dest = RaiDestinoDesdeVoz.extraerDestinoCotizacion(
      '¿Cuánto cuesta ir a Boca Chica?',
    );
    expect(dest, isNotNull);
    expect(dest!.toLowerCase(), contains('boca chica'));
  });
  test('aeropuerto genérico sin alias específico', () {
    expect(RaiDestinoDesdeVoz.esAeropuertoGenerico('aeropuerto'), isTrue);
    expect(
      RaiDestinoDesdeVoz.esAeropuertoGenerico(
        'Aeropuerto Internacional de las Américas',
      ),
      isFalse,
    );
  });
  test('alias AILA y SDQ normalizan Las Américas', () {
    final a = RaiDestinoDesdeVoz.analizar('llévame a AILA');
    expect(
      a.consultaPlaces.toLowerCase(),
      contains('américa'),
    );
  });
  test('recotización vehículo mismo destino', () {
    expect(
      RaiDestinoDesdeVoz.esRecotizacionMismoDestino('¿y en jeepeta?'),
      isTrue,
    );
    expect(
      RaiDestinoDesdeVoz.esRecotizacionMismoDestino(
        '¿Cuánto cuesta ir a Yamasa?',
      ),
      isFalse,
    );
  });
  test('voz: quiero ir a Yamasa normaliza y sugiere Jeepeta', () {
    final a = RaiDestinoDesdeVoz.analizar('yo quiero ir a Yamasa');
    expect(a.tieneDestinoParaBuscar, isTrue);
    expect(a.consultaPlaces.toLowerCase(), contains('yamasa'));
    final veh = RaiAsistenteViajeVoz.tipoVehiculoDesdeTexto(a.textoOriginal);
    expect(veh, 'Jeepeta');
  });
  test('firebaseFunctionsCodeIsTransient reconoce códigos reintentables', () {
    expect(firebaseFunctionsCodeIsTransient('unavailable'), isTrue);
    expect(firebaseFunctionsCodeIsTransient('deadline-exceeded'), isTrue);
    expect(firebaseFunctionsCodeIsTransient('permission-denied'), isFalse);
    expect(firebaseFunctionsCodeIsTransient('failed-precondition'), isFalse);
  });
}
