import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:flygo_nuevo/pantallas/admin/admin_ui_theme.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';
import 'package:flygo_nuevo/widgets/admin_app_bar.dart';
import 'package:flygo_nuevo/widgets/admin_drawer.dart';
import 'package:flygo_nuevo/widgets/admin_guia_uso.dart';

/// Retiros manuales de billetera v2 (`retiros_pendientes`).
class AdminRetirosScreen extends StatefulWidget {
  const AdminRetirosScreen({super.key});

  @override
  State<AdminRetirosScreen> createState() => _AdminRetirosScreenState();
}

class _AdminRetirosScreenState extends State<AdminRetirosScreen> {
  bool _procesando = false;
  final _dateFmt = DateFormat('dd/MM/yyyy HH:mm');

  Future<String> _nombreTaxista(String uid) async {
    if (uid.trim().isEmpty) return '—';
    final snap = await FirebaseFirestore.instance
        .collection('usuarios')
        .doc(uid)
        .get();
    final data = snap.data();
    if (data == null) return uid;
    final nombre = (data['nombre'] ?? data['displayName'] ?? '').toString().trim();
  return nombre.isNotEmpty ? nombre : uid;
  }

  Future<void> _marcarPagado(String retiroId) async {
    if (_procesando) return;
    setState(() => _procesando = true);
    try {
      await FirebaseFirestore.instance
          .collection('retiros_pendientes')
          .doc(retiroId)
          .set({
        'estado': 'pagado',
        'fechaPago': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Retiro marcado como pagado.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AdminUi.scaffold(context),
      drawer: const AdminDrawer(),
      appBar: AdminAppBar(
        title: 'Retiros billetera v2',
        guiaId: AdminGuiaIds.liquidaciones,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('retiros_pendientes')
            .where('estado', isEqualTo: 'pendiente')
            .snapshots(),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Text(
                'No se pudo cargar retiros: ${snap.error}',
                style: TextStyle(color: AdminUi.secondary(context)),
              ),
            );
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = [...snap.data!.docs];
          docs.sort((a, b) {
            final ta = a.data()['fechaSolicitud'];
            final tb = b.data()['fechaSolicitud'];
            if (ta is Timestamp && tb is Timestamp) {
              return tb.compareTo(ta);
            }
            return 0;
          });
          if (docs.isEmpty) {
            return Center(
              child: Text(
                'No hay retiros pendientes.',
                style: TextStyle(color: AdminUi.secondary(context)),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final doc = docs[i];
              final d = doc.data();
              final uid = (d['taxistaId'] ?? d['uidTaxista'] ?? '').toString();
              final monto = (d['monto'] as num?)?.toDouble() ?? 0;
              final banco = (d['banco'] ?? '—').toString();
              final cuenta = (d['numeroCuenta'] ?? '—').toString();
              final titular = (d['titularCuenta'] ?? '—').toString();
              final ts = d['fechaSolicitud'];
              final fecha = ts is Timestamp
                  ? _dateFmt.format(ts.toDate())
                  : '—';

              return Container(
                decoration: BoxDecoration(
                  color: AdminUi.card(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AdminUi.borderSubtle(context)),
                ),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FutureBuilder<String>(
                      future: _nombreTaxista(uid),
                      builder: (context, nameSnap) {
                        final nombre = nameSnap.data ?? '…';
                        return Text(
                          nombre,
                          style: TextStyle(
                            color: AdminUi.onCard(context),
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Monto: ${FormatosMoneda.rd(monto)} · $fecha',
                      style: TextStyle(color: AdminUi.secondary(context)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$banco · $cuenta',
                      style: TextStyle(color: AdminUi.secondary(context)),
                    ),
                    Text(
                      'Titular: $titular',
                      style: TextStyle(color: AdminUi.secondary(context)),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton(
                        onPressed: _procesando
                            ? null
                            : () => _marcarPagado(doc.id),
                        child: const Text('Marcar como Pagado'),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
