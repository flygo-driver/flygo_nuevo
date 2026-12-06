import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:flygo_nuevo/utils/fiscal_contable_kpis.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';
/// Vista de cierre mensual para imprimir / PDF.
class AdminFiscalCierrePrintScreen extends StatelessWidget {
  const AdminFiscalCierrePrintScreen({
    super.key,
    required this.mes,
    required this.resumen,
  });

  final DateTime mes;
  final FiscalContableResumen resumen;

  Future<void> _imprimirPdf(BuildContext context) async {
    final String periodo = DateFormat('MMMM yyyy', 'es').format(mes);
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.letter,
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'OPEN ASK SERVICE S.R.L. · RAI DRIVER',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text('RNC 1-32-01176-7 · República Dominicana'),
            pw.SizedBox(height: 8),
            pw.Text(
              'Cierre fiscal-contable — $periodo',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 16),
            _pdfLine('GMV viajes (informativo)', resumen.gmvViajes),
            _pdfLine('Ingreso real RAI (base − NC)', resumen.ingresoRealBase),
            _pdfLine('ITBIS facturado 18%', resumen.itbisFacturado),
            _pdfLine(
              'Comisión pasarela AZUL (~3.5%)',
              resumen.comisionAzulEstimada,
              nota: FiscalContableResumen.leyendaEstimadoValidarExtractoAzul,
            ),
            _pdfLine(
              'Retención ITBIS 2% tarjetas (Norma 08-04)',
              resumen.retencionItbis2PctTarjeta,
              nota: FiscalContableResumen.leyendaEstimadoValidarExtractoAzul,
            ),
            _pdfLine('ITBIS gastos 606', resumen.itbisGastos606),
            pw.Divider(),
            _pdfLine('Saldo a apartar DGII', resumen.saldoApartarDgii, bold: true),
            _pdfLine('Ganancia neta operativa', resumen.gananciaNetaOperativa, bold: true),
          ],
        ),
      ),
    );
    await Printing.layoutPdf(onLayout: (format) async => doc.save());
  }

  pw.Widget _pdfLine(String label, double v, {bool bold = false, String? nota}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 6),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Expanded(
                child: pw.Text(
                  label,
                  style: pw.TextStyle(fontWeight: bold ? pw.FontWeight.bold : null),
                ),
              ),
              pw.Text('RD\$ ${v.toStringAsFixed(2)}'),
            ],
          ),
          if (nota != null)
            pw.Text(
              nota,
              style: pw.TextStyle(fontSize: 8, fontStyle: pw.FontStyle.italic),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final periodo = DateFormat('MMMM yyyy', 'es').format(mes);
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text('Cierre $periodo'),
        actions: [
          IconButton(
            tooltip: 'Imprimir / PDF',
            onPressed: () => _imprimirPdf(context),
            icon: const Icon(Icons.print),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text(
            'OPEN ASK SERVICE S.R.L.',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const Text('RAI DRIVER · e-CF Pronesoft / DGII'),
          const SizedBox(height: 16),
          _line('GMV viajes (informativo)', resumen.gmvViajes),
          _line('Ingreso real RAI', resumen.ingresoRealBase),
          _line('ITBIS 18% cobrado', resumen.itbisFacturado),
          _line('Notas crédito (base)', resumen.baseNotasCredito),
          _line(
            'Comisión pasarela AZUL (~3.5%)',
            resumen.comisionAzulEstimada,
            nota: FiscalContableResumen.leyendaEstimadoValidarExtractoAzul,
          ),
          _line(
            'Retención ITBIS 2% tarjetas (Norma 08-04)',
            resumen.retencionItbis2PctTarjeta,
            nota: FiscalContableResumen.leyendaEstimadoValidarExtractoAzul,
          ),
          _line('ITBIS gastos 606', resumen.itbisGastos606),
          const Divider(height: 32),
          _line('Saldo a apartar DGII', resumen.saldoApartarDgii, highlight: true),
          _line('Ganancia neta operativa', resumen.gananciaNetaOperativa, highlight: true),
          const SizedBox(height: 24),
          Text(
            'Fórmula DGII: ITBIS cobrado − ITBIS NC − ret. 2% tarjetas − ITBIS 606.',
            style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _line(String l, double v, {bool highlight = false, String? nota}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text(l)),
              Text(
                FormatosMoneda.rd(v),
                style: TextStyle(
                  fontWeight: highlight ? FontWeight.w900 : FontWeight.w600,
                  color: highlight ? const Color(0xFF1B5E20) : null,
                ),
              ),
            ],
          ),
          if (nota != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                nota,
                style: TextStyle(
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                  color: Colors.grey.shade700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}