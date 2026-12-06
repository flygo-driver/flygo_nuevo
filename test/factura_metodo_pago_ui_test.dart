import 'package:flutter_test/flutter_test.dart';

import 'package:flygo_nuevo/pantallas/comun/factura_viaje.dart';
import 'package:flygo_nuevo/servicios/cliente_metodo_pago_viaje_ui.dart';
import 'package:flygo_nuevo/utils/metodo_pago_viaje.dart';

void main() {
  setUp(ClienteMetodoPagoViajeUi.limpiarTodo);
  tearDown(ClienteMetodoPagoViajeUi.limpiarTodo);

  test('comprobante refleja efectivo elegido aunque el doc siga en tarjeta', () {
    ClienteMetodoPagoViajeUi.marcar(viajeId: 'v1', categoria: 'efectivo');
    final Map<String, dynamic> doc = <String, dynamic>{
      'metodoPago': 'Tarjeta',
      'cobroClientePendiente': true,
    };
    final Map<String, dynamic> ui =
        facturaDataConMetodoPagoUi(data: doc, viajeId: 'v1');
    expect(ui['metodoPago'], 'Efectivo');
    expect(MetodoPagoViaje.cobroClienteBloqueaApp(ui), isFalse);
  });

  test('lista para continuar usa elección local en factura', () {
    ClienteMetodoPagoViajeUi.marcar(viajeId: 'v2', categoria: 'efectivo');
    final Map<String, dynamic> doc = <String, dynamic>{
      'completado': true,
      'estado': 'completado',
      'precio': 100.0,
      'metodoPago': 'Tarjeta',
      'cobroClientePendiente': true,
      'payment': <String, dynamic>{'status': 'pending'},
    };
    expect(
      facturaViajeListaParaContinuarFlujo(
        data: doc,
        role: 'cliente',
        viajeId: 'v2',
      ),
      isTrue,
    );
  });
}