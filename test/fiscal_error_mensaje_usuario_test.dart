import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/utils/fiscal_error_mensaje_usuario.dart';

void main() {
  test('OAuth 500 Pronesoft', () {
    final msg = FiscalErrorMensajeUsuario.desdeTecnico(
      'Error: Pronesoft OAuth 500 Internal Server Error: Error interno del servidor',
    );
    expect(msg, contains('500'));
    expect(msg, contains('CLIENT_SECRET'));
  });

  test('OAuth 503 Pronesoft', () {
    final msg = FiscalErrorMensajeUsuario.desdeTecnico(
      'Pronesoft OAuth 503: sin detalle',
    );
    expect(msg, contains('503'));
    expect(msg, contains('Pronesoft'));
  });

  test('pasa mensaje corto tal cual', () {
    expect(
      FiscalErrorMensajeUsuario.desdeTecnico('Error de prueba'),
      'Error de prueba',
    );
  });
}