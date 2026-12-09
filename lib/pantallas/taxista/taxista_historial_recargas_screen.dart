import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:flygo_nuevo/modelo/recarga_comision_taxista.dart';
import 'package:flygo_nuevo/servicios/pagos_taxista_repo.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';
import 'package:flygo_nuevo/widgets/rai_app_bar.dart';

class TaxistaHistorialRecargasScreen extends StatelessWidget {
  const TaxistaHistorialRecargasScreen({super.key});

  Future<void> _abrirPdf(BuildContext context, String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enlace de factura inválido')),
      );
      return;
    }
    if (!await canLaunchUrl(uri)) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir la factura PDF')),
      );
      return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final String uid = (FirebaseAuth.instance.currentUser?.uid ?? '').trim();
    final DateFormat fechaFmt = DateFormat('dd/MM/yyyy HH:mm', 'es');

    return Scaffold(
      appBar: const RaiAppBar(title: 'Historial de recargas'),
      body: uid.isEmpty
          ? const Center(child: Text('Inicia sesión como taxista'))
          : StreamBuilder<List<RecargaComisionTaxista>>(
              stream: PagosTaxistaRepo.streamRecargasComisionPorTaxista(uid),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return Center(child: Text('Error: ${snap.error}'));
                }
                final list = snap.data ?? const <RecargaComisionTaxista>[];
                if (list.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Aún no tienes recargas registradas.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final r = list[i];
                    final fecha = r.createdAt != null
                        ? fechaFmt.format(r.createdAt!.toLocal())
                        : '—';
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              FormatosMoneda.rd(r.montoMostrarRd),
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 4),
                            Text('Fecha: $fecha'),
                            Text('Estado: ${r.estadoLegible}'),
                            if (r.referenciaDeposito.trim().isNotEmpty)
                              Text('Referencia: ${r.referenciaDeposito.trim()}'),
                            if ((r.metodoPago).isNotEmpty)
                              Text('Método: ${r.metodoPago}'),
                            if ((r.notaAdmin ?? '').trim().isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Nota admin: ${r.notaAdmin}',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                            if (r.tieneFacturaDgii) ...[
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    _abrirPdf(context, r.urlPdf!.trim()),
                                icon: const Icon(Icons.picture_as_pdf_outlined),
                                label: Text(
                                  'Ver factura DGII (PDF) · ${r.encf}',
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}