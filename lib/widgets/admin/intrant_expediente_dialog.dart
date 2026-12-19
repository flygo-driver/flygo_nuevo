import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:flygo_nuevo/pantallas/admin/admin_ui_theme.dart';
import 'package:flygo_nuevo/servicios/admin_intrant_service.dart';

class IntrantExpedienteDialog extends StatelessWidget {
  const IntrantExpedienteDialog({
    super.key,
    required this.uid,
    required this.userData,
    this.onValidado,
  });

  final String uid;
  final Map<String, dynamic> userData;
  final VoidCallback? onValidado;

  static Future<void> show(
    BuildContext context, {
    required String uid,
    required Map<String, dynamic> userData,
    VoidCallback? onValidado,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => IntrantExpedienteDialog(
        uid: uid,
        userData: userData,
        onValidado: onValidado,
      ),
    );
  }

  String _s(dynamic v) => (v ?? '').toString();

  Map<String, dynamic> _map(dynamic v) =>
      v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

  Future<void> _abrirUrl(BuildContext context, String url) async {
    final u = Uri.tryParse(url.trim());
    if (u == null) return;
    await launchUrl(u, mode: LaunchMode.externalApplication);
  }

  Future<void> _validar(BuildContext context) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AdminUi.dialogSurface(ctx),
        title: Text(
          'Validar INTRANT',
          style: TextStyle(color: AdminUi.onCard(ctx)),
        ),
        content: Text(
          '¿Ejecutar validación completa del expediente de este conductor?',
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
    if (ok != true || !context.mounted) return;

    try {
      final res = await AdminIntrantService.validarConductorIntrant(uid);
      if (!context.mounted) return;
      final cumple = res['intrantCumple'] == true;
      final errores = res['errores'];
      final String msg = cumple
          ? 'Conductor cumple INTRANT.'
          : 'No cumple: ${errores is List ? errores.join(' · ') : errores}';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: cumple ? Colors.green : Colors.orange,
        ),
      );
      if (cumple) {
        onValidado?.call();
        Navigator.pop(context);
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red),
      );
    }
  }

  Widget _urlTile(BuildContext context, String label, String? url) {
    final u = (url ?? '').trim();
    return ListTile(
      dense: true,
      title: Text(label, style: TextStyle(color: AdminUi.onCard(context))),
      subtitle: u.isEmpty
          ? Text('Sin archivo', style: TextStyle(color: AdminUi.muted(context)))
          : Text(u, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: u.isEmpty
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 56,
                  height: 56,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      u,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Icon(Icons.broken_image),
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.open_in_new),
                  onPressed: () => _abrirUrl(context, u),
                ),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nombre = _s(userData['nombre']);
    final carnet = _map(userData['intrantCarnet']);
    final docs = _map(userData['intrantDocumentos']);
    final lic = _map(docs['licencia']);
    final ap = _map(docs['antecedentesPenales']);
    final ad = _map(docs['antidoping']);
    final veh = _map(userData['intrantVehiculo']);
    final seg = _map(veh['seguro']);
    final cesion = _map(userData['intrantCesionCuenta']);
    final estado = _s(userData['intrantEstadoRevision']);
    final cumple = userData['intrantCumple'] == true;

    return AlertDialog(
      backgroundColor: AdminUi.dialogSurface(context),
      title: Text(
        'Expediente INTRANT',
        style: TextStyle(color: AdminUi.onCard(context)),
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                nombre.isEmpty ? uid : nombre,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AdminUi.onCard(context),
                ),
              ),
              Text(
                'UID: $uid',
                style: TextStyle(fontSize: 12, color: AdminUi.muted(context)),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  Chip(
                    label: Text(estado.isEmpty ? 'sin estado' : estado),
                  ),
                  if (cumple)
                    const Chip(
                      label: Text('Cumple'),
                      backgroundColor: Colors.green,
                      labelStyle: TextStyle(color: Colors.white),
                    ),
                ],
              ),
              const Divider(),
              Text('Carné INTRANT',
                  style: TextStyle(fontWeight: FontWeight.w600,
                      color: AdminUi.onCard(context))),
              Text('Número: ${_s(carnet['numero'])}'),
              Text('Vence: ${_s(carnet['fechaVencimiento'])}'),
              _urlTile(context, 'Archivo carné', _s(carnet['urlArchivo'])),
              const Divider(),
              Text('Documentos',
                  style: TextStyle(fontWeight: FontWeight.w600,
                      color: AdminUi.onCard(context))),
              _urlTile(context, 'Cédula', _s(docs['cedula'])),
              Text('Licencia: ${_s(lic['numero'])}'),
              _urlTile(context, 'Foto licencia', _s(lic['url'])),
              _urlTile(context, 'Antecedentes', _s(ap['url'])),
              Text('Antidoping: ${_s(ad['resultado'])}'),
              _urlTile(context, 'Doc. antidoping', _s(ad['url'])),
              const Divider(),
              Text('Vehículo',
                  style: TextStyle(fontWeight: FontWeight.w600,
                      color: AdminUi.onCard(context))),
              Text('Placa: ${_s(veh['placa'])} · Chasis: ${_s(veh['chasis'])}'),
              Text('Seguro: ${_s(seg['poliza'])}'),
              _urlTile(context, 'Foto seguro', _s(seg['url'])),
              const Divider(),
              Text('Cesión de cuenta',
                  style: TextStyle(fontWeight: FontWeight.w600,
                      color: AdminUi.onCard(context))),
              Text('Nombre cédula: ${_s(cesion['nombreDeclaradoCedula'])}'),
              Text('Estado: ${_s(cesion['estado'])} · Verificado: ${cesion['verificado'] == true}'),
              _urlTile(context, 'Selfie', _s(cesion['selfieUrl'])),
              _urlTile(context, 'Cédula identidad', _s(cesion['cedulaUrl'])),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
        FilledButton(
          onPressed: () => _validar(context),
          child: const Text('Validar INTRANT'),
        ),
      ],
    );
  }
}