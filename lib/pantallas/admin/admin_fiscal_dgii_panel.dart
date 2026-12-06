import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flygo_nuevo/pantallas/admin/admin_fiscal_cierre_print.dart';
import 'package:flygo_nuevo/servicios/admin_fiscal_dgii_service.dart';
import 'package:flygo_nuevo/servicios/gastos_fiscales_repo.dart';
import 'package:flygo_nuevo/utils/fiscal_contable_kpis.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';
import 'package:flygo_nuevo/widgets/admin/admin_fiscal_gastos_606_section.dart';
import 'package:flygo_nuevo/widgets/admin_app_bar.dart';
import 'package:flygo_nuevo/widgets/admin_drawer.dart';
import 'package:flygo_nuevo/widgets/admin_guia_uso.dart';
import 'admin_ui_theme.dart';

/// Centro contable ADN: Pronosoft + KPIs + 606 + exportación contador.
class AdminFiscalDgiiPanel extends StatefulWidget {
  const AdminFiscalDgiiPanel({super.key});

  @override
  State<AdminFiscalDgiiPanel> createState() => _AdminFiscalDgiiPanelState();
}

class _AdminFiscalDgiiPanelState extends State<AdminFiscalDgiiPanel>
    with SingleTickerProviderStateMixin {
  bool? _esAdmin;
  DateTime _mes = DateTime(DateTime.now().year, DateTime.now().month);
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    _validarAdmin();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _validarAdmin() async {
    final User? u = FirebaseAuth.instance.currentUser;
    if (u == null) {
      if (mounted) setState(() => _esAdmin = false);
      return;
    }
    final snap = await FirebaseFirestore.instance
        .collection('usuarios')
        .doc(u.uid)
        .get();
    final rol = (snap.data()?['rol'] ?? '').toString().toLowerCase();
    if (mounted) {
      setState(() => _esAdmin = rol == 'admin' || rol == 'administrador');
    }
  }

  static DateTime _asDate(dynamic v) {
    if (v is Timestamp) return v.toDate();
    if (v is DateTime) return v;
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  static double _num(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse('$v') ?? 0;
  }

  static String _tipoEcf(Map<String, dynamic> d) {
    final t = (d['fiscalTipoEcf'] ?? '').toString();
    if (t.isNotEmpty) return t;
    final encf = (d['encf'] ?? '').toString().toUpperCase();
    if (encf.contains('E31')) return 'E31';
    if (encf.contains('E32')) return 'E32';
    final nc = (d['notaCreditoEncf'] ?? '').toString();
    if (nc.isNotEmpty) return 'E34';
    if ((d['rncFiscal'] ?? '').toString().replaceAll(RegExp(r'\D'), '').length >= 9) {
      return 'E31';
    }
    return 'E32';
  }

  static bool _enMesViaje(Map<String, dynamic> d, DateTime mes) {
    final ts = _asDate(
      d['fiscalV2ProcesadoEn'] ?? d['finalizadoEn'] ?? d['completadoEn'],
    );
    return ts.year == mes.year && ts.month == mes.month;
  }

  static bool _enMesCompletado(Map<String, dynamic> d, DateTime mes) {
    final ts = _asDate(d['finalizadoEn'] ?? d['completadoEn']);
    return ts.year == mes.year && ts.month == mes.month;
  }

  static String _csvEscape(String v) {
    final s = v.replaceAll('"', '""');
    if (s.contains(',') || s.contains('"') || s.contains('\n')) {
      return '"$s"';
    }
    return s;
  }

  String _buildCsv607(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    final buf = StringBuffer(
      'Fecha_Comprobante,Viaje_ID,Tipo_eCF,eNCF,eNCF_Modificado,'
      'RNC_Cedula_Cliente,Monto_Facturado_Sin_ITBIS,ITBIS_Facturado_18,'
      'Total_Facturado,Retencion_ITBIS_2pct_Est,Codigo_Seguridad,Enlace_PDF_DGII\n',
    );
    for (final doc in docs) {
      final d = doc.data();
      final encf = (d['encf'] ?? '').toString();
      if (encf.isEmpty) continue;
      final nc = (d['notaCreditoEncf'] ?? '').toString();
      final base = _num(d['fiscalV2ComisionApp']);
      final itbis = _num(d['fiscalV2Itbis']);
      final total = base + itbis;
      final fecha = DateFormat('yyyy-MM-dd').format(
        _asDate(d['fiscalV2ProcesadoEn'] ?? d['finalizadoEn']),
      );
      final rnc = (d['rncFiscal'] ?? '').toString();
      final tipo = _tipoEcf(d);
      final ret2 = nc.isEmpty && tipo != 'E34' ? (itbis * 0.02) : 0.0;
      buf.writeln(
        [
          _csvEscape(fecha),
          _csvEscape(doc.id),
          _csvEscape(nc.isNotEmpty ? 'E34' : tipo),
          _csvEscape(nc.isNotEmpty ? nc : encf),
          _csvEscape(nc.isNotEmpty ? encf : ''),
          _csvEscape(tipo == 'E31' ? rnc : ''),
          base.toStringAsFixed(2),
          itbis.toStringAsFixed(2),
          total.toStringAsFixed(2),
          ret2.toStringAsFixed(2),
          _csvEscape((d['securityCode'] ?? d['notaCreditoSecurityCode'] ?? '')
              .toString()),
          _csvEscape((d['urlPdf'] ?? d['notaCreditoUrlPdf'] ?? '').toString()),
        ].join(','),
      );
    }
    return buf.toString();
  }

  String _buildCsv606(List<Map<String, dynamic>> gastos) {
    final buf = StringBuffer(
      'Fecha,RNC_Proveedor,Razon_Social,NCF_Gasto,Concepto,'
      'Monto_Sin_ITBIS,ITBIS_Pagado,Total\n',
    );
    for (final g in gastos) {
      final base = _num(g['montoSinItbis']);
      final itbis = _num(g['itbisPagado']);
      buf.writeln(
        [
          _csvEscape(
            DateFormat('yyyy-MM-dd').format(_asDate(g['fecha'])),
          ),
          _csvEscape((g['rncProveedor'] ?? '').toString()),
          _csvEscape((g['razonSocial'] ?? '').toString()),
          _csvEscape((g['ncfGasto'] ?? '').toString()),
          _csvEscape((g['concepto'] ?? '').toString()),
          base.toStringAsFixed(2),
          itbis.toStringAsFixed(2),
          (base + itbis).toStringAsFixed(2),
        ].join(','),
      );
    }
    return buf.toString();
  }

  Future<void> _compartirArchivosContador(
    String csv607,
    String csv606,
    String periodo,
  ) async {
    final stamp = DateFormat('yyyy-MM').format(_mes);
    await Share.shareXFiles(
      <XFile>[
        XFile.fromData(
          utf8.encode(csv607),
          name: 'rai-607-$stamp.csv',
          mimeType: 'text/csv',
        ),
        XFile.fromData(
          utf8.encode(csv606),
          name: 'rai-606-$stamp.csv',
          mimeType: 'text/csv',
        ),
      ],
      subject: 'RAI contable $periodo',
      text: '607 ventas + 606 gastos — OPEN ASK SERVICE S.R.L.',
    );
  }

  Future<void> _reemitir(String viajeId) async {
    try {
      final res = await AdminFiscalDgiiService.reemitirFiscalViaje(viajeId: viajeId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Resultado: ${res['encf'] ?? res['fiscalV2ErrorMensaje']}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error reemisión: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _notaCredito(String viajeId) async {
    final motivoCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nota de crédito E34'),
        content: TextField(
          controller: motivoCtrl,
          decoration: const InputDecoration(labelText: 'Motivo'),
          maxLines: 2,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Emitir E34')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await AdminFiscalDgiiService.emitirNotaCreditoViaje(
        viajeId: viajeId,
        motivo: motivoCtrl.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nota de crédito emitida')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error E34: $e'), backgroundColor: Colors.red),
      );
    }
    motivoCtrl.dispose();
  }

  Widget _kpiCard(
    String title,
    String value, {
    String? formula,
    String? nota,
    bool alert = false,
  }) {
    return Card(
      color: AdminUi.card(context),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: TextStyle(color: AdminUi.secondary(context), fontSize: 12)),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                color: alert ? Colors.redAccent : AdminUi.onCard(context),
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
            if (nota != null) ...[
              const SizedBox(height: 4),
              Text(
                nota,
                style: TextStyle(
                  color: AdminUi.secondary(context),
                  fontSize: 10,
                  fontStyle: FontStyle.italic,
                  height: 1.25,
                ),
              ),
            ],
            if (formula != null) ...[
              const SizedBox(height: 4),
              Text(formula, style: TextStyle(color: AdminUi.secondary(context), fontSize: 10)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _resumenEjecutivo(FiscalContableResumen r, String periodo) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Resumen ejecutivo contable',
          style: TextStyle(
            color: AdminUi.onCard(context),
            fontWeight: FontWeight.w800,
            fontSize: 17,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'GMV = dinero de pasajeros (choferes). Ingreso real = comisiones RAI facturadas.',
          style: TextStyle(color: AdminUi.secondary(context), fontSize: 12, height: 1.35),
        ),
        const SizedBox(height: 12),
        _kpiCard('GMV viajes (informativo)', FormatosMoneda.rd(r.gmvViajes)),
        _kpiCard(
          'Ingreso real RAI (base − NC)',
          FormatosMoneda.rd(r.ingresoRealBase),
        ),
        _kpiCard('ITBIS 18% cobrado', FormatosMoneda.rd(r.itbisFacturado)),
        _kpiCard(
          'Comisión pasarela AZUL (~3.5%)',
          FormatosMoneda.rd(r.comisionAzulEstimada),
          nota: FiscalContableResumen.leyendaEstimadoValidarExtractoAzul,
        ),
        _kpiCard(
          'Retención ITBIS 2% tarjetas (Norma 08-04)',
          FormatosMoneda.rd(r.retencionItbis2PctTarjeta),
          nota: FiscalContableResumen.leyendaEstimadoValidarExtractoAzul,
        ),
        _kpiCard(
          '🏛️ Saldo a apartar DGII',
          FormatosMoneda.rd(r.saldoApartarDgii),
          formula: 'ITBIS cobrado − NC − ret. 2% − ITBIS 606',
        ),
        _kpiCard(
          '✅ Ganancia neta operativa',
          FormatosMoneda.rd(r.gananciaNetaOperativa),
          formula: 'Ingreso real − AZUL − gastos base 606',
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: r.resumenWhatsApp(periodo)));
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Resumen copiado para WhatsApp')),
                );
              },
              icon: const Icon(Icons.chat_outlined),
              label: const Text('Copiar resumen WhatsApp'),
            ),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AdminFiscalCierrePrintScreen(
                      mes: _mes,
                      resumen: r,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.print_outlined),
              label: const Text('Imprimir / PDF mensual'),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_esAdmin == null) {
      return Scaffold(
        backgroundColor: AdminUi.scaffold(context),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_esAdmin != true) {
      return Scaffold(
        backgroundColor: AdminUi.scaffold(context),
        appBar: const AdminAppBar(title: 'Fiscal DGII', guiaId: AdminGuiaIds.auditoria),
        body: const Center(child: Text('Solo administradores')),
      );
    }

    final periodo = DateFormat('MMMM yyyy', 'es').format(_mes);

    return Scaffold(
      backgroundColor: AdminUi.scaffold(context),
      drawer: const AdminDrawer(),
      appBar: AdminAppBar(
        title: 'Contador ADN · DGII',
        guiaId: AdminGuiaIds.auditoria,
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Resumen'),
            Tab(text: 'Gastos 606'),
            Tab(text: 'e-CF / Errores'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Mes anterior',
            onPressed: () => setState(() => _mes = DateTime(_mes.year, _mes.month - 1)),
            icon: const Icon(Icons.chevron_left),
          ),
          Center(
            child: Text(
              periodo,
              style: TextStyle(
                color: AdminUi.onCard(context),
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Mes siguiente',
            onPressed: () => setState(() => _mes = DateTime(_mes.year, _mes.month + 1)),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('viajes')
            .where('fiscalV2Procesado', isEqualTo: true)
            .orderBy('fiscalV2ProcesadoEn', descending: true)
            .limit(500)
            .snapshots(),
        builder: (context, emitidosSnap) {
          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('viajes')
                .where('completado', isEqualTo: true)
                .orderBy('finalizadoEn', descending: true)
                .limit(500)
                .snapshots(),
            builder: (context, completadosSnap) {
              return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('viajes')
                    .where('fiscalV2Error', isEqualTo: true)
                    .limit(120)
                    .snapshots(),
                builder: (context, errorSnap) {
                  return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: GastosFiscalesRepo.streamTodos(),
                    builder: (context, gastosSnap) {
                      final emitidos = emitidosSnap.data?.docs ?? const [];
                      final completados = completadosSnap.data?.docs ?? const [];
                      final errores = errorSnap.data?.docs ?? const [];
                      final mesFiscal = emitidos
                          .where((d) => _enMesViaje(d.data(), _mes))
                          .toList();
                      final mesCompletados = completados
                          .where((d) => _enMesCompletado(d.data(), _mes))
                          .map((d) => d.data())
                          .toList();
                      final gastosMes = (gastosSnap.data?.docs ?? const [])
                          .where((d) => GastosFiscalesRepo.enMes(
                                d.data()['fecha'] as Timestamp?,
                                _mes,
                              ))
                          .map((d) => d.data())
                          .toList();

                      final resumen = FiscalContableResumen.calcular(
                        viajesFiscalMes: mesFiscal.map((d) => d.data()).toList(),
                        viajesCompletadosMes: mesCompletados,
                        gastosMes: gastosMes,
                      );

                      final csv607 = _buildCsv607(mesFiscal);
                      final csv606 = _buildCsv606(gastosMes);

                      return TabBarView(
                        controller: _tabs,
                        children: [
                          _resumenEjecutivo(resumen, periodo),
                          ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              AdminFiscalGastos606Section(mes: _mes),
                            ],
                          ),
                          ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              _kpiCard(
                                'Errores fiscales activos',
                                '${errores.length}',
                                alert: errores.isNotEmpty,
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                children: [
                                  FilledButton.icon(
                                    onPressed: mesFiscal.isEmpty && gastosMes.isEmpty
                                        ? null
                                        : () => unawaited(
                                              _compartirArchivosContador(
                                                csv607,
                                                csv606,
                                                periodo,
                                              ),
                                            ),
                                    icon: const Icon(Icons.download_outlined),
                                    label: const Text('Descargar CSV 607+606'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: mesFiscal.isEmpty
                                        ? null
                                        : () async {
                                            await Clipboard.setData(
                                              ClipboardData(text: csv607),
                                            );
                                            if (!context.mounted) return;
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(content: Text('607 copiado')),
                                            );
                                          },
                                    icon: const Icon(Icons.content_copy),
                                    label: const Text('Copiar 607'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              ...errores.map((doc) {
                                final d = doc.data();
                                return Card(
                                  color: AdminUi.card(context),
                                  child: ListTile(
                                    title: Text(doc.id.substring(0, 12)),
                                    subtitle: Text(
                                      '${d['fiscalV2ErrorMensaje']} · intentos ${d['fiscalV2Intentos'] ?? 0}',
                                      maxLines: 3,
                                    ),
                                    trailing: FilledButton(
                                      onPressed: () => unawaited(_reemitir(doc.id)),
                                      child: const Text('Reemitir'),
                                    ),
                                  ),
                                );
                              }),
                              const SizedBox(height: 12),
                              ...mesFiscal.take(60).map((doc) {
                                final d = doc.data();
                                final nc = (d['notaCreditoEncf'] ?? '').toString();
                                return Card(
                                  color: AdminUi.card(context),
                                  child: ListTile(
                                    title: Text('${d['encf']} · ${FormatosMoneda.rd(_num(d['fiscalV2ComisionApp']))}'),
                                    subtitle: Text(doc.id),
                                    trailing: nc.isEmpty
                                        ? TextButton(
                                            onPressed: () => unawaited(_notaCredito(doc.id)),
                                            child: const Text('E34'),
                                          )
                                        : Text(nc, style: const TextStyle(fontSize: 10)),
                                  ),
                                );
                              }),
                            ],
                          ),
                        ],
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}