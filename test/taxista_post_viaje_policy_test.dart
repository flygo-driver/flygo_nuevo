import 'package:flutter_test/flutter_test.dart';

import 'package:flygo_nuevo/servicios/taxista_post_viaje_policy.dart';
import 'package:flygo_nuevo/servicios/taxista_recibo_pendiente_store.dart';

void main() {
  test('efectivo sin confirmar en sesión bloquea', () {
    final TaxistaPostViajeDecision d =
        TaxistaPostViajePolicy.evaluarDesdeEstado(
      cobroEfectivoBloqueoActivo: true,
      pendientes: const <TaxistaReciboPendiente>[],
    );
    expect(d.permitido, isFalse);
    expect(
      d.motivo,
      TaxistaPostViajeBloqueoMotivo.cobroSinConfirmarSesion,
    );
  });

  test('cobro manual en cola bloquea aunque count sea 1', () {
    final TaxistaPostViajeDecision d =
        TaxistaPostViajePolicy.evaluarDesdeEstado(
      cobroEfectivoBloqueoActivo: false,
      pendientes: const <TaxistaReciboPendiente>[
        TaxistaReciboPendiente(
          viajeId: 'a',
          cobroManualPendiente: true,
        ),
      ],
    );
    expect(d.permitido, isFalse);
    expect(
      d.motivo,
      TaxistaPostViajeBloqueoMotivo.cobroSinConfirmarComprobante,
    );
  });

  test('un comprobante digital permite otro viaje', () {
    final TaxistaPostViajeDecision d =
        TaxistaPostViajePolicy.evaluarDesdeEstado(
      cobroEfectivoBloqueoActivo: false,
      pendientes: const <TaxistaReciboPendiente>[
        TaxistaReciboPendiente(viajeId: 'a'),
      ],
    );
    expect(d.permitido, isTrue);
  });

  test('dos comprobantes pendientes bloquean', () {
    final TaxistaPostViajeDecision d =
        TaxistaPostViajePolicy.evaluarDesdeEstado(
      cobroEfectivoBloqueoActivo: false,
      pendientes: const <TaxistaReciboPendiente>[
        TaxistaReciboPendiente(viajeId: 'a'),
        TaxistaReciboPendiente(viajeId: 'b'),
      ],
    );
    expect(d.permitido, isFalse);
    expect(
      d.motivo,
      TaxistaPostViajeBloqueoMotivo.comprobantesAcumulados,
    );
  });
}