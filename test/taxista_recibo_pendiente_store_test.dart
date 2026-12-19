import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flygo_nuevo/servicios/taxista_recibo_pendiente_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TaxistaReciboPendienteStore.instance.clear();
  });

  test('markPending acumula varios viajes sin sobrescribir el anterior', () async {
    final TaxistaReciboPendienteStore store =
        TaxistaReciboPendienteStore.instance;

    await store.markPending(viajeId: 'viaje_a', destino: 'Origen A');
    await store.markPending(viajeId: 'viaje_b', destino: 'Origen B');

    expect(store.pendingCount, 2);
    expect(store.pending?.viajeId, 'viaje_a');
    expect(store.tienePendiente('viaje_a'), isTrue);
    expect(store.tienePendiente('viaje_b'), isTrue);
  });

  test('clear solo elimina el viaje indicado', () async {
    final TaxistaReciboPendienteStore store =
        TaxistaReciboPendienteStore.instance;

    await store.markPending(viajeId: 'viaje_a');
    await store.markPending(viajeId: 'viaje_b');
    await store.clear(viajeId: 'viaje_a');

    expect(store.pendingCount, 1);
    expect(store.pending?.viajeId, 'viaje_b');
  });

  test('hydrate migra prefs legacy y persiste cola', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'rai_taxista_recibo_pendiente_viaje_id': 'legacy_1',
      'rai_taxista_recibo_pendiente_destino': 'Centro',
    });
    await TaxistaReciboPendienteStore.instance.clear();

    final TaxistaReciboPendienteStore fresh =
        TaxistaReciboPendienteStore.instance;
    await fresh.hydrate();

    expect(fresh.pendingCount, 1);
    expect(fresh.pending?.viajeId, 'legacy_1');
    expect(fresh.pending?.destino, 'Centro');

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('rai_taxista_recibo_pendiente_viaje_id'), isFalse);
    expect(prefs.getString('rai_taxista_recibo_pendiente_queue_v1'), isNotNull);
  });
}