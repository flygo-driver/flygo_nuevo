import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/servicios/corporativo_compartido_context_builder.dart';
import 'package:flygo_nuevo/servicios/corporativo_compartido_coordinator.dart';
import 'package:flygo_nuevo/servicios/corporativo_compartido_policy.dart';

void main() {
  const CorporativoCompartidoViajeSnapshot viajeOk =
      CorporativoCompartidoViajeSnapshot(
    viajeId: 'v_corp',
    asignadoAlChofer: true,
    listoParaAbrir: true,
    empresaVigente: true,
  );

  group('CorporativoCompartidoPolicy.resolver', () {
    test('sin contexto corporativo → homeLibre', () {
      final CorporativoCompartidoPolicyResult r =
          CorporativoCompartidoPolicy.resolver(
        const CorporativoCompartidoContext(),
      );
      expect(r.modo, ModoCorporativoCompartido.homeLibre);
    });

    test('viaje listo y asignado → rutaCorporativaEnCurso', () {
      final CorporativoCompartidoPolicyResult r =
          CorporativoCompartidoPolicy.resolver(
        const CorporativoCompartidoContext(
          viajeCorporativoPreferido: viajeOk,
        ),
      );
      expect(r.modo, ModoCorporativoCompartido.rutaCorporativaEnCurso);
      expect(r.viajeCorporativoId, 'v_corp');
    });

    test('viaje activo id coincide → rutaCorporativaEnCurso', () {
      final CorporativoCompartidoPolicyResult r =
          CorporativoCompartidoPolicy.resolver(
        const CorporativoCompartidoContext(
          viajeActivoId: 'v_corp',
          viajeCorporativoPreferido: CorporativoCompartidoViajeSnapshot(
            viajeId: 'v_corp',
            asignadoAlChofer: true,
            listoParaAbrir: false,
            enCursoReal: true,
            empresaVigente: true,
          ),
        ),
      );
      expect(r.modo, ModoCorporativoCompartido.rutaCorporativaEnCurso);
    });

    test('plantilla hoy sin viaje publicado → esperaAsignacionCorp', () {
      final CorporativoCompartidoPolicyResult r =
          CorporativoCompartidoPolicy.resolver(
        const CorporativoCompartidoContext(
          espera: CorporativoCompartidoEsperaSnapshot(
            plantillaActiva: true,
            tieneRutaFijaHoy: true,
            viajePublicadoHoy: false,
          ),
        ),
      );
      expect(r.modo, ModoCorporativoCompartido.esperaAsignacionCorp);
    });

    test('publicado pero no listo → esperaAsignacionCorp', () {
      final CorporativoCompartidoPolicyResult r =
          CorporativoCompartidoPolicy.resolver(
        const CorporativoCompartidoContext(
          viajeCorporativoPreferido: CorporativoCompartidoViajeSnapshot(
            viajeId: 'v_wait',
            asignadoAlChofer: true,
            listoParaAbrir: false,
            empresaVigente: true,
          ),
          espera: CorporativoCompartidoEsperaSnapshot(
            plantillaActiva: true,
            tieneRutaFijaHoy: true,
            viajePublicadoHoy: true,
            listoSegunOperacion: false,
            viajeListoParaUi: false,
          ),
        ),
      );
      expect(r.modo, ModoCorporativoCompartido.esperaAsignacionCorp);
    });

    test('completado → terminalCorp', () {
      final CorporativoCompartidoPolicyResult r =
          CorporativoCompartidoPolicy.resolver(
        const CorporativoCompartidoContext(
          viajeCorporativoPreferido: CorporativoCompartidoViajeSnapshot(
            viajeId: 'v_done',
            asignadoAlChofer: true,
            completado: true,
            empresaVigente: true,
          ),
        ),
      );
      expect(r.modo, ModoCorporativoCompartido.terminalCorp);
    });

    test('superseded → bloqueado', () {
      final CorporativoCompartidoPolicyResult r =
          CorporativoCompartidoPolicy.resolver(
        const CorporativoCompartidoContext(
          viajeCorporativoPreferido: CorporativoCompartidoViajeSnapshot(
            viajeId: 'v_old',
            asignadoAlChofer: true,
            superseded: true,
          ),
        ),
      );
      expect(r.modo, ModoCorporativoCompartido.bloqueado);
      expect(r.motivoBloqueo, 'viaje_superseded');
    });

    test('empresa no vigente → bloqueado', () {
      final CorporativoCompartidoPolicyResult r =
          CorporativoCompartidoPolicy.resolver(
        const CorporativoCompartidoContext(
          viajeCorporativoPreferido: CorporativoCompartidoViajeSnapshot(
            viajeId: 'v_x',
            asignadoAlChofer: true,
            empresaVigente: false,
          ),
        ),
      );
      expect(r.modo, ModoCorporativoCompartido.bloqueado);
    });

    test('dismissed hoy sin completar → homeLibre (no auto-abrir)', () {
      final CorporativoCompartidoPolicyResult r =
          CorporativoCompartidoPolicy.resolver(
        const CorporativoCompartidoContext(
          viajeCorporativoPreferido: CorporativoCompartidoViajeSnapshot(
            viajeId: 'v_dismiss',
            asignadoAlChofer: true,
            listoParaAbrir: true,
            dismissedHoy: true,
            empresaVigente: true,
          ),
        ),
      );
      expect(r.modo, ModoCorporativoCompartido.homeLibre);
    });
  });

  group('CorporativoCompartidoContextBuilder', () {
    test('viajeDesdeDocumento — asignado y listo', () {
      const uid = 'chofer_1';
      final snap = CorporativoCompartidoContextBuilder.viajeDesdeDocumento(
        viajeId: 'v1',
        data: const {
          'corporativo': true,
          'uidTaxista': uid,
          'corporativoModoInformativo': true,
        },
        uidTaxista: uid,
        listoParaAbrir: true,
        empresaVigente: true,
      );
      expect(snap.asignadoAlChofer, isTrue);
      expect(snap.listoParaAbrir, isTrue);
      expect(snap.operable, isTrue);

      final ctx = CorporativoCompartidoContextBuilder.armar(
        uidTaxista: uid,
        viajePreferido: snap,
        usuarioData: const {'viajeActivoId': '', 'siguienteViajeId': ''},
      );
      final plan = CorporativoCompartidoCoordinator.planificar(ctx);
      expect(plan.modo, ModoCorporativoCompartido.rutaCorporativaEnCurso);
      expect(
        plan.accion,
        AccionNavegacionCorporativoCompartido.abrirRutaCorporativa,
      );
    });

    test('armar con pool bloqueante → encolar en coordinator', () {
      const uid = 'chofer_1';
      final viajeSnap = CorporativoCompartidoContextBuilder.viajeDesdeDocumento(
        viajeId: 'v_corp',
        data: const {
          'corporativo': true,
          'uidTaxista': uid,
        },
        uidTaxista: uid,
        listoParaAbrir: true,
        empresaVigente: true,
      );
      final ctx = CorporativoCompartidoContextBuilder.armar(
        uidTaxista: uid,
        viajePreferido: viajeSnap,
        usuarioData: const {'viajeActivoId': 'v_pool', 'siguienteViajeId': ''},
        poolNoCorporativoBloqueante: true,
      );
      final plan = CorporativoCompartidoCoordinator.planificar(ctx);
      expect(
        plan.accion,
        AccionNavegacionCorporativoCompartido.encolarRutaCorporativa,
      );
    });

    test('esperaDesdeOperacion — plantilla sin viaje publicado', () {
      final esp = CorporativoCompartidoContextBuilder.esperaDesdeOperacion({
        'rutasFijas': [
          {
            'activa': true,
            'viajeHoyId': '',
            'listoParaAbrir': false,
          },
        ],
      });
      expect(esp.plantillaActiva, isTrue);
      expect(esp.viajePublicadoHoy, isFalse);

      final ctx = CorporativoCompartidoContext(
        espera: esp,
      );
      final r = CorporativoCompartidoPolicy.resolver(ctx);
      expect(r.modo, ModoCorporativoCompartido.esperaAsignacionCorp);
    });
  });

  group('CorporativoCompartidoCoordinator.planificar', () {
    test('ruta en curso + pool bloqueante → encolar', () {
      final CorporativoCompartidoPlan plan =
          CorporativoCompartidoCoordinator.planificar(
        const CorporativoCompartidoContext(
          viajeActivoId: 'v_pool',
          poolNoCorporativoBloqueante: true,
          viajeCorporativoPreferido: viajeOk,
        ),
      );
      expect(plan.modo, ModoCorporativoCompartido.rutaCorporativaEnCurso);
      expect(
        plan.accion,
        AccionNavegacionCorporativoCompartido.encolarRutaCorporativa,
      );
    });

    test('ruta listo sin bloqueo pool → abrir', () {
      final CorporativoCompartidoPlan plan =
          CorporativoCompartidoCoordinator.planificar(
        const CorporativoCompartidoContext(
          viajeCorporativoPreferido: viajeOk,
        ),
      );
      expect(
        plan.accion,
        AccionNavegacionCorporativoCompartido.abrirRutaCorporativa,
      );
    });
  });
}