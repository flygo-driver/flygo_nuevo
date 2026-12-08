import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/pantallas/admin/admin_ui_theme.dart';
import 'package:flygo_nuevo/servicios/viajes_repo.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';

/// Viajes con `incidenciaPago` reportada por el taxista (cobro no confirmado).
class AdminIncidenciasPagoViajes extends StatefulWidget {
  const AdminIncidenciasPagoViajes({super.key});

  @override
  State<AdminIncidenciasPagoViajes> createState() =>
      _AdminIncidenciasPagoViajesState();
}

class _AdminIncidenciasPagoViajesState extends State<AdminIncidenciasPagoViajes> {
  final Set<String> _resolviendo = <String>{};

  String _etiquetaComisionPrepagoEstado(String? estado) {
    switch (estado) {
      case 'cobrada_prepago':
        return 'Comisión desde prepago';
      case 'cobrada_deuda':
        return 'Comisión a deuda';
      case 'primer_gratis':
        return 'Primer viaje gratis';
      case 'ya_cobrada_en_cierre':
        return 'Ya cobrada al cerrar';
      case 'no_aplica_prepago':
        return 'Sin prepago (tarjeta/corp)';
      default:
        return estado?.isNotEmpty == true ? estado! : '—';
    }
  }

  Color _colorChipComisionPrepago(BuildContext context, String? estado) {
    switch (estado) {
      case 'cobrada_deuda':
        return Colors.orange.shade800;
      case 'primer_gratis':
        return Colors.teal.shade700;
      case 'ya_cobrada_en_cierre':
        return AdminUi.muted(context);
      case 'cobrada_prepago':
        return Colors.green.shade800;
      default:
        return AdminUi.secondary(context);
    }
  }

  Future<void> _marcarResuelto(String viajeId) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Marcar como resuelto'),
        content: Text(
          '¿Cerrar la incidencia del viaje $viajeId?\n'
          'La cola de incidencias dejará de mostrarlo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Marcar resuelto'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _resolviendo.add(viajeId));
    try {
      await ViajesRepo.adminResolverIncidenciaPagoViaje(viajeId: viajeId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Incidencia cerrada — viaje $viajeId')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo cerrar: $e')),
      );
    } finally {
      if (mounted) setState(() => _resolviendo.remove(viajeId));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AdminUi.scaffold(context),
      appBar: AppBar(
        title: const Text('Incidencias de pago'),
        backgroundColor: AdminUi.card(context),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('viajes')
            .where('incidenciaPago', isEqualTo: true)
            .limit(80)
            .snapshots(),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Error: ${snap.error}'));
          }
          final docs = snap.data?.docs ?? [];
          if (docs.isEmpty) {
            return const Center(
              child: Text('Sin incidencias de pago abiertas.'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final d = docs[i].data();
              final id = docs[i].id;
              final monto = (d['cobroClienteMontoRd'] is num)
                  ? (d['cobroClienteMontoRd'] as num).toDouble()
                  : (d['precio'] is num)
                      ? (d['precio'] as num).toDouble()
                      : 0.0;
              final motivo =
                  (d['cobroClienteMotivo'] ?? 'Sin detalle').toString();
              final resuelta = d['incidenciaResuelta'] == true;
              final bool busy = _resolviendo.contains(id);
              final estadoComPrepago =
                  d['incidenciaComisionPrepagoEstado']?.toString();
              final comPrepagoRd = (d['incidenciaComisionPrepagoRd'] is num)
                  ? (d['incidenciaComisionPrepagoRd'] as num).toDouble()
                  : null;
              final muestraComisionPrepago =
                  comPrepagoRd != null && estadoComPrepago != 'no_aplica_prepago';

              return ListTile(
                tileColor: AdminUi.card(context),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                title: Text(
                  'Viaje $id · ${d['metodoPago'] ?? '—'}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: resuelta
                        ? AdminUi.muted(context)
                        : AdminUi.onCard(context),
                  ),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$motivo\nMonto ref.: ${FormatosMoneda.rd(monto)}',
                      style: TextStyle(
                        color: AdminUi.secondary(context),
                        height: 1.3,
                      ),
                    ),
                    if (muestraComisionPrepago) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Comisión cobrada al taxista: ${FormatosMoneda.rd(comPrepagoRd)}',
                        style: TextStyle(
                          color: AdminUi.onCard(context),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (estadoComPrepago != null &&
                        estadoComPrepago.isNotEmpty &&
                        estadoComPrepago != 'no_aplica_prepago') ...[
                      const SizedBox(height: 6),
                      Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          _etiquetaComisionPrepagoEstado(estadoComPrepago),
                          style: const TextStyle(fontSize: 12),
                        ),
                        backgroundColor:
                            _colorChipComisionPrepago(context, estadoComPrepago)
                                .withValues(alpha: 0.12),
                        side: BorderSide(
                          color: _colorChipComisionPrepago(
                            context,
                            estadoComPrepago,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                trailing: resuelta
                    ? const Chip(label: Text('Resuelta'))
                    : busy
                        ? const SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : FilledButton.tonal(
                            onPressed: () => _marcarResuelto(id),
                            child: const Text('Resuelto'),
                          ),
                isThreeLine: true,
              );
            },
          );
        },
      ),
    );
  }
}