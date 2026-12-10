// Pantalla dedicada: mapa + pasos de viaje (acordada / en curso) sin el tablero completo.
// Reutiliza los mismos widgets que la tarjeta del tablero; no cambia reglas ni repositorio.

import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flygo_nuevo/pantallas/comun/bola_pueblo_actions.dart';
import 'package:flygo_nuevo/pantallas/comun/factura_bola_pueblo.dart';
import 'package:flygo_nuevo/servicios/bola_entrada_viaje_coordinator.dart';
import 'package:flygo_nuevo/servicios/bola_nav_coordination_guard.dart';
import 'package:flygo_nuevo/servicios/bola_pueblo_repo.dart';
import 'package:flygo_nuevo/servicios/finance_config_service.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';
import 'package:flygo_nuevo/utilidades/constante.dart' show etiquetaBolaAhorroUi;
import 'package:flygo_nuevo/utils/viaje_pool_taxista_gate.dart';
import 'package:flygo_nuevo/widgets/bola_post_factura_reopen_guard.dart';
import 'package:flygo_nuevo/widgets/mapa_tiempo_real.dart';
import 'package:flygo_nuevo/utils/metodo_pago_viaje.dart';
import 'package:flygo_nuevo/utils/pago_tarjeta_cliente_gate.dart';
import 'package:flygo_nuevo/widgets/rai_pago_tarjeta_panel.dart';
import 'package:flygo_nuevo/widgets/tarjeta_pago_estado_viaje.dart';
import 'package:flygo_nuevo/widgets/bola_cliente_pin_escudo_bar.dart';
import 'package:flygo_nuevo/widgets/bola/bola_viaje_operativo_resumen_card.dart';

/// Modo viaje Bola: navegación y pasos a pantalla completa (cliente o taxista asignado).
class BolaPuebloViajeActivoPage extends StatelessWidget {
  const BolaPuebloViajeActivoPage({super.key, required this.bolaId});

  final String bolaId;

  static double? _coordNum(Map<String, dynamic> m, String k) {
    final v = m[k];
    if (v is num) return v.toDouble();
    return null;
  }

  static LatLng? _taxistaLatLngDesdeUsuario(Map<String, dynamic> m) {
    final dynamic a = m['location'];
    final dynamic b = m['ubicacion'];
    final dynamic c = m['ultimaUbicacion'];
    GeoPoint? gp;
    if (a is GeoPoint) gp = a;
    if (gp == null && b is GeoPoint) gp = b;
    if (gp == null && c is GeoPoint) gp = c;
    if (gp != null) return LatLng(gp.latitude, gp.longitude);

    final dynamic latRaw = m['lat'] ?? m['latTaxista'];
    final dynamic lonRaw = m['lon'] ?? m['lng'] ?? m['lonTaxista'];
    final double? lat = (latRaw is num) ? latRaw.toDouble() : null;
    final double? lon = (lonRaw is num) ? lonRaw.toDouble() : null;
    if (lat == null || lon == null) return null;
    return LatLng(lat, lon);
  }

  static String _fmtHoraFecha(Timestamp ts) {
    final d = ts.toDate();
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    final hh = d.hour.toString().padLeft(2, '0');
    final mi = d.minute.toString().padLeft(2, '0');
    return '$dd/$mm $hh:$mi';
  }

  static String _actorPago(String uid, String uidTaxista, String uidCliente) {
    if (uid == uidTaxista) return 'conductor';
    if (uid == uidCliente) return 'pasajero';
    return 'usuario';
  }

  static bool _cuentaBancariaCompleta(
    String banco,
    String cuenta,
    String titular,
  ) {
    return banco.isNotEmpty && cuenta.isNotEmpty && titular.isNotEmpty;
  }

  static Widget _filaCopiar({
    required BuildContext context,
    required String etiqueta,
    required String valor,
    required Color fg,
    required Color fgMuted,
  }) {
    if (valor.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  etiqueta,
                  style: TextStyle(
                    color: fgMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  valor,
                  style: TextStyle(
                    color: fg,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copiar',
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: valor));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('$etiqueta copiado'),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
            icon: Icon(Icons.copy_rounded, size: 20, color: cs.primary),
          ),
        ],
      ),
    );
  }

  static double _distKm(LatLng a, LatLng b) {
    const double r = 6371.0;
    final double dLat = (b.latitude - a.latitude) * math.pi / 180.0;
    final double dLon = (b.longitude - a.longitude) * math.pi / 180.0;
    final double la1 = a.latitude * math.pi / 180.0;
    final double la2 = b.latitude * math.pi / 180.0;
    final double h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(la1) * math.cos(la2) * math.sin(dLon / 2) * math.sin(dLon / 2);
    final double c = 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
    return r * c;
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: Text(etiquetaBolaAhorroUi)),
        body: const Center(child: Text('Iniciá sesión')),
      );
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('bolas_pueblo')
          .doc(bolaId)
          .snapshots(),
      builder: (context, bolaSnap) {
        final c = BolaPuebloColors.of(context);
        if (bolaSnap.connectionState == ConnectionState.waiting &&
            !bolaSnap.hasData) {
          return Scaffold(
            backgroundColor: c.bgDeep,
            appBar: AppBar(
              backgroundColor: c.appBarScrim,
              title: const Text('Cargando…'),
            ),
            body: const Center(
                child:
                    CircularProgressIndicator(color: BolaPuebloTheme.accent)),
          );
        }
        if (!bolaSnap.hasData || !(bolaSnap.data?.exists ?? false)) {
          return Scaffold(
            backgroundColor: c.bgDeep,
            appBar: AppBar(
              backgroundColor: c.appBarScrim,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver al tablero',
                onPressed: () =>
                    NavigationService.popOrGoBolaTablero(context),
              ),
              title: Text(etiquetaBolaAhorroUi),
            ),
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Publicación no encontrada',
                      style: TextStyle(color: c.onMuted)),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () =>
                        NavigationService.popOrGoBolaTablero(context),
                    child: const Text('Volver al tablero'),
                  ),
                ],
              ),
            ),
          );
        }

        final data = bolaSnap.data!.data() ?? {};
        final estado = (data['estado'] ?? '').toString();
        final uidTaxista = (data['uidTaxista'] ?? '').toString();
        final uidCliente = (data['uidCliente'] ?? '').toString();
        final bool partActivo =
            uidTaxista == user.uid ||
            BolaPuebloRepo.clienteTieneBolaActivaEnDoc(data, user.uid);

        if (!partActivo || (estado != 'acordada' && estado != 'en_curso')) {
          if (partActivo && estado == 'finalizada') {
            return BolaViajeTerminalPage(
              bolaId: bolaId,
              uid: user.uid,
              uidTaxista: uidTaxista,
              terminal: BolaViajeTerminal.finalizada,
            );
          }
          if (partActivo && estado == 'cancelada') {
            return BolaViajeTerminalPage(
              bolaId: bolaId,
              uid: user.uid,
              uidTaxista: uidTaxista,
              terminal: BolaViajeTerminal.cancelada,
              mensajeCancelacion:
                  BolaPuebloRepo.mensajeCancelacionParaParticipante(
                data,
                user.uid,
              ),
            );
          }
          if (partActivo && estado == 'abierta') {
            return _BolaRedirigirAlTablero(
              mensaje:
                  'Negociá tarifa en el tablero. Cuando acuerdes, entrás a Mi viaje en curso.',
            );
          }
          final bool aunAbierta = estado == 'abierta';
          return Scaffold(
            backgroundColor: c.bgDeep,
            appBar: AppBar(
              backgroundColor: c.appBarScrim,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver al tablero',
                onPressed: () =>
                    NavigationService.popOrGoBolaTablero(context),
              ),
              title: Text(etiquetaBolaAhorroUi),
            ),
            body: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      aunAbierta
                          ? 'Tu publicación está en el tablero. Cuando acuerdes tarifa con un conductor o pasajero, podrás seguir el viaje aquí.'
                          : 'Esta bola ya no está en modo viaje para vos, o aún no hay acuerdo.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.onMuted, height: 1.4),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: () =>
                          NavigationService.popOrGoBolaTablero(context),
                      child: const Text('Volver al tablero'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('usuarios')
              .doc(user.uid)
              .snapshots(),
          builder: (context, usrSnap) {
            final ud = usrSnap.data?.data() ?? const <String, dynamic>{};
            final rol = (ud['rol'] ?? 'cliente').toString();
            final esTaxistaRol = rol == 'taxista' || rol == 'driver';
            final soyTaxistaAsignado = uidTaxista == user.uid;
            final soyClienteAsignado =
                BolaPuebloRepo.clienteTieneBolaActivaEnDoc(data, user.uid);

            final origen = (data['origen'] ?? '').toString();
            final destino = (data['destino'] ?? '').toString();
            final tipo = (data['tipo'] ?? '').toString();
            final oLa = _coordNum(data, 'origenLat');
            final oLo = _coordNum(data, 'origenLon');
            final dLa = _coordNum(data, 'destinoLat');
            final dLo = _coordNum(data, 'destinoLon');
            LatLng? oo;
            LatLng? dd;
            List<LatLng>? poly;
            if (oLa != null && oLo != null && dLa != null && dLo != null) {
              oo = LatLng(oLa, oLo);
              dd = LatLng(dLa, dLo);
            }
            final bool mostrarTaxistaEnMapa = soyClienteAsignado &&
                uidTaxista.isNotEmpty &&
                (estado == 'acordada' || estado == 'en_curso');
            if (!mostrarTaxistaEnMapa && oo != null && dd != null) {
              poly = <LatLng>[oo, dd];
            }

            final fg = c.onSurface;
            final fgMuted = c.onMuted;
            final pickupConfirmadoTaxista =
                data['pickupConfirmadoTaxista'] == true;
            final codigoBola =
                (data['codigoVerificacionBola'] ?? '').toString();
            final codigoGeneradoEn = data['codigoGeneradoEn'];
            final bool confTax = data['confirmacionTaxistaFinal'] == true;
            final bool confCli = data['confirmacionClienteFinal'] == true;
            final bool codigoVerificado = data['codigoVerificado'] == true;
            final comisionRd = ((data['comisionRd'] ?? 0) as num).toDouble();
            final netoChofer =
                ((data['gananciaNetaChoferRd'] ?? 0) as num).toDouble();
            final String metodoPago =
                (data['metodoPago'] ?? 'efectivo').toString().toLowerCase();
            final String metodoPagoBy =
                (data['metodoPagoUpdatedBy'] ?? '').toString();
            final Timestamp? metodoPagoAt =
                data['metodoPagoUpdatedAt'] is Timestamp
                    ? data['metodoPagoUpdatedAt'] as Timestamp
                    : null;
            final montoAcordadoRd =
                ((data['montoAcordadoRd'] ?? 0) as num).toDouble();
            final monto = ((data['montoSugeridoRd'] ?? 0) as num).toDouble();
            final owner = (data['createdByNombre'] ?? 'Usuario').toString();
            final fecha = BolaPuebloFormat.fmtTs(data['fechaSalida']);
            final nota = (data['nota'] ?? '').toString();
            final distanciaKm = ((data['distanciaKm'] ?? 0) as num).toDouble();
            final pasajeros =
                ((data['pasajeros'] ?? 1) as num).toInt().clamp(1, 8);
            final String viajeEspejoId =
                (data['viajeEspejoId'] ?? '').toString().trim();
            final bool mapaEstiloCalleBlanca =
                soyClienteAsignado && mostrarTaxistaEnMapa;
            final double bottomPad =
                BolaPuebloUi.listScrollPaddingInsideSafeArea(
              context,
              left: 18,
              top: 16,
              right: 18,
            ).bottom;
            final double tecladoInset = MediaQuery.viewInsetsOf(context).bottom;
            final int flexMapa = tecladoInset > 0 ? 16 : 42;
            final int flexPanel = tecladoInset > 0 ? 84 : 58;

            return _BolaEspejoPoolAutoNavListener(
              bolaId: bolaId,
              viajeEspejoId: viajeEspejoId,
              esClienteAsignado: soyClienteAsignado,
              esTaxistaAsignado: soyTaxistaAsignado,
              child: Scaffold(
              resizeToAvoidBottomInset: true,
              backgroundColor: c.bgDeep,
              appBar: AppBar(
                backgroundColor: c.appBarScrim,
                elevation: 0,
                foregroundColor: c.onSurface,
                leading: IconButton(
                  icon: Icon(Icons.arrow_back_rounded, color: c.onSurface),
                  tooltip: 'Volver al tablero',
                  onPressed: () =>
                      NavigationService.popOrGoBolaTablero(context),
                ),
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Viaje · $etiquetaBolaAhorroUi',
                      style: BolaPuebloUi.screenTitleBola(context),
                    ),
                    Text(
                      estado == 'en_curso'
                          ? 'En curso'
                          : (soyClienteAsignado
                              ? 'Tu conductor va por vos'
                              : 'Andá a buscar al pasajero'),
                      style: TextStyle(
                          color: c.onMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                actions: [
                  IconButton(
                    tooltip: esTaxistaRol
                        ? 'Volver a Mi trabajo'
                        : 'Volver al inicio',
                    icon: Icon(Icons.home_rounded, color: c.onSurface),
                    onPressed: () => unawaited(
                      BolaBoardVolverInicioButton.irAlInicio(
                        context,
                        esTaxista: esTaxistaRol,
                        faseViaje: estado,
                        bolaId: bolaId,
                      ),
                    ),
                  ),
                ],
              ),
              body: SafeArea(
                top: false,
                bottom: true,
                child: Column(
                  children: [
                  Expanded(
                    flex: flexMapa,
                    child: !mostrarTaxistaEnMapa
                        ? MapaTiempoReal(
                            esCliente: !esTaxistaRol,
                            esTaxista: esTaxistaRol,
                            origen: oo,
                            destino: dd,
                            origenNombre: origen.isEmpty ? null : origen,
                            destinoNombre: destino.isEmpty ? null : destino,
                            mostrarOrigen: oo != null,
                            mostrarDestino: dd != null,
                            mostrarTaxista: false,
                            polylinePreviewPoints: poly,
                            estiloCalleAnchaBlanca: mapaEstiloCalleBlanca,
                          )
                        : StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                            stream: FirebaseFirestore.instance
                                .collection('usuarios')
                                .doc(uidTaxista)
                                .snapshots(),
                            builder: (context, txSnap) {
                              final Map<String, dynamic> txData =
                                  txSnap.data?.data() ??
                                      const <String, dynamic>{};
                              final LatLng? txPos =
                                  _taxistaLatLngDesdeUsuario(txData);
                              List<LatLng>? trackPreview;
                              if (txPos != null && oo != null && estado == 'acordada') {
                                trackPreview = <LatLng>[txPos, oo];
                              } else if (txPos != null &&
                                  dd != null &&
                                  estado == 'en_curso') {
                                trackPreview = <LatLng>[txPos, dd];
                              }
                              bool estiloRutaCortaBlanca = false;
                              if (trackPreview != null &&
                                  trackPreview.length >= 2) {
                                final double kmTramo = _distKm(
                                  trackPreview.first,
                                  trackPreview.last,
                                );
                                estiloRutaCortaBlanca =
                                    mapaEstiloCalleBlanca && kmTramo <= 40;
                              }
                              return MapaTiempoReal(
                                esCliente: !esTaxistaRol,
                                esTaxista: esTaxistaRol,
                                origen: oo,
                                destino: dd,
                                origenNombre: origen.isEmpty ? null : origen,
                                destinoNombre: destino.isEmpty ? null : destino,
                                mostrarOrigen: oo != null,
                                mostrarDestino: dd != null,
                                mostrarTaxista: txPos != null,
                                ubicacionTaxista: txPos,
                                polylinePreviewPoints: trackPreview,
                                estiloCalleAnchaBlanca: estiloRutaCortaBlanca,
                              );
                            },
                          ),
                  ),
                  Expanded(
                    flex: flexPanel,
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: c.surface.withValues(alpha: 0.98),
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(22)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black
                                .withValues(alpha: c.isDark ? 0.35 : 0.08),
                            blurRadius: 18,
                            offset: const Offset(0, -4),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(22)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Container(
                              height: 4,
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: <Color>[
                                    BolaPuebloTheme.accent,
                                    BolaPuebloTheme.accentSecondary,
                                  ],
                                ),
                              ),
                            ),
                            Expanded(
                              child: ListView(
                                physics: const ClampingScrollPhysics(),
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                padding:
                                    const EdgeInsets.fromLTRB(18, 12, 18, 8),
                                children: [
                                  _BolaEnVivoHeroBanner(
                                    estado: estado,
                                    esCliente: soyClienteAsignado,
                                    esTaxista: soyTaxistaAsignado,
                                    origen: origen,
                                    pickupConfirmado: pickupConfirmadoTaxista,
                                    fg: fg,
                                    fgMuted: fgMuted,
                                  ),
                                  const SizedBox(height: 8),
                                  _BolaViajeRutaResumen(
                                    origen: origen,
                                    destino: destino,
                                    fg: fg,
                                    fgMuted: fgMuted,
                                  ),
                                  if ((estado == 'acordada' ||
                                          estado == 'en_curso') &&
                                      partActivo) ...[
                                    const SizedBox(height: 12),
                                    BolaViajeOperativoResumenCard(
                                      esTaxistaEnSesion: soyTaxistaAsignado,
                                      uidOtroParticipante: soyTaxistaAsignado
                                          ? BolaPuebloRepo.uidClienteEfectivo(
                                              data,
                                            )
                                          : uidTaxista,
                                      nombreOtroFallback: soyTaxistaAsignado
                                          ? (tipo.trim() == 'pedido'
                                              ? owner
                                              : (data['clienteNombre'] ??
                                                      owner)
                                                  .toString())
                                          : (data['nombreTaxista'] ??
                                                  data['taxistaNombre'] ??
                                                  '')
                                              .toString(),
                                      metodoPago: metodoPago,
                                      montoRd: montoAcordadoRd > 0
                                          ? montoAcordadoRd
                                          : monto,
                                      viajeEspejoId: viajeEspejoId,
                                    ),
                                  ],
                                  if (soyClienteAsignado &&
                                      (estado == 'acordada' ||
                                          estado == 'en_curso')) ...[
                                    const SizedBox(height: 12),
                                    BolaClientePinEscudoBar(
                                      codigoBola: codigoBola,
                                      codigoVerificado: codigoVerificado,
                                      viajeEspejoId: viajeEspejoId,
                                      compact: estado == 'en_curso',
                                    ),
                                  ],
                                  if (estado == 'acordada' &&
                                      !pickupConfirmadoTaxista &&
                                      !codigoVerificado &&
                                      partActivo) ...[
                                    const SizedBox(height: 12),
                                    BolaCancelarAcuerdoButton(
                                      bolaId: bolaId,
                                      uid: user.uid,
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        'Solo antes de subir al vehículo. '
                                        'Después no se puede cancelar desde la app.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: fgMuted.withValues(alpha: 0.9),
                                          fontSize: 11.5,
                                          height: 1.3,
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (soyClienteAsignado &&
                                      uidTaxista.isNotEmpty &&
                                      (estado == 'acordada' ||
                                          estado == 'en_curso')) ...[
                                    const SizedBox(height: 10),
                                    StreamBuilder<
                                        DocumentSnapshot<
                                            Map<String, dynamic>>>(
                                      stream: FirebaseFirestore.instance
                                          .collection('usuarios')
                                          .doc(uidTaxista)
                                          .snapshots(),
                                      builder: (context, txSnap) {
                                        final txData = txSnap.data?.data() ??
                                            const <String, dynamic>{};
                                        final txPos =
                                            _taxistaLatLngDesdeUsuario(txData);
                                        final enVivo = txPos != null;
                                        final LatLng? target = estado == 'acordada'
                                            ? oo
                                            : (estado == 'en_curso' ? dd : null);
                                        final double? km = (enVivo && target != null)
                                            ? _distKm(txPos, target)
                                            : null;
                                        final int? minAprox = (km != null)
                                            ? math.max(1, (km / 0.42).round())
                                            : null;
                                        final Color etaColor = km == null
                                            ? fgMuted
                                            : (km <= 1.0
                                                ? const Color(0xFF2E7D32)
                                                : (km <= 3.0
                                                    ? const Color(0xFFF9A825)
                                                    : const Color(0xFFC62828)));
                                        return Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 12, vertical: 10),
                                          decoration: BoxDecoration(
                                            color:
                                                fgMuted.withValues(alpha: 0.07),
                                            borderRadius: BorderRadius.circular(
                                                BolaPuebloUi.radiusSmall),
                                            border: Border.all(
                                              color: c.outlineSoft
                                                  .withValues(alpha: 0.4),
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                enVivo
                                                    ? Icons.radio_button_checked
                                                    : Icons.history_toggle_off,
                                                color: enVivo
                                                    ? BolaPuebloTheme.accent
                                                    : fgMuted,
                                                size: 16,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  enVivo
                                                      ? (estado == 'acordada'
                                                          ? 'Taxi en camino (seguimiento en tiempo real)'
                                                          : 'Taxi en ruta al destino (tiempo real)')
                                                      : 'Esperando señal del taxi en tiempo real…',
                                                  style: TextStyle(
                                                    color: fgMuted,
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                              if (km != null) ...[
                                                const SizedBox(width: 8),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                          horizontal: 8,
                                                          vertical: 4),
                                                  decoration: BoxDecoration(
                                                    color: etaColor.withValues(
                                                        alpha: 0.14),
                                                    borderRadius:
                                                        BorderRadius.circular(999),
                                                  ),
                                                  child: Text(
                                                    '${km.toStringAsFixed(1)} km · $minAprox min',
                                                    style: TextStyle(
                                                      color: etaColor,
                                                      fontSize: 11.5,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                  if (estado == 'acordada' ||
                                      estado == 'en_curso')
                                    Theme(
                                      data: Theme.of(context).copyWith(
                                          dividerColor: Colors.transparent),
                                      child: ExpansionTile(
                                        tilePadding: EdgeInsets.zero,
                                        initiallyExpanded: false,
                                        title: Text(
                                          'Cambiar método de pago',
                                          style: TextStyle(
                                            color: fg,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        subtitle: Text(
                                          '${MetodoPagoViaje.etiquetaDocumento(metodoPago)} · '
                                          'RD\$${(montoAcordadoRd > 0 ? montoAcordadoRd : monto).toStringAsFixed(0)}',
                                          style: TextStyle(
                                            color: fgMuted,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        children: [
                                          Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Podés cambiar el método hasta que termine el viaje.',
                                            style: TextStyle(
                                              color: fgMuted,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              height: 1.3,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          if (soyTaxistaAsignado)
                                            Text(
                                              'Total RD\$${(montoAcordadoRd > 0 ? montoAcordadoRd : monto).toStringAsFixed(2)} · '
                                              'Tu neto RD\$${netoChofer.toStringAsFixed(2)} · Comisión RAI RD\$${comisionRd.toStringAsFixed(2)}',
                                              style: TextStyle(
                                                color: fg,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                height: 1.35,
                                              ),
                                            )
                                          else
                                            Text(
                                              'Monto a pagar RD\$${(montoAcordadoRd > 0 ? montoAcordadoRd : monto).toStringAsFixed(2)}',
                                              style: TextStyle(
                                                color: fg,
                                                fontSize: 15,
                                                fontWeight: FontWeight.w800,
                                                height: 1.25,
                                              ),
                                            ),
                                          const SizedBox(height: 8),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 8,
                                            children: [
                                              ChoiceChip(
                                                label:
                                                    const Text('Efectivo'),
                                                selected:
                                                    MetodoPagoViaje.esEfectivo(
                                                        metodoPago),
                                                onSelected: (_) async {
                                                  try {
                                                    await BolaPuebloRepo
                                                        .actualizarMetodoPagoBola(
                                                      bolaId: bolaId,
                                                      uidActor: user.uid,
                                                      metodoPago: 'efectivo',
                                                    );
                                                  } catch (e) {
                                                    if (!context.mounted) return;
                                                    ScaffoldMessenger.of(context)
                                                        .showSnackBar(
                                                      BolaPuebloTheme.snack(
                                                          context, '$e',
                                                          error: true),
                                                    );
                                                  }
                                                },
                                              ),
                                              ChoiceChip(
                                                label: const Text(
                                                    'Transferencia'),
                                                selected:
                                                    MetodoPagoViaje
                                                        .esTransferencia(
                                                            metodoPago),
                                                onSelected: (_) async {
                                                  try {
                                                    await BolaPuebloRepo
                                                        .actualizarMetodoPagoBola(
                                                      bolaId: bolaId,
                                                      uidActor: user.uid,
                                                      metodoPago:
                                                          'transferencia',
                                                    );
                                                  } catch (e) {
                                                    if (!context.mounted) return;
                                                    ScaffoldMessenger.of(context)
                                                        .showSnackBar(
                                                      BolaPuebloTheme.snack(
                                                          context, '$e',
                                                          error: true),
                                                    );
                                                  }
                                                },
                                              ),
                                              if (PagoTarjetaClienteGate
                                                  .mostrarOpcionTarjeta)
                                                ChoiceChip(
                                                  label:
                                                      const Text('Tarjeta'),
                                                  selected:
                                                      MetodoPagoViaje.esTarjeta(
                                                          metodoPago),
                                                  onSelected: (_) async {
                                                    if (!PagoTarjetaClienteGate
                                                        .cobroHabilitado) {
                                                      await PagoTarjetaClienteGate
                                                          .avisarEnDesarrollo(
                                                              context);
                                                      return;
                                                    }
                                                    try {
                                                      await BolaPuebloRepo
                                                          .actualizarMetodoPagoBola(
                                                        bolaId: bolaId,
                                                        uidActor: user.uid,
                                                        metodoPago: 'tarjeta',
                                                      );
                                                    } catch (e) {
                                                      if (!context.mounted) {
                                                        return;
                                                      }
                                                      ScaffoldMessenger.of(
                                                              context)
                                                          .showSnackBar(
                                                        BolaPuebloTheme.snack(
                                                          context,
                                                          '$e',
                                                          error: true,
                                                        ),
                                                      );
                                                    }
                                                  },
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 12),
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.all(10),
                                            decoration: BoxDecoration(
                                              color: fgMuted.withValues(
                                                  alpha: 0.06),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                color: c.outlineSoft
                                                    .withValues(alpha: 0.35),
                                              ),
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  MetodoPagoViaje.esTarjeta(
                                                          metodoPago)
                                                      ? 'Pago con tarjeta (AZUL)'
                                                      : MetodoPagoViaje
                                                              .esTransferencia(
                                                                  metodoPago)
                                                          ? 'Transferencia al conductor'
                                                          : 'Pago en efectivo',
                                                  style: TextStyle(
                                                    color: fg,
                                                    fontSize: 13,
                                                    fontWeight:
                                                        FontWeight.w800,
                                                  ),
                                                ),
                                                const SizedBox(height: 6),
                                                Text(
                                                  MetodoPagoViaje.esTarjeta(
                                                          metodoPago)
                                                      ? 'Cuando subas al vehículo y verifiques el código, '
                                                          'podés pagar con tarjeta desde la app (AZUL). '
                                                          'También podés cambiar a efectivo antes de pagar.'
                                                      : MetodoPagoViaje
                                                              .esTransferencia(
                                                                  metodoPago)
                                                          ? 'Al cerrar el viaje, enviás el dinero '
                                                              'del acuerdo a la cuenta que el conductor tiene '
                                                              'registrada en RAI (abajo). La comisión RAI se '
                                                              'descuenta del lado del conductor según las reglas de la app.'
                                                          : 'Al llegar al destino, pagás en efectivo '
                                                              'al conductor el monto acordado '
                                                              '(RD\$${(montoAcordadoRd > 0 ? montoAcordadoRd : monto).toStringAsFixed(2)}). '
                                                              'La comisión RAI la gestiona el conductor con su saldo/prepago.',
                                                  style: TextStyle(
                                                    color: fgMuted,
                                                    fontSize: 12,
                                                    height: 1.35,
                                                    fontWeight:
                                                        FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (MetodoPagoViaje.esTransferencia(
                                                  metodoPago) &&
                                              soyTaxistaAsignado) ...[
                                            const SizedBox(height: 10),
                                            Builder(
                                              builder: (ctx) {
                                                final banco =
                                                    (ud['banco'] ?? '')
                                                        .toString()
                                                        .trim();
                                                final cuenta =
                                                    (ud['numeroCuenta'] ?? '')
                                                        .toString()
                                                        .trim();
                                                final titular =
                                                    (ud['titularCuenta'] ??
                                                            ud['titular'] ??
                                                            '')
                                                        .toString()
                                                        .trim();
                                                final ok =
                                                    _cuentaBancariaCompleta(
                                                  banco,
                                                  cuenta,
                                                  titular,
                                                );
                                                return Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      ok
                                                          ? 'Tu cuenta registrada en RAI (la ve el pasajero)'
                                                          : 'Completá tu cuenta en Perfil → datos bancarios',
                                                      style: TextStyle(
                                                        color: ok
                                                            ? fgMuted
                                                            : Colors
                                                                .amber.shade800,
                                                        fontSize: 12,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                    if (ok) ...[
                                                      _filaCopiar(
                                                        context: ctx,
                                                        etiqueta: 'Banco',
                                                        valor: banco,
                                                        fg: fg,
                                                        fgMuted: fgMuted,
                                                      ),
                                                      _filaCopiar(
                                                        context: ctx,
                                                        etiqueta: 'Titular',
                                                        valor: titular,
                                                        fg: fg,
                                                        fgMuted: fgMuted,
                                                      ),
                                                      _filaCopiar(
                                                        context: ctx,
                                                        etiqueta:
                                                            'Número de cuenta',
                                                        valor: cuenta,
                                                        fg: fg,
                                                        fgMuted: fgMuted,
                                                      ),
                                                    ],
                                                  ],
                                                );
                                              },
                                            ),
                                          ],
                                          if (MetodoPagoViaje.esTransferencia(
                                                  metodoPago) &&
                                              soyClienteAsignado &&
                                              uidTaxista.isNotEmpty)
                                            StreamBuilder<
                                                DocumentSnapshot<
                                                    Map<String, dynamic>>>(
                                              stream: FirebaseFirestore
                                                  .instance
                                                  .collection('usuarios')
                                                  .doc(uidTaxista)
                                                  .snapshots(),
                                              builder: (ctx, txSnap) {
                                                final td = txSnap.data
                                                        ?.data() ??
                                                    const <String,
                                                        dynamic>{};
                                                final banco =
                                                    (td['banco'] ?? '')
                                                        .toString()
                                                        .trim();
                                                final cuenta =
                                                    (td['numeroCuenta'] ?? '')
                                                        .toString()
                                                        .trim();
                                                final titular =
                                                    (td['titularCuenta'] ??
                                                            td['titular'] ??
                                                            '')
                                                        .toString()
                                                        .trim();
                                                final ok =
                                                    _cuentaBancariaCompleta(
                                                  banco,
                                                  cuenta,
                                                  titular,
                                                );
                                                return Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          top: 10),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        'Cuenta del conductor en RAI',
                                                        style: TextStyle(
                                                          color: fg,
                                                          fontSize: 13,
                                                          fontWeight:
                                                              FontWeight
                                                                  .w800,
                                                        ),
                                                      ),
                                                      const SizedBox(
                                                          height: 6),
                                                      if (!ok)
                                                        Text(
                                                          'El conductor aún no tiene completa la cuenta en el perfil. '
                                                          'Coordiná por chat o WhatsApp y pedile que cargue banco, '
                                                          'titular y número en la app.',
                                                          style: TextStyle(
                                                            color: Colors
                                                                .amber
                                                                .shade800,
                                                            fontSize: 12,
                                                            height: 1.35,
                                                            fontWeight:
                                                                FontWeight
                                                                    .w600,
                                                          ),
                                                        )
                                                      else ...[
                                                        _filaCopiar(
                                                          context: ctx,
                                                          etiqueta: 'Banco',
                                                          valor: banco,
                                                          fg: fg,
                                                          fgMuted: fgMuted,
                                                        ),
                                                        _filaCopiar(
                                                          context: ctx,
                                                          etiqueta: 'Titular',
                                                          valor: titular,
                                                          fg: fg,
                                                          fgMuted: fgMuted,
                                                        ),
                                                        _filaCopiar(
                                                          context: ctx,
                                                          etiqueta:
                                                              'Número de cuenta',
                                                          valor: cuenta,
                                                          fg: fg,
                                                          fgMuted: fgMuted,
                                                        ),
                                                      ],
                                                    ],
                                                  ),
                                                );
                                              },
                                            ),
                                          if (MetodoPagoViaje.esTarjeta(metodoPago) &&
                                              viajeEspejoId.isNotEmpty &&
                                              FinanceConfigService
                                                  .pagosConTarjetaAzulHabilitados)
                                            StreamBuilder<
                                                DocumentSnapshot<
                                                    Map<String, dynamic>>>(
                                              stream: FirebaseFirestore.instance
                                                  .collection('viajes')
                                                  .doc(viajeEspejoId)
                                                  .snapshots(),
                                              builder: (ctx, viajeSnap) {
                                                final vd = viajeSnap.data?.data() ??
                                                    const <String, dynamic>{};
                                                final double montoTarjeta =
                                                    montoAcordadoRd > 0
                                                        ? montoAcordadoRd
                                                        : monto;
                                                if (soyTaxistaAsignado) {
                                                  return Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                            top: 10),
                                                    child:
                                                        TarjetaPagoEstadoTaxistaBanner(
                                                      viajeId: viajeEspejoId,
                                                      metodoPagoFallback:
                                                          metodoPago,
                                                      ocultarSiCorporativo:
                                                          false,
                                                    ),
                                                  );
                                                }
                                                if (!soyClienteAsignado) {
                                                  return const SizedBox.shrink();
                                                }
                                                final bool mostrarPanel =
                                                    codigoVerificado ||
                                                        estado == 'en_curso' ||
                                                        pickupConfirmadoTaxista;
                                                if (!mostrarPanel) {
                                                  return Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                            top: 10),
                                                    child: Text(
                                                      'Pago con tarjeta: cuando subas al vehículo '
                                                      'y verifiques el código, aparecerá el botón de pago AZUL.',
                                                      style: TextStyle(
                                                        color: fgMuted,
                                                        fontSize: 12,
                                                        height: 1.35,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  );
                                                }
                                                if (MetodoPagoViaje
                                                    .tarjetaPagadoVerificado(
                                                        vd)) {
                                                  return Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                            top: 10),
                                                    child: Text(
                                                      'Pago con tarjeta confirmado.',
                                                      style: TextStyle(
                                                        color: Colors
                                                            .green.shade700,
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                      ),
                                                    ),
                                                  );
                                                }
                                                return Padding(
                                                  padding: const EdgeInsets.only(
                                                      top: 10),
                                                  child: RaiPagoTarjetaPanel(
                                                    viajeId: viajeEspejoId,
                                                    viajeData: vd,
                                                    montoRd: montoTarjeta,
                                                    fondoOscuro: true,
                                                    modoViajeEnCurso: true,
                                                  ),
                                                );
                                              },
                                            ),
                                          if (metodoPagoAt != null) ...[
                                            const SizedBox(height: 8),
                                            Text(
                                              'Último cambio: ${_fmtHoraFecha(metodoPagoAt)}'
                                              '${metodoPagoBy.isNotEmpty ? ' · ${_actorPago(metodoPagoBy, uidTaxista, uidCliente)}' : ''}',
                                              style: TextStyle(
                                                color: fgMuted.withValues(
                                                    alpha: 0.9),
                                                fontSize: 11.5,
                                              ),
                                            ),
                                          ],
                                        ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (soyClienteAsignado && estado == 'acordada')
                                    Theme(
                                      data: Theme.of(context).copyWith(
                                          dividerColor: Colors.transparent),
                                      child: ExpansionTile(
                                        tilePadding: EdgeInsets.zero,
                                        initiallyExpanded: false,
                                        title: Text(
                                          'Conductor y cancelación',
                                          style: TextStyle(
                                            color: fg,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        children: [
                                          BolaClienteAcordadaCapas(
                                            bolaId: bolaId,
                                            uidConductor: uidTaxista,
                                            codigoBola: codigoBola,
                                            codigoGeneradoEn: codigoGeneradoEn,
                                            codigoVerificado: codigoVerificado,
                                            pickupConfirmadoTaxista:
                                                pickupConfirmadoTaxista,
                                            user: user,
                                            fg: fg,
                                            fgMuted: fgMuted,
                                            esClienteVaHaciaConductor:
                                                tipo == 'oferta',
                                          ),
                                        ],
                                      ),
                                    ),
                                  Theme(
                                    data: Theme.of(context).copyWith(
                                        dividerColor: Colors.transparent),
                                    child: ExpansionTile(
                                      tilePadding: EdgeInsets.zero,
                                      initiallyExpanded: false,
                                      title: Text(
                                        'Detalles del viaje',
                                        style: TextStyle(
                                            color: fg,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800),
                                      ),
                                      subtitle: Text(
                                        '$owner · $fecha',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            color: fgMuted, fontSize: 12),
                                      ),
                                      children: [
                                        BolaPuebloUi.metaRow(
                                          context,
                                          icon: Icons.people_outline_rounded,
                                          text: pasajeros == 1
                                              ? '1 pasajero'
                                              : '$pasajeros pasajeros',
                                        ),
                                        BolaPuebloUi.metaRow(context,
                                            icon: Icons.schedule_rounded,
                                            text: 'Salida: $fecha'),
                                        if (distanciaKm > 0)
                                          BolaPuebloUi.metaRow(
                                            context,
                                            icon: Icons.straighten_rounded,
                                            text:
                                                'Distancia estimada: ${distanciaKm.toStringAsFixed(1)} km',
                                          ),
                                        if (nota.trim().isNotEmpty) ...[
                                          const SizedBox(height: 8),
                                          BolaPuebloUi.sectionLabel(
                                              context, 'Nota'),
                                          Text(nota,
                                              style: TextStyle(
                                                  color: fgMuted,
                                                  fontSize: 13,
                                                  height: 1.4)),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            _BolaViajeOperativoDock(
                              colors: c,
                              estado: estado,
                              partActivo: partActivo,
                              esTaxistaRol: esTaxistaRol,
                              soyTaxistaAsignado: soyTaxistaAsignado,
                              soyClienteAsignado: soyClienteAsignado,
                              bolaId: bolaId,
                              user: user,
                              origen: origen,
                              destino: destino,
                              tipo: tipo,
                              uidTaxista: uidTaxista,
                              uidCliente: uidCliente,
                              viajeEspejoId: viajeEspejoId,
                              pickupConfirmadoTaxista: pickupConfirmadoTaxista,
                              codigoBola: codigoBola,
                              codigoVerificado: codigoVerificado,
                              oLa: oLa,
                              oLo: oLo,
                              dLa: dLa,
                              dLo: dLo,
                              confTax: confTax,
                              confCli: confCli,
                              bottomPad: bottomPad,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              ),
            ),
            );
          },
        );
      },
    );
  }
}

/// Tras acordar tarifa: abre automáticamente la pantalla estándar de viaje en curso.
class _BolaEspejoPoolAutoNavListener extends StatefulWidget {
  const _BolaEspejoPoolAutoNavListener({
    required this.bolaId,
    required this.viajeEspejoId,
    required this.esClienteAsignado,
    required this.esTaxistaAsignado,
    required this.child,
  });

  final String bolaId;
  final String viajeEspejoId;
  final bool esClienteAsignado;
  final bool esTaxistaAsignado;
  final Widget child;

  @override
  State<_BolaEspejoPoolAutoNavListener> createState() =>
      _BolaEspejoPoolAutoNavListenerState();
}

class _BolaEspejoPoolAutoNavListenerState
    extends State<_BolaEspejoPoolAutoNavListener> {
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _espejoSub;
  String? _escuchandoViajeId;
  bool _navegacionMapaPoolEnCurso = false;

  @override
  void initState() {
    super.initState();
    _sincronizarListenerEspejo();
  }

  @override
  void didUpdateWidget(covariant _BolaEspejoPoolAutoNavListener oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viajeEspejoId != widget.viajeEspejoId ||
        oldWidget.esClienteAsignado != widget.esClienteAsignado ||
        oldWidget.esTaxistaAsignado != widget.esTaxistaAsignado ||
        oldWidget.bolaId != widget.bolaId) {
      _sincronizarListenerEspejo();
    }
  }

  void _sincronizarListenerEspejo() {
    final String vid = widget.viajeEspejoId.trim();
    final bool participante =
        widget.esClienteAsignado || widget.esTaxistaAsignado;
    if (!participante || vid.isEmpty || _navegacionMapaPoolEnCurso) {
      _espejoSub?.cancel();
      _espejoSub = null;
      _escuchandoViajeId = null;
      return;
    }
    if (_escuchandoViajeId == vid && _espejoSub != null) return;
    _espejoSub?.cancel();
    _escuchandoViajeId = vid;
    _espejoSub = FirebaseFirestore.instance
        .collection('viajes')
        .doc(vid)
        .snapshots()
        .listen(_onEspejoPoolSnap, onError: (_) {});
  }

  void _onEspejoPoolSnap(DocumentSnapshot<Map<String, dynamic>> snap) {
    if (_navegacionMapaPoolEnCurso || !mounted) return;
    if (!widget.esClienteAsignado && !widget.esTaxistaAsignado) return;
    if (!snap.exists) return;
    final Map<String, dynamic> vd = snap.data() ?? <String, dynamic>{};
    if (ViajePoolTaxistaGate.debeUsarFlujoBolaPuebloEnLugarDeViajeEnCurso(vd)) {
      return;
    }
    _navegacionMapaPoolEnCurso = true;
    _espejoSub?.cancel();
    _espejoSub = null;
    _escuchandoViajeId = null;
    final NavigatorState? preNav =
        NavigationService.navigatorKey.currentState;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        _navegacionMapaPoolEnCurso = false;
        return;
      }
      unawaited(() async {
        try {
          // Mientras la bola siga en recogida, quedarse en pantalla Bola en vivo.
          final DocumentSnapshot<Map<String, dynamic>> bolaSnap =
              await FirebaseFirestore.instance
                  .collection('bolas_pueblo')
                  .doc(widget.bolaId)
                  .get();
          final Map<String, dynamic> bd =
              bolaSnap.data() ?? <String, dynamic>{};
          await BolaEntradaViajeCoordinator.navegarPorBolaId(
            bolaId: widget.bolaId,
            preNav: preNav,
            bolaDocHint: bd,
            viajeDocHint: vd,
          );
        } finally {
          if (mounted) _navegacionMapaPoolEnCurso = false;
        }
      }());
    });
  }

  @override
  void dispose() {
    _espejoSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

enum BolaViajeTerminal { finalizada, cancelada }

/// Tras cerrar la bola: factura (si finalizada) y salida coherente al shell.
class BolaViajeTerminalPage extends StatefulWidget {
  const BolaViajeTerminalPage({
    super.key,
    required this.bolaId,
    required this.uid,
    required this.uidTaxista,
    required this.terminal,
    this.mensajeCancelacion,
  });

  final String bolaId;
  final String uid;
  final String uidTaxista;
  final BolaViajeTerminal terminal;
  final String? mensajeCancelacion;

  @override
  State<BolaViajeTerminalPage> createState() => _BolaViajeTerminalPageState();
}

class _BolaViajeTerminalPageState extends State<BolaViajeTerminalPage> {
  bool _autoComprobanteOfrecido = false;

  @override
  void initState() {
    super.initState();
    if (widget.terminal == BolaViajeTerminal.cancelada) {
      BolaNavCoordinationGuard.markCancelHandled(widget.bolaId);
    }
    if (widget.terminal == BolaViajeTerminal.finalizada) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_abrirComprobante(automatico: true));
      });
    }
  }

  String get _role =>
      widget.uid.trim() == widget.uidTaxista.trim() ? 'taxista' : 'cliente';

  /// [automatico]: una sola vez al llegar (evita choque con el listener).
  /// Manual («Ver comprobante»): siempre abre la factura.
  Future<void> _abrirComprobante({required bool automatico}) async {
    if (!mounted) return;

    if (automatico) {
      if (_autoComprobanteOfrecido) return;
      if (BolaPostFacturaReopenGuard.shouldSuppressListenerPush(
        widget.bolaId,
        role: _role,
      )) {
        return;
      }
      _autoComprobanteOfrecido = true;
      BolaPostFacturaReopenGuard.markOpened(widget.bolaId, role: _role);
    }

    try {
      await FacturaBolaPueblo.mostrar(
        context,
        bolaId: widget.bolaId,
        role: _role,
      );
      await BolaPostFacturaReopenGuard.markCompleted(
        bolaId: widget.bolaId,
        role: _role,
        uid: widget.uid,
      );
    } catch (_) {
      if (automatico && mounted) {
        _autoComprobanteOfrecido = false;
      }
    }
  }

  Future<void> _salir() async {
    if (!mounted) return;
    await NavigationService.salirModoViajeBola(
      context,
      esTaxista: _role == 'taxista',
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = BolaPuebloColors.of(context);
    final bool finalizada =
        widget.terminal == BolaViajeTerminal.finalizada;

    return Scaffold(
      backgroundColor: c.bgDeep,
      appBar: AppBar(
        backgroundColor: c.appBarScrim,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Salir',
          onPressed: () => unawaited(_salir()),
        ),
        title: Text(etiquetaBolaAhorroUi),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                finalizada ? Icons.check_circle_outline_rounded : Icons.cancel_outlined,
                size: 56,
                color: finalizada
                    ? BolaPuebloTheme.accent
                    : Colors.red.shade300,
              ),
              const SizedBox(height: 20),
              Text(
                finalizada
                    ? 'Viaje finalizado'
                    : 'Este acuerdo fue cancelado',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: c.onSurface,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                finalizada
                    ? (_role == 'taxista'
                        ? 'La bola quedó cerrada. Revisá tu comprobante y volvé a recibir viajes.'
                        : 'La bola quedó cerrada. Podés ver tu comprobante abajo.')
                    : (widget.mensajeCancelacion ??
                        'Este acuerdo fue cancelado. Ya no hay traslado activo.'),
                textAlign: TextAlign.center,
                style: TextStyle(color: c.onMuted, height: 1.45),
              ),
              const SizedBox(height: 28),
              if (finalizada) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: BolaPuebloUi.filledPrimary,
                    onPressed: () =>
                        unawaited(_abrirComprobante(automatico: false)),
                    icon: const Icon(Icons.receipt_long_rounded),
                    label: const Text('Ver comprobante'),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: BolaPuebloUi.outlineAccent(context),
                  onPressed: () => unawaited(_salir()),
                  icon: const Icon(Icons.home_rounded),
                  label: Text(
                    _role == 'taxista'
                        ? 'Volver a Mi trabajo'
                        : 'Volver al inicio',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BolaViajeRutaResumen extends StatelessWidget {
  const _BolaViajeRutaResumen({
    required this.origen,
    required this.destino,
    required this.fg,
    required this.fgMuted,
  });

  final String origen;
  final String destino;
  final Color fg;
  final Color fgMuted;

  @override
  Widget build(BuildContext context) {
    final String o = origen.trim();
    final String d = destino.trim();
    if (o.isEmpty && d.isEmpty) return const SizedBox.shrink();
    return Text(
      o.isEmpty ? d : (d.isEmpty ? o : '$o → $d'),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: fg,
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
        height: 1.3,
      ),
    );
  }
}

/// Botones de navegación / pasos: siempre visibles abajo del panel.
class _BolaViajeOperativoDock extends StatelessWidget {
  const _BolaViajeOperativoDock({
    required this.colors,
    required this.estado,
    required this.partActivo,
    required this.esTaxistaRol,
    required this.soyTaxistaAsignado,
    required this.soyClienteAsignado,
    required this.bolaId,
    required this.user,
    required this.origen,
    required this.destino,
    required this.tipo,
    required this.uidTaxista,
    required this.uidCliente,
    required this.viajeEspejoId,
    required this.pickupConfirmadoTaxista,
    required this.codigoBola,
    required this.codigoVerificado,
    required this.oLa,
    required this.oLo,
    required this.dLa,
    required this.dLo,
    required this.confTax,
    required this.confCli,
    required this.bottomPad,
  });

  final BolaPuebloColors colors;
  final String estado;
  final bool partActivo;
  final bool esTaxistaRol;
  final bool soyTaxistaAsignado;
  final bool soyClienteAsignado;
  final String bolaId;
  final User user;
  final String origen;
  final String destino;
  final String tipo;
  final String uidTaxista;
  final String uidCliente;
  final String viajeEspejoId;
  final bool pickupConfirmadoTaxista;
  final String codigoBola;
  final bool codigoVerificado;
  final double? oLa;
  final double? oLo;
  final double? dLa;
  final double? dLo;
  final bool confTax;
  final bool confCli;
  final double bottomPad;

  @override
  Widget build(BuildContext context) {
    final bool mostrarOperativo = estado == 'acordada' || estado == 'en_curso';
    if (!mostrarOperativo) {
      return Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPad),
        child: BolaBoardVolverInicioButton(
          esTaxista: esTaxistaRol,
          compact: true,
          faseViaje: estado,
          bolaId: bolaId,
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.99),
        border: Border(
          top: BorderSide(
            color: colors.outlineSoft.withValues(alpha: 0.55),
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: colors.isDark ? 0.35 : 0.1),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Builder(
          builder: (context) {
            final double insetKb = MediaQuery.viewInsetsOf(context).bottom;
            final Widget acciones = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              if (estado == 'en_curso' && partActivo)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: BolaPuebloDialogs.bannerSinCancelacionEnCurso(context),
                ),
              if (soyTaxistaAsignado && estado == 'acordada')
                BolaTaxistaAcordadaFlow(
                  docId: bolaId,
                  user: user,
                  origen: origen,
                  destino: destino,
                  pickupConfirmadoServidor: pickupConfirmadoTaxista,
                  uidPasajero: uidCliente,
                  tipoPublicacion: tipo,
                  origenLat: oLa,
                  origenLon: oLo,
                  destinoLat: dLa,
                  destinoLon: dLo,
                  embedEnDock: true,
                ),
              if (soyClienteAsignado && estado == 'acordada') ...[
                BolaPuebloClienteMapsAcordada(
                  origen: origen,
                  tipo: tipo,
                  origenLat: oLa,
                  origenLon: oLo,
                ),
                const SizedBox(height: 8),
              ],
              if (estado == 'acordada' &&
                  !pickupConfirmadoTaxista &&
                  !codigoVerificado &&
                  partActivo &&
                  soyTaxistaAsignado) ...[
                BolaCancelarAcuerdoButton(
                  bolaId: bolaId,
                  uid: user.uid,
                  compact: true,
                ),
                const SizedBox(height: 8),
              ],
              if (estado == 'en_curso' && partActivo)
                BolaEnCursoDestinoAcciones(
                  bolaId: bolaId,
                  viajeEspejoId: viajeEspejoId,
                  soyTaxistaAsignado: soyTaxistaAsignado,
                  soyClienteAsignado: soyClienteAsignado,
                  user: user,
                  uidTaxista: uidTaxista,
                  uidCliente: uidCliente,
                  destino: destino,
                  origen: origen,
                  destinoLat: dLa,
                  destinoLon: dLo,
                  origenLat: oLa,
                  origenLon: oLo,
                  confTax: confTax,
                  confCli: confCli,
                  codigoVerificado: codigoVerificado,
                ),
              if ((soyTaxistaAsignado && estado == 'acordada') ||
                  (soyClienteAsignado && estado == 'acordada') ||
                  estado == 'en_curso')
                const SizedBox(height: 8),
              if (insetKb <= 0)
                BolaBoardVolverInicioButton(
                  esTaxista: esTaxistaRol,
                  compact: true,
                  faseViaje: estado,
                  bolaId: bolaId,
                ),
              ],
            );
            return Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                10,
                16,
                bottomPad.clamp(8, 24) + insetKb,
              ),
              child: insetKb > 0 && soyTaxistaAsignado && estado == 'acordada'
                  ? SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      child: acciones,
                    )
                  : acciones,
            );
          },
        ),
      ),
    );
  }
}

/// Pantalla puente: redirige al tablero (negociación abierta, no viaje operativo).
/// Franja superior de estado en vivo (recogida / en curso).
class _BolaEnVivoHeroBanner extends StatelessWidget {
  const _BolaEnVivoHeroBanner({
    required this.estado,
    required this.esCliente,
    required this.esTaxista,
    required this.origen,
    required this.pickupConfirmado,
    required this.fg,
    required this.fgMuted,
  });

  final String estado;
  final bool esCliente;
  final bool esTaxista;
  final String origen;
  final bool pickupConfirmado;
  final Color fg;
  final Color fgMuted;

  @override
  Widget build(BuildContext context) {
    if (estado != 'acordada' && estado != 'en_curso') {
      return const SizedBox.shrink();
    }
    final String titulo;
    final String subtitulo;
    final IconData icono;
    final Color accent;
    if (estado == 'en_curso') {
      titulo = 'Viaje en curso';
      subtitulo = 'Seguí la ruta al destino en tiempo real.';
      icono = Icons.route_rounded;
      accent = BolaPuebloTheme.accentSecondary;
    } else if (esCliente) {
      titulo = pickupConfirmado
          ? 'El conductor está cerca'
          : 'Tu conductor va por vos';
      subtitulo = pickupConfirmado
          ? 'Preparate para subir. Mostrá tu código al llegar.'
          : 'Mirá el mapa: se actualiza en vivo con su ubicación.';
      icono = Icons.local_taxi_rounded;
      accent = BolaPuebloTheme.accent;
    } else if (esTaxista) {
      titulo = 'El pasajero te espera';
      subtitulo = origen.trim().isEmpty
          ? 'Andá al punto de recogida y marcá cada paso abajo.'
          : 'Recogida: ${origen.trim()}';
      icono = Icons.person_pin_circle_rounded;
      accent = Colors.tealAccent.shade400;
    } else {
      return const SizedBox.shrink();
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: 0.22),
            accent.withValues(alpha: 0.08),
          ],
        ),
        borderRadius: BorderRadius.circular(BolaPuebloUi.radiusSmall),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(icono, color: accent, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.6),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'EN VIVO',
                      style: TextStyle(
                        color: accent,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  titulo,
                  style: TextStyle(
                    color: fg,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitulo,
                  style: TextStyle(
                    color: fgMuted,
                    fontSize: 12.5,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BolaRedirigirAlTablero extends StatefulWidget {
  const _BolaRedirigirAlTablero({required this.mensaje});

  final String mensaje;

  @override
  State<_BolaRedirigirAlTablero> createState() =>
      _BolaRedirigirAlTableroState();
}

class _BolaRedirigirAlTableroState extends State<_BolaRedirigirAlTablero> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(NavigationService.clearAndGoBolaTablero());
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = BolaPuebloColors.of(context);
    return Scaffold(
      backgroundColor: c.bgDeep,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(color: BolaPuebloTheme.accent),
              const SizedBox(height: 16),
              Text(
                widget.mensaje,
                textAlign: TextAlign.center,
                style: TextStyle(color: c.onMuted, height: 1.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
