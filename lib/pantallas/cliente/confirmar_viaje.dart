// lib/pantallas/cliente/confirmar_viaje.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:flygo_nuevo/servicios/active_trip_service.dart';
import 'package:flygo_nuevo/servicios/cliente_entrada_viaje_curso_coordinator.dart';
import 'package:flygo_nuevo/servicios/viajes_repo.dart';
import 'package:flygo_nuevo/widgets/cliente/cliente_rnc_credito_fiscal_field.dart';
import 'package:flygo_nuevo/servicios/cliente_entrada_viaje_curso_coordinator.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';
import 'package:flygo_nuevo/servicios/roles_service.dart';
import 'package:flygo_nuevo/servicios/rai_modo_sesion_service.dart';
import 'package:flygo_nuevo/servicios/pool_timbre_session_guard.dart';
import 'package:flygo_nuevo/utils/hora_am_pm.dart';
import 'package:flygo_nuevo/utils/trip_publish_windows.dart';

class ConfirmarViajePage extends StatefulWidget {
  final String origenTexto;
  final String destinoTexto;
  final double latOrigen;
  final double lonOrigen;
  final double latDestino;
  final double lonDestino;
  final double precioCalculado;
  final DateTime? fechaSugerida;
  final String metodoPagoInicial;
  final String tipoVehiculoInicial;
  final bool idaYVueltaInicial;

  const ConfirmarViajePage({
    super.key,
    required this.origenTexto,
    required this.destinoTexto,
    required this.latOrigen,
    required this.lonOrigen,
    required this.latDestino,
    required this.lonDestino,
    required this.precioCalculado,
    this.fechaSugerida,
    this.metodoPagoInicial = 'Efectivo',
    this.tipoVehiculoInicial = 'Carro',
    this.idaYVueltaInicial = false,
  });

  @override
  State<ConfirmarViajePage> createState() => _ConfirmarViajePageState();
}

class _ConfirmarViajePageState extends State<ConfirmarViajePage> {
  late DateTime _fechaHora;
  late String _metodoPago;
  late String _tipoVehiculo;
  late bool _idaYVuelta;
  bool _cargando = false;
  final TextEditingController _rncCreditoFiscalCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fechaHora = widget.fechaSugerida ?? DateTime.now();
    _metodoPago = widget.metodoPagoInicial;
    _tipoVehiculo = widget.tipoVehiculoInicial;
    _idaYVuelta = widget.idaYVueltaInicial;
    unawaited(_precargarRncCreditoFiscalPerfil());
  }

  @override
  void dispose() {
    _rncCreditoFiscalCtrl.dispose();
    super.dispose();
  }

  Future<void> _precargarRncCreditoFiscalPerfil() async {
    final String? uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) return;
    try {
      final DocumentSnapshot<Map<String, dynamic>> snap = await FirebaseFirestore
          .instance
          .collection('usuarios')
          .doc(uid)
          .get();
      final String? rnc = ClienteRncCreditoFiscalField.paraCrearViajeSinBloquear(
        (snap.data()?['rnc'] ?? '').toString(),
      );
      if (rnc == null || !mounted) return;
      if (_rncCreditoFiscalCtrl.text.trim().isEmpty) {
        _rncCreditoFiscalCtrl.text = rnc;
      }
    } catch (_) {}
  }

  bool _validLatLon(double lat, double lon) =>
      lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180;

  Future<void> _elegirFechaHora() async {
    final now = DateTime.now();

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _fechaHora.isAfter(now) ? _fechaHora : now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      helpText: 'Selecciona la fecha',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: Colors.greenAccent,
            surface: Colors.black,
            onSurface: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (!mounted || pickedDate == null) return;

    final pickedTime = await elegirHoraAmPm(
      context,
      initial: TimeOfDay.fromDateTime(
        _fechaHora.isAfter(now) ? _fechaHora : now,
      ),
      helpText: 'Selecciona la hora (AM / PM)',
      wrapChild: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: Colors.greenAccent,
            surface: Colors.black,
            onSurface: Colors.white,
          ),
        ),
        child: child,
      ),
    );
    if (!mounted || pickedTime == null) return;

    setState(() {
      _fechaHora = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    });
  }

  Future<void> _confirmar() async {
    if (_cargando) return;
    PoolTimbreSessionGuard.activarSesionPasajero();

    final u = FirebaseAuth.instance.currentUser;
    if (u == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Debes iniciar sesión para confirmar.')),
      );
      return;
    }

    // Validaciones rápidas de UI
    if (widget.precioCalculado < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El precio debe ser mayor que 0.')),
      );
      return;
    }
    if (!_validLatLon(widget.latOrigen, widget.lonOrigen) ||
        !_validLatLon(widget.latDestino, widget.lonDestino)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Coordenadas inválidas.')),
      );
      return;
    }

    final String? rncFiscalParaViaje =
        ClienteRncCreditoFiscalField.paraCrearViajeSinBloquear(
      _rncCreditoFiscalCtrl.text,
    );

    setState(() => _cargando = true);
    final ({NavigatorState? tab, NavigatorState? raiz}) nav =
        NavigationService.capturarNavigadoresFormulario(context);
    ActiveTripService.marcarClienteCreandoViaje();
    try {
      // 1) Asegura doc de usuario con rol por defecto cliente (si no existe)
      await RolesService.ensureUserDoc(u.uid, defaultRol: Roles.cliente);
      if (!mounted) return;

      // 2) Verifica ROL explícito: clientes o taxista en modo pasajero.
      final rol = (await RolesService.getRol(u.uid))?.toLowerCase().trim();
      if (!mounted) return;
      final puedePedir = await RaiModoSesionService.cuentaPuedePedirViaje(u.uid);
      if (!mounted) return;
      if (!puedePedir) {
        // Mensaje claro y sin confundir
        final msg = (rol == Roles.taxista || rol == Roles.admin)
            ? 'Esta cuenta es de $rol. Activa modo pasajero en Cuenta o usa otra cuenta.'
            : 'Tu cuenta no es de cliente. Cambia de cuenta para solicitar viajes.';
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(msg)));
        return;
      }

      // 3) Fecha en UTC para guardar (consistente con ProgramarViaje)
      final DateTime fechaUtc = _fechaHora.toUtc();
      final DateTime nowUtc = DateTime.now().toUtc();
      final bool viajeOverlayInmediato =
          TripPublishWindows.clienteDebeAbrirOverlayTrasConfirmar(
        pickupUtc: fechaUtc,
        nowUtc: nowUtc,
        tabAhora: false,
      );
      final bool viajeInmediato =
          TripPublishWindows.esProgramadoRecogidaCasiInmediata(
        fechaUtc,
        nowUtc,
      );

      // 4) Crear viaje pendiente
      final id = await ViajesRepo.crearViajePendiente(
        uidCliente: u.uid,
        origen: widget.origenTexto,
        destino: widget.destinoTexto,
        latOrigen: widget.latOrigen,
        lonOrigen: widget.lonOrigen,
        latDestino: widget.latDestino,
        lonDestino: widget.lonDestino,
        fechaHora: fechaUtc,
        precio: widget.precioCalculado,
        metodoPago: _metodoPago,
        tipoVehiculo: _tipoVehiculo,
        idaYVuelta: _idaYVuelta,
        forzarEsAhora: viajeOverlayInmediato ? true : null,
        publishAt: viajeOverlayInmediato
            ? nowUtc
            : ViajesRepo.poolOpensAtForScheduledPickup(fechaUtc, nowUtc),
        acceptAfter: viajeOverlayInmediato
            ? nowUtc
            : ViajesRepo.poolOpensAtForScheduledPickup(fechaUtc, nowUtc),
        rncFiscal: rncFiscalParaViaje,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('✅ Viaje confirmado: ${id.substring(0, 6)}…')),
      );
      if (ClienteEntradaViajeCursoCoordinator.debeSembrarTrasCrear(
        viajeOverlayInmediato: viajeOverlayInmediato,
        viajeInmediato: viajeInmediato,
      )) {
        ClienteEntradaViajeCursoCoordinator.sembrarTrasCrearViaje(id);
      }
      await ClienteEntradaViajeCursoCoordinator.completarTrasCrearViaje(
        viajeId: id,
        fechaHoraPickup: fechaUtc,
        viajeOverlayInmediato: viajeOverlayInmediato,
        viajeInmediato: viajeInmediato,
        preNav: nav.tab,
        preNavRaiz: nav.raiz,
      );
    } on FirebaseException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('❌ Firestore (${e.code}): ${e.message ?? e}')),
      );
    } on StateError catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('❌ Error al confirmar: $e')),
      );
    } finally {
      ActiveTripService.desmarcarClienteCreandoViaje();
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool esProgramado = !TripPublishWindows.esAhoraPorFechaPickup(
      _fechaHora,
      DateTime.now(),
    );

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('Confirmar viaje',
            style: TextStyle(color: Colors.white)),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          // Origen/Destino
          Card(
            color: const Color(0xFF121212),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Trayecto',
                      style: TextStyle(color: Colors.white70, fontSize: 12)),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.radio_button_checked,
                          size: 16, color: Colors.greenAccent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.origenTexto,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 16),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.location_on,
                          size: 16, color: Colors.redAccent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.destinoTexto,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 16),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Fecha/Hora
          Card(
            color: const Color(0xFF121212),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(
                    esProgramado ? Icons.schedule : Icons.flash_on,
                    color:
                        esProgramado ? Colors.orangeAccent : Colors.greenAccent,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          esProgramado ? 'Programado para' : 'Para ahora',
                          maxLines: 2,
                          softWrap: true,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 12),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          fmtFechaHoraAmPm(_fechaHora, sep: ','),
                          maxLines: 2,
                          softWrap: true,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 16),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: TextButton(
                      onPressed: _elegirFechaHora,
                      child: const Text(
                        'Cambiar',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Método de pago y tipo de vehículo
          Card(
            color: const Color(0xFF121212),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(Icons.credit_card, color: Colors.white70),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          dropdownColor: const Color(0xFF1E1E1E),
                          // ignore: deprecated_member_use
                          value: _metodoPago,
                          items: const [
                            DropdownMenuItem(
                                value: 'Efectivo', child: Text('Efectivo')),
                            DropdownMenuItem(
                                value: 'Transferencia',
                                child: Text('Transferencia')),
                          ],
                          onChanged: (v) =>
                              setState(() => _metodoPago = v ?? 'Efectivo'),
                          decoration: const InputDecoration(
                            labelText: 'Método de pago',
                            labelStyle: TextStyle(color: Colors.white70),
                            border: InputBorder.none,
                          ),
                          isExpanded: true,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                  const Divider(color: Colors.white12),
                  Row(
                    children: [
                      const Icon(Icons.local_taxi, color: Colors.white70),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          dropdownColor: const Color(0xFF1E1E1E),
                          // ignore: deprecated_member_use
                          value: _tipoVehiculo,
                          items: const [
                            DropdownMenuItem(
                                value: 'Carro', child: Text('Carro')),
                            DropdownMenuItem(value: 'SUV', child: Text('SUV')),
                            DropdownMenuItem(
                                value: 'Moto', child: Text('Moto')),
                          ],
                          onChanged: (v) =>
                              setState(() => _tipoVehiculo = v ?? 'Carro'),
                          decoration: const InputDecoration(
                            labelText: 'Tipo de vehículo',
                            labelStyle: TextStyle(color: Colors.white70),
                            border: InputBorder.none,
                          ),
                          isExpanded: true,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                  const Divider(color: Colors.white12),
                  SwitchListTile(
                    value: _idaYVuelta,
                    onChanged: (v) => setState(() => _idaYVuelta = v),
                    title: const Text(
                      'Ida y vuelta',
                      maxLines: 2,
                      softWrap: true,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white),
                    ),
                    activeThumbColor: Colors.greenAccent,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          Card(
            color: const Color(0xFF121212),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: ClienteRncCreditoFiscalField(
                controller: _rncCreditoFiscalCtrl,
                fondoOscuro: true,
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Total
          Card(
            color: const Color(0xFF121212),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Expanded(
                    child: Text(
                      'Total',
                      maxLines: 2,
                      softWrap: true,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      FormatosMoneda.rd(widget.precioCalculado),
                      maxLines: 2,
                      softWrap: true,
                      textAlign: TextAlign.end,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.yellow,
                        fontWeight: FontWeight.w800,
                        fontSize: 22,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // Botón Confirmar
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _cargando ? null : _confirmar,
              icon: _cargando
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check_circle, color: Colors.green),
              label: Text(
                _cargando ? 'Confirmando...' : 'Confirmar viaje',
                maxLines: 2,
                softWrap: true,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  color: Colors.green,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                minimumSize: const Size(0, 52),
                backgroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
