import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:flygo_nuevo/pantallas/admin/admin_expediente_chofer_utils.dart';
import 'package:flygo_nuevo/pantallas/admin/admin_ui_theme.dart';
import 'package:flygo_nuevo/servicios/admin_intrant_service.dart';
import 'package:flygo_nuevo/widgets/admin/intrant_expediente_dialog.dart';
import 'package:flygo_nuevo/widgets/admin_app_bar.dart';
import 'package:flygo_nuevo/widgets/admin_drawer.dart';

class AdminIntrantPanel extends StatefulWidget {
  const AdminIntrantPanel({super.key});

  @override
  State<AdminIntrantPanel> createState() => _AdminIntrantPanelState();
}

class _AdminIntrantPanelState extends State<AdminIntrantPanel>
    with SingleTickerProviderStateMixin {
  final _db = FirebaseFirestore.instance;
  late final TabController _tabCtrl;
  final Set<String> _uidsProcesando = <String>{};
  final TextEditingController _buscarCtrl = TextEditingController();
  final TextEditingController _periodoCtrl = TextEditingController();
  String _buscar = '';
  bool _generandoPadron = false;

  static final DateFormat _fechaFmt = DateFormat('dd/MM/yyyy HH:mm');
  static final RegExp _periodoRx = RegExp(r'^\d{4}-Q[1-4]$');

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
    final now = DateTime.now();
    final q = (now.month - 1) ~/ 3 + 1;
    _periodoCtrl.text = '${now.year}-Q$q';
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _buscarCtrl.dispose();
    _periodoCtrl.dispose();
    super.dispose();
  }

  bool _pasaBusqueda(Map<String, dynamic> d, String uid) =>
      AdminExpedienteChoferUtils.coincideBusqueda(d, uid, _buscar);

  Future<void> _confirmarValidar(String uid, String nombre) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AdminUi.dialogSurface(ctx),
        title: Text(
          'Validar INTRANT',
          style: TextStyle(color: AdminUi.onCard(ctx)),
        ),
        content: Text(
          '¿Validar expediente de ${nombre.isEmpty ? uid : nombre}?',
          style: TextStyle(color: AdminUi.secondary(ctx)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Validar'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    if (_uidsProcesando.contains(uid)) return;
    setState(() => _uidsProcesando.add(uid));
    try {
      final res = await AdminIntrantService.validarConductorIntrant(uid);
      if (!mounted) return;
      final cumple = res['intrantCumple'] == true;
      final errores = res['errores'];
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            cumple
                ? 'Conductor cumple INTRANT.'
                : 'No cumple: ${errores is List ? errores.join(' · ') : errores}',
          ),
          backgroundColor: cumple ? Colors.green : Colors.orange,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _uidsProcesando.remove(uid));
    }
  }

  Future<void> _aprobarIdentidad(String uid, String nombre, bool aprobar) async {
    if (!aprobar) {
      final ctrl = TextEditingController();
      final bool? ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AdminUi.dialogSurface(ctx),
          title: const Text('Rechazar identidad'),
          content: TextField(
            controller: ctrl,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'Motivo del rechazo (recomendado)',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Rechazar'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      await _ejecutarIdentidad(uid, nombre, false, ctrl.text.trim());
      ctrl.dispose();
      return;
    }
    await _ejecutarIdentidad(uid, nombre, true, null);
  }

  Future<void> _ejecutarIdentidad(
    String uid,
    String nombre,
    bool aprobar,
    String? motivo,
  ) async {
    if (_uidsProcesando.contains(uid)) return;
    setState(() => _uidsProcesando.add(uid));
    try {
      await AdminIntrantService.aprobarVerificacionIdentidad(
        taxistaId: uid,
        aprobado: aprobar,
        motivoRechazo: motivo,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            aprobar
                ? 'Identidad aprobada (${nombre.isEmpty ? uid : nombre}).'
                : 'Identidad rechazada.',
          ),
          backgroundColor: aprobar ? Colors.green : Colors.orange,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _uidsProcesando.remove(uid));
    }
  }

  Future<void> _cambiarBloqueo(bool nuevo) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AdminUi.dialogSurface(ctx),
        title: Text(
          nuevo ? 'Activar bloqueo INTRANT' : 'Desactivar bloqueo INTRANT',
          style: TextStyle(color: AdminUi.onCard(ctx)),
        ),
        content: Text(
          nuevo
              ? 'Al activar, todos los taxistas sin carné INTRANT quedarán bloqueados en el pool.'
              : 'Los taxistas sin expediente podrán volver a aceptar viajes (banner informativo).',
          style: TextStyle(color: AdminUi.secondary(ctx)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(nuevo ? 'Activar' : 'Desactivar'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await AdminIntrantService.setIntrantBloqueoActivo(
        intrantBloqueoActivo: nuevo,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            nuevo ? 'Bloqueo INTRANT activado.' : 'Bloqueo INTRANT desactivado.',
          ),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red),
      );
    }
  }

  void _snackPadron(String texto, Color bg, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(texto), backgroundColor: bg, action: action),
    );
  }

  String _mensajeErrorPadron(Object e) {
    final s = e.toString().toLowerCase();
    if (e is FirebaseException &&
        (e.code == 'unavailable' || e.code == 'network-request-failed')) {
      return 'Verifica tu conexión a internet';
    }
    if (s.contains('unavailable') ||
        s.contains('network') ||
        s.contains('connection')) {
      return 'Verifica tu conexión a internet';
    }
    if (s.contains('permission-denied') ||
        s.contains('permission_denied') ||
        s.contains('signblob') ||
        s.contains('storage')) {
      return 'No se pudo generar el padrón. Contacta a soporte.';
    }
    if (s.contains('internal')) {
      return 'No se pudo generar el padrón. Inténtelo de nuevo o contacte a soporte.';
    }
    if (e is Exception && e.toString().startsWith('Exception: ')) {
      final inner = e.toString().substring('Exception: '.length);
      if (inner.trim().isNotEmpty && inner.toLowerCase() != 'internal') {
        return inner;
      }
    }
    return 'No se pudo generar el padrón. Inténtelo de nuevo o contacte a soporte.';
  }

  Future<void> _generarPadron() async {
    final periodo = _periodoCtrl.text.trim();
    if (!_periodoRx.hasMatch(periodo)) {
      _snackPadron('Período inválido. Use formato 2026-Q4', Colors.orange);
      return;
    }
    setState(() => _generandoPadron = true);
    try {
      final res = await AdminIntrantService.generarPadronIntrant(periodo: periodo);
      if (!mounted) return;
      final ok = res['ok'];
      if (ok == false) {
        final msg = (res['mensaje'] ?? 'No se pudo generar el padrón').toString();
        _snackPadron(msg, Colors.orange);
        return;
      }
      final url = (res['downloadUrl'] ?? '').toString();
      final filas = res['filas'];
      final historialId = (res['historialId'] ?? '').toString();
      _snackPadron(
        'Padrón generado ($filas filas)${historialId.isNotEmpty ? '. ID historial: $historialId' : ''}',
        Colors.green,
        action: url.isNotEmpty
            ? SnackBarAction(
                label: 'Abrir',
                onPressed: () {
                  final u = Uri.tryParse(url);
                  if (u != null) {
                    launchUrl(u, mode: LaunchMode.externalApplication);
                  }
                },
              )
            : null,
      );
    } catch (e) {
      _snackPadron(_mensajeErrorPadron(e), Colors.orange);
    } finally {
      if (mounted) setState(() => _generandoPadron = false);
    }
  }

  String _fmtTs(dynamic v) {
    if (v is Timestamp) return _fechaFmt.format(v.toDate());
    return '';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AdminUi.scaffold(context),
      drawer: const AdminDrawer(),
      appBar: AdminAppBar(
        title: 'Cumplimiento INTRANT',
        bottom: TabBar(
          controller: _tabCtrl,
          indicatorColor: AdminUi.accentGreen(context),
          labelColor: AdminUi.accentGreen(context),
          unselectedLabelColor: AdminUi.tabUnselected(context),
          isScrollable: true,
          tabs: const [
            Tab(text: 'Expedientes'),
            Tab(text: 'Identidad'),
            Tab(text: 'Bloqueo'),
            Tab(text: 'Padrón'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: [
          _tabExpedientes(),
          _tabIdentidad(),
          _tabBloqueo(),
          _tabPadron(),
        ],
      ),
    );
  }

  Widget _buscador() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: TextField(
        controller: _buscarCtrl,
        style: TextStyle(color: AdminUi.onCard(context)),
        decoration: InputDecoration(
          hintText: 'Buscar nombre, email, teléfono o UID…',
          prefixIcon: Icon(Icons.search, color: AdminUi.secondary(context)),
          filled: true,
          fillColor: AdminUi.inputFill(context),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onChanged: (v) => setState(() => _buscar = v),
      ),
    );
  }

  Widget _tabExpedientes() {
    return Column(
      children: [
        _buscador(),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _db
                .collection('usuarios')
                .where('intrantEstadoRevision', isEqualTo: 'en_revision')
                .where('rol', isEqualTo: 'taxista')
                .snapshots(),
            builder: (context, snap) {
              if (snap.hasError) {
                return Center(child: Text('Error: ${snap.error}'));
              }
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final docs = snap.data!.docs.where((d) {
                final data = d.data();
                return AdminExpedienteChoferUtils.esExpedienteTaxistaOperativo(
                      data,
                    ) &&
                    _pasaBusqueda(data, d.id);
              }).toList();

              if (docs.isEmpty) {
                return Center(
                  child: Text(
                    'No hay expedientes en revisión administrativa.',
                    style: TextStyle(color: AdminUi.secondary(context)),
                  ),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: docs.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final doc = docs[i];
                  final d = doc.data();
                  final uid = doc.id;
                  final nombre = (d['nombre'] ?? '').toString();
                  final email = (d['email'] ?? '').toString();
                  final tel = (d['telefono'] ?? '').toString();
                  final busy = _uidsProcesando.contains(uid);

                  return Card(
                    color: AdminUi.card(context),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  nombre.isEmpty ? uid : nombre,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: AdminUi.onCard(context),
                                  ),
                                ),
                              ),
                              Chip(
                                label: const Text('En revisión administrativa'),
                                backgroundColor: Colors.amber.shade100,
                              ),
                            ],
                          ),
                          if (email.isNotEmpty)
                            Text(email, style: TextStyle(color: AdminUi.secondary(context))),
                          if (tel.isNotEmpty)
                            Text(tel, style: TextStyle(color: AdminUi.secondary(context))),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: busy
                                    ? null
                                    : () => IntrantExpedienteDialog.show(
                                          context,
                                          uid: uid,
                                          userData: d,
                                        ),
                                icon: const Icon(Icons.folder_open, size: 18),
                                label: const Text('Ver expediente'),
                              ),
                              FilledButton.icon(
                                onPressed: busy
                                    ? null
                                    : () => _confirmarValidar(uid, nombre),
                                icon: busy
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.verified, size: 18),
                                label: const Text('Validar INTRANT'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _thumb(String url) {
    final u = url.trim();
    if (u.isEmpty) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        u,
        width: 72,
        height: 72,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.broken_image, size: 48),
      ),
    );
  }

  Widget _tabIdentidad() {
    return Column(
      children: [
        _buscador(),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _db
                .collection('usuarios')
                .where('intrantCesionCuenta.estado', isEqualTo: 'pendiente_aprobacion')
                .snapshots(),
            builder: (context, snap) {
              if (snap.hasError) {
                return Center(child: Text('Error: ${snap.error}'));
              }
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final docs = snap.data!.docs.where((d) {
                final data = d.data();
                final rol = (data['rol'] ?? '').toString();
                if (rol != 'taxista' && rol != 'driver') return false;
                return _pasaBusqueda(data, d.id);
              }).toList();

              if (docs.isEmpty) {
                return Center(
                  child: Text(
                    'No hay verificaciones de identidad pendientes.',
                    style: TextStyle(color: AdminUi.secondary(context)),
                  ),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: docs.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final doc = docs[i];
                  final d = doc.data();
                  final uid = doc.id;
                  final nombre = (d['nombre'] ?? '').toString();
                  final cesion = Map<String, dynamic>.from(
                    d['intrantCesionCuenta'] as Map? ?? {},
                  );
                  final declarado =
                      (cesion['nombreDeclaradoCedula'] ?? '').toString();
                  final selfie = (cesion['selfieUrl'] ?? '').toString();
                  final cedula = (cesion['cedulaUrl'] ?? '').toString();
                  final busy = _uidsProcesando.contains(uid);

                  return Card(
                    color: AdminUi.card(context),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nombre.isEmpty ? uid : nombre,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AdminUi.onCard(context),
                            ),
                          ),
                          Text(
                            'Nombre en cédula: $declarado',
                            style: TextStyle(color: AdminUi.secondary(context)),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              _thumb(selfie),
                              const SizedBox(width: 8),
                              _thumb(cedula),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              FilledButton(
                                onPressed: busy
                                    ? null
                                    : () => _aprobarIdentidad(uid, nombre, true),
                                child: const Text('Aprobar'),
                              ),
                              OutlinedButton(
                                onPressed: busy
                                    ? null
                                    : () => _aprobarIdentidad(uid, nombre, false),
                                child: const Text('Rechazar'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _tabBloqueo() {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _db.doc('config/intrant').snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final d = snap.data?.data() ?? {};
        final activo = d['intrantBloqueoActivo'] == true;
        final fecha = _fmtTs(d['intrantFechaActivacion']);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: AdminUi.card(context),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bloqueo global en pool taxista',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AdminUi.onCard(context),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      activo
                          ? 'Estado: ACTIVO (sin cumplir no pueden aceptar viajes)'
                          : 'Estado: INACTIVO (solo banner informativo)',
                      style: TextStyle(color: AdminUi.secondary(context)),
                    ),
                    if (fecha.isNotEmpty)
                      Text(
                        'Última activación: $fecha',
                        style: TextStyle(color: AdminUi.muted(context)),
                      ),
                    const SizedBox(height: 12),
                    const Text(
                      'Al activar, todos los taxistas sin carné INTRANT quedarán bloqueados.',
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('intrantBloqueoActivo'),
                      value: activo,
                      onChanged: (v) => _cambiarBloqueo(v),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _tabPadron() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: AdminUi.card(context),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Generar padrón INTRANT (CSV)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AdminUi.onCard(context),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _periodoCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Período (YYYY-Q1..Q4)',
                    hintText: '2026-Q4',
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _generandoPadron ? null : _generarPadron,
                  icon: _generandoPadron
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download),
                  label: const Text('Generar padrón'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Últimos padrones',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: AdminUi.onCard(context),
          ),
        ),
        const SizedBox(height: 8),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _db
              .collection('intrant_padrones_historial')
              .orderBy('createdAt', descending: true)
              .limit(10)
              .snapshots(),
          builder: (context, snap) {
            if (snap.hasError) {
              return Text('Error historial: ${snap.error}');
            }
            if (!snap.hasData) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final docs = snap.data!.docs;
            if (docs.isEmpty) {
              return Text(
                'Aún no hay padrones en historial.',
                style: TextStyle(color: AdminUi.muted(context)),
              );
            }
            return Column(
              children: docs.map((doc) {
                final d = doc.data();
                final periodo = (d['periodo'] ?? '').toString();
                final url = (d['downloadUrl'] ?? '').toString();
                final filas = d['filas'];
                final cuando = _fmtTs(d['createdAt']);
                return Card(
                  color: AdminUi.card(context),
                  child: ListTile(
                    title: Text(periodo.isEmpty ? doc.id : periodo),
                    subtitle: Text(
                      '${filas ?? 0} filas · $cuando',
                    ),
                    trailing: url.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.open_in_new),
                            onPressed: () {
                              final u = Uri.tryParse(url);
                              if (u != null) {
                                launchUrl(u, mode: LaunchMode.externalApplication);
                              }
                            },
                          ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}