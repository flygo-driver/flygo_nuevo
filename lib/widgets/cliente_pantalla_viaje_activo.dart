// Enruta al shell del cliente: espera turismo o viaje en curso.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flygo_nuevo/pantallas/cliente/espera_asignacion_turismo.dart';
import 'package:flygo_nuevo/pantallas/cliente/viaje_en_curso_cliente.dart';
import 'package:flygo_nuevo/servicios/active_trip_service.dart';
import 'package:flygo_nuevo/servicios/asignacion_turismo_repo.dart';
import 'package:flygo_nuevo/servicios/bola_modo_operativo_policy.dart';
import 'package:flygo_nuevo/servicios/cliente_modo_viaje_policy.dart';
import 'package:flygo_nuevo/utils/viaje_pool_taxista_gate.dart';
/// Rama del shell cliente según el documento del viaje activo.
enum ClienteShellViajeActivoDestino {
  ocultarReservaLejana,
  esperaTurismo,
  enCurso,
}

/// Decide qué pantalla mostrar cuando [ClienteShell] detecta `viajeActivoId`.
class ClientePantallaViajeActivo extends StatelessWidget {
  const ClientePantallaViajeActivo({super.key, this.viajeEnCursoKey});

  final Key? viajeEnCursoKey;

  static bool debeMostrarEsperaTurismo(Map<String, dynamic> data) {
    return AsignacionTurismoRepo.viajeTurismoEsperandoChofer(data);
  }

  @visibleForTesting
  static ClienteShellViajeActivoDestino destinoShellParaViajeData(
    Map<String, dynamic> data, {
    String? uidCliente,
  }) {
    if (ViajePoolTaxistaGate.esViajeEspejoBolaParaFlujo(data) &&
        (BolaModoOperativoPolicy.espejoListo(data) ||
            ActiveTripService.clienteBlindajeEntradaViajeEnCurso)) {
      return ClienteShellViajeActivoDestino.enCurso;
    }

    final ClienteModoPantalla modo = ClienteModoViajePolicy.resolver(
      viajeDoc: data,
      uidCliente: uidCliente,
      intencion: ClienteModoViajeIntencion.streamOverlay,
    );
    switch (modo) {
      case ClienteModoPantalla.reservaEspera:
      case ClienteModoPantalla.homeLibre:
      case ClienteModoPantalla.postViaje:
        return ClienteShellViajeActivoDestino.ocultarReservaLejana;
      case ClienteModoPantalla.turismoEspera:
        return ClienteShellViajeActivoDestino.esperaTurismo;
      case ClienteModoPantalla.operativoEnCurso:
        return ClienteShellViajeActivoDestino.enCurso;
    }
  }

  /// Misma selección que el [StreamBuilder] del shell (`liteForTests` evita Firebase en tests).
  @visibleForTesting
  static Widget shellChildForViajeDoc({
    required String viajeId,
    required Map<String, dynamic> data,
    Key? viajeEnCursoKey,
    bool liteForTests = false,
  }) {
    switch (destinoShellParaViajeData(data)) {
      case ClienteShellViajeActivoDestino.ocultarReservaLejana:
        return const SizedBox(
          key: Key('cliente_shell_ocultar_reserva_lejana'),
        );
      case ClienteShellViajeActivoDestino.esperaTurismo:
        if (liteForTests) {
          return SizedBox(
            key:
                viajeEnCursoKey ?? ValueKey<String>('espera_turismo_$viajeId'),
          );
        }
        return EsperaAsignacionTurismo(
          key: viajeEnCursoKey ?? ValueKey<String>('espera_turismo_$viajeId'),
          viajeId: viajeId,
          delegarTransicionEnCursoAlRouter: true,
        );
      case ClienteShellViajeActivoDestino.enCurso:
        if (liteForTests) {
          return SizedBox(
            key: viajeEnCursoKey ?? ValueKey<String>('viaje_curso_$viajeId'),
          );
        }
        return ViajeEnCursoCliente(
          key: viajeEnCursoKey ?? ValueKey<String>('viaje_curso_$viajeId'),
          delegarEsperaTurismoAlRouter: true,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      return ViajeEnCursoCliente(
        key: viajeEnCursoKey,
        delegarEsperaTurismoAlRouter: true,
      );
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('usuarios')
          .doc(uid)
          .snapshots(),
      builder: (
        BuildContext context,
        AsyncSnapshot<DocumentSnapshot<Map<String, dynamic>>> userSnap,
      ) {
        String viajeId =
            (userSnap.data?.data()?['viajeActivoId'] ?? '').toString().trim();
        if (viajeId.isEmpty) {
          viajeId = ActiveTripService.viajeOperativoClienteConocido.trim();
        }
        if (viajeId.isEmpty) {
          return ViajeEnCursoCliente(
            key: viajeEnCursoKey,
            delegarEsperaTurismoAlRouter: true,
          );
        }

        final Map<String, dynamic>? peekBootstrap =
            ActiveTripService.peekResumenViajeCliente(viajeId);
        if (peekBootstrap != null &&
            destinoShellParaViajeData(peekBootstrap, uidCliente: uid) ==
                ClienteShellViajeActivoDestino.ocultarReservaLejana) {
          if (ViajePoolTaxistaGate.esViajeEspejoBolaParaFlujo(peekBootstrap) &&
              (BolaModoOperativoPolicy.espejoListo(peekBootstrap) ||
                  ActiveTripService.clienteBlindajeEntradaViajeEnCurso)) {
            return ViajeEnCursoCliente(
              key: viajeEnCursoKey,
              delegarEsperaTurismoAlRouter: true,
            );
          }
          WidgetsBinding.instance.addPostFrameCallback((_) {
            ActiveTripService.liberarReservaProgramadaLejanaEnHome(
              viajeId: viajeId,
              docHint: peekBootstrap,
              salidaReservaExplicita: true,
            );
            ActiveTripService.notificarRebuildShell();
          });
          return const SizedBox(
            key: Key('cliente_shell_ocultar_reserva_lejana_peek'),
          );
        }

        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('viajes')
              .doc(viajeId)
              .snapshots(),
          builder: (
            BuildContext context,
            AsyncSnapshot<DocumentSnapshot<Map<String, dynamic>>> viajeSnap,
          ) {
            if (!viajeSnap.hasData || !viajeSnap.data!.exists) {
              if (peekBootstrap != null &&
                  destinoShellParaViajeData(peekBootstrap, uidCliente: uid) ==
                      ClienteShellViajeActivoDestino.ocultarReservaLejana) {
                return const SizedBox(
                  key: Key('cliente_shell_ocultar_reserva_lejana_loading'),
                );
              }
              return ViajeEnCursoCliente(
                key: viajeEnCursoKey,
                delegarEsperaTurismoAlRouter: true,
              );
            }
            final Map<String, dynamic> data = viajeSnap.data!.data()!;
            final ClienteShellViajeActivoDestino destino =
                destinoShellParaViajeData(data, uidCliente: uid);
            if (destino == ClienteShellViajeActivoDestino.ocultarReservaLejana) {
              if (ViajePoolTaxistaGate.esViajeEspejoBolaParaFlujo(data) &&
                  (BolaModoOperativoPolicy.espejoListo(data) ||
                      ActiveTripService.clienteBlindajeEntradaViajeEnCurso)) {
                return ViajeEnCursoCliente(
                  key: viajeEnCursoKey,
                  delegarEsperaTurismoAlRouter: true,
                );
              }
              WidgetsBinding.instance.addPostFrameCallback((_) {
                ActiveTripService.liberarReservaProgramadaLejanaEnHome(
                  viajeId: viajeId,
                  docHint: data,
                  salidaReservaExplicita: true,
                );
                ActiveTripService.notificarRebuildShell();
              });
              return const SizedBox(
                key: Key('cliente_shell_ocultar_reserva_lejana_stream'),
              );
            }
            return shellChildForViajeDoc(
              viajeId: viajeId,
              data: data,
              viajeEnCursoKey: viajeEnCursoKey,
            );
          },
        );
      },
    );
  }
}
