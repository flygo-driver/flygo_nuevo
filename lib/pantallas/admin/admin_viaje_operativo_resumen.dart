// Resumen read-only de un viaje (espejo Bola u otro) — comisión y pago, sin acciones fiscales.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/pantallas/admin/admin_ui_theme.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';

class AdminViajeOperativoResumenPage extends StatelessWidget {
  const AdminViajeOperativoResumenPage({
    super.key,
    required this.viajeId,
    this.bolaPuebloId,
  });

  final String viajeId;
  final String? bolaPuebloId;

  static String _txt(Map<String, dynamic> d, String key) {
    final v = d[key];
    if (v == null) return '—';
    final s = v.toString().trim();
    return s.isEmpty ? '—' : s;
  }

  static double _rd(Map<String, dynamic> d, String key) {
    final v = d[key];
    if (v is num) return v.toDouble();
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final ref = FirebaseFirestore.instance.collection('viajes').doc(viajeId);
    return Scaffold(
      backgroundColor: AdminUi.scaffold(context),
      appBar: AppBar(
        title: Text('Viaje ${viajeId.length > 8 ? viajeId.substring(0, 8) : viajeId}'),
        backgroundColor: AdminUi.card(context),
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: ref.snapshots(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting &&
              !snap.hasData) {
            return Center(
              child: CircularProgressIndicator(
                color: AdminUi.progressAccent(context),
              ),
            );
          }
          if (snap.hasError) {
            return Center(child: Text('Error: ${snap.error}'));
          }
          if (!snap.hasData || !snap.data!.exists) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No se encontró el viaje $viajeId.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AdminUi.secondary(context)),
                ),
              ),
            );
          }
          final d = snap.data!.data() ?? <String, dynamic>{};
          final precio = _rd(d, 'precio');
          final comision = _rd(d, 'comision');
          final ganancia = _rd(d, 'gananciaTaxista');
          final metodo = _txt(d, 'metodoPago');
          final estadoPago = _txt(d, 'estadoPago');
          final estado = _txt(d, 'estado');
          final tipoServicio = _txt(d, 'tipoServicio');
          final bolaId =
              bolaPuebloId?.trim().isNotEmpty == true
                  ? bolaPuebloId!.trim()
                  : _txt(d, 'bolaPuebloId');

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              _sectionTitle(context, 'Ruta y estado'),
              _card(
                context,
                children: [
                  _row(context, 'Origen', _txt(d, 'origen')),
                  _row(context, 'Destino', _txt(d, 'destino')),
                  _row(context, 'Estado viaje', estado),
                  _row(context, 'Tipo servicio', tipoServicio),
                  if (bolaId != '—') _row(context, 'Bola ID', bolaId),
                ],
              ),
              const SizedBox(height: 16),
              _sectionTitle(context, 'Comisión (solo lectura)'),
              _card(
                context,
                children: [
                  _row(context, 'Precio acordado', FormatosMoneda.rd(precio)),
                  _row(context, 'Comisión RAI', FormatosMoneda.rd(comision)),
                  _row(
                    context,
                    'Ganancia conductor',
                    FormatosMoneda.rd(ganancia),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _sectionTitle(context, 'Pago (solo lectura)'),
              _card(
                context,
                children: [
                  _row(context, 'Método', metodo),
                  _row(context, 'Estado pago', estadoPago),
                  _row(
                    context,
                    'Efectivo confirmado conductor',
                    d['cobroEfectivoConfirmadoTaxista'] == true ? 'Sí' : 'No',
                  ),
                  _row(
                    context,
                    'Transferencia validada',
                    d['transferenciaValidada'] == true ? 'Sí' : 'No',
                  ),
                  _row(
                    context,
                    'AZUL / tarjeta',
                    _txt(d, 'estadoPagoAzul').replaceAll('—', _txt(d, 'azulEstado')),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'Para confirmar transferencias o pagos, usá el panel «Verificar pagos».',
                style: TextStyle(
                  color: AdminUi.muted(context),
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String t) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        t,
        style: TextStyle(
          color: AdminUi.onCard(context),
          fontWeight: FontWeight.w800,
          fontSize: 14,
        ),
      ),
    );
  }

  Widget _card(BuildContext context, {required List<Widget> children}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AdminUi.card(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AdminUi.borderSubtle(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(
              label,
              style: TextStyle(
                color: AdminUi.secondary(context),
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: AdminUi.onCard(context),
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}