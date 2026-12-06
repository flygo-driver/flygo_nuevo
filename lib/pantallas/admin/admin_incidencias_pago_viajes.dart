import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/pantallas/admin/admin_ui_theme.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';

/// Viajes con `incidenciaPago` reportada por el taxista (cobro no confirmado).
class AdminIncidenciasPagoViajes extends StatelessWidget {
  const AdminIncidenciasPagoViajes({super.key});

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
                subtitle: Text(
                  '$motivo\nMonto ref.: ${FormatosMoneda.rd(monto)}',
                  style: TextStyle(
                    color: AdminUi.secondary(context),
                    height: 1.3,
                  ),
                ),
                trailing: resuelta
                    ? const Chip(label: Text('Resuelta'))
                    : const Chip(
                        label: Text('Pendiente'),
                        backgroundColor: Color(0xFFFFE0B2),
                      ),
              );
            },
          );
        },
      ),
    );
  }
}