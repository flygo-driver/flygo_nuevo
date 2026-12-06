import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/utils/cliente_pin_seguridad.dart';
import 'package:flygo_nuevo/utils/viaje_codigo_verificacion_helper.dart';

void main() {
  test('PIN determinístico: mismo uid → mismo PIN de 6 dígitos', () {
    const String uid = 'cliente_test_uid_abc_123';
    final String a = ClientePinSeguridad.pinDeterministicoDesdeUid(uid);
    final String b = ClientePinSeguridad.pinDeterministicoDesdeUid(uid);
    expect(a, b);
    expect(ViajeCodigoVerificacionHelper.pinValido(a), isTrue);
  });

  test('resolverPin prioriza pinAbordajeSeguridad del usuario', () {
    expect(
      ClientePinSeguridad.resolverPin(
        uidCliente: 'cualquier',
        userData: <String, dynamic>{
          ClientePinSeguridad.campoUsuario: '482910',
        },
      ),
      '482910',
    );
  });
}