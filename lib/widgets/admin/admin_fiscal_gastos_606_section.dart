import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:flygo_nuevo/pantallas/admin/admin_ui_theme.dart';
import 'package:flygo_nuevo/servicios/gastos_fiscales_admin_service.dart';
import 'package:flygo_nuevo/servicios/gastos_fiscales_repo.dart';
import 'package:flygo_nuevo/utils/fiscal_gastos_validacion.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';

/// Formulario y lista gastos Formato 606 (adjunto fiscal obligatorio).
class AdminFiscalGastos606Section extends StatefulWidget {
  const AdminFiscalGastos606Section({super.key, required this.mes});

  final DateTime mes;

  @override
  State<AdminFiscalGastos606Section> createState() =>
      _AdminFiscalGastos606SectionState();
}

class _AdminFiscalGastos606SectionState extends State<AdminFiscalGastos606Section> {
  final _rnc = TextEditingController();
  final _razon = TextEditingController();
  final _ncf = TextEditingController();
  final _concepto = TextEditingController();
  final _base = TextEditingController();
  final _itbis = TextEditingController();
  DateTime _fecha = DateTime.now();
  bool _guardando = false;
  bool _zipEnCurso = false;

  PlatformFile? _adjunto;
  String? _adjuntoContentType;

  @override
  void dispose() {
    _rnc.dispose();
    _razon.dispose();
    _ncf.dispose();
    _concepto.dispose();
    _base.dispose();
    _itbis.dispose();
    super.dispose();
  }

  void _calcItbisDesdeBase() {
    final b = double.tryParse(_base.text.replaceAll(',', '.'));
    if (b == null) return;
    _itbis.text = (b * 0.18).toStringAsFixed(2);
  }

  Future<void> _elegirAdjunto() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf', 'xml'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final f = result.files.single;
    if (f.bytes == null || f.bytes!.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo leer el archivo.')),
      );
      return;
    }
    final ct = _contentTypeDesdeNombre(f.name, f.extension);
    setState(() {
      _adjunto = f;
      _adjuntoContentType = ct;
    });
  }

  String _contentTypeDesdeNombre(String name, String? extHint) {
    final lower = name.toLowerCase();
    final ext = (extHint ?? '').toLowerCase();
    if (lower.endsWith('.pdf') || ext == 'pdf') {
      return 'application/pdf';
    }
    if (lower.endsWith('.png') || ext == 'png') {
      return 'image/png';
    }
    if (lower.endsWith('.xml') || ext == 'xml') {
      return 'application/xml';
    }
    return 'image/jpeg';
  }

  String _extensionDesdeArchivo(PlatformFile f) {
    final name = f.name.toLowerCase();
    if (name.endsWith('.pdf')) return 'pdf';
    if (name.endsWith('.png')) return 'png';
    if (name.endsWith('.xml')) return 'xml';
    if (name.endsWith('.jpeg')) return 'jpg';
    if (name.endsWith('.jpg')) return 'jpg';
    final e = (f.extension ?? '').toLowerCase();
    if (e == 'jpeg') return 'jpg';
    return e.isNotEmpty ? e : 'jpg';
  }

  Future<void> _guardar() async {
    final base = double.tryParse(_base.text.replaceAll(',', '.'));
    final itbis = double.tryParse(_itbis.text.replaceAll(',', '.'));
    if (base == null || base <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Indica monto sin ITBIS')),
      );
      return;
    }
    final errRnc = FiscalGastosValidacion.errorRncOCedula(_rnc.text);
    if (errRnc != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errRnc)));
      return;
    }
    final errNcf = FiscalGastosValidacion.errorNcf(_ncf.text);
    if (errNcf != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errNcf)));
      return;
    }
    if (_adjunto == null || _adjunto!.bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Adjunto obligatorio: foto, PDF o XML del comprobante fiscal.',
          ),
        ),
      );
      return;
    }

    setState(() => _guardando = true);
    try {
      final ext = _extensionDesdeArchivo(_adjunto!);
      final fileName = GastosFiscalesAdminService.nombreAdjunto(
        fecha: _fecha,
        rnc: _rnc.text,
        ncf: _ncf.text,
        ext: ext,
      );
      final path = GastosFiscalesAdminService.storagePath(
        anio: _fecha.year,
        fileName: fileName,
      );
      await GastosFiscalesAdminService.subirAdjunto(
        bytes: _adjunto!.bytes!,
        storagePath: path,
        contentType: _adjuntoContentType ?? 'application/octet-stream',
      );
      await GastosFiscalesAdminService.registrarConAdjunto(
        fecha: _fecha,
        rncProveedor: _rnc.text,
        razonSocial: _razon.text,
        ncfGasto: _ncf.text,
        concepto: _concepto.text,
        montoSinItbis: base,
        itbisPagado: itbis ?? (base * 0.18),
        adjuntoStoragePath: path,
        adjuntoFileName: fileName,
        adjuntoContentType: _adjuntoContentType ?? 'application/octet-stream',
      );
      if (!mounted) return;
      _ncf.clear();
      _concepto.clear();
      _base.clear();
      _itbis.clear();
      setState(() {
        _adjunto = null;
        _adjuntoContentType = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gasto registrado con comprobante')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _descargarZipMes() async {
    setState(() => _zipEnCurso = true);
    try {
      final url = await GastosFiscalesAdminService.descargarZipMes(
        anio: widget.mes.year,
        mes: widget.mes.month,
      );
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ZIP listo: $url')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ZIP: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _zipEnCurso = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Gastos operativos · Formato 606',
          style: TextStyle(
            color: AdminUi.onCard(context),
            fontWeight: FontWeight.w800,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Cada gasto exige comprobante (JPG, PNG, PDF o XML). '
          'Conservación mínima 10 años en almacenamiento.',
          style: TextStyle(
            color: AdminUi.secondary(context),
            fontSize: 12,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  firstDate: DateTime(2024),
                  lastDate: DateTime(2030),
                  initialDate: _fecha,
                );
                if (d != null) setState(() => _fecha = d);
              },
              icon: const Icon(Icons.calendar_today, size: 18),
              label: Text(DateFormat('dd/MM/yyyy').format(_fecha)),
            ),
            OutlinedButton.icon(
              onPressed: _zipEnCurso ? null : _descargarZipMes,
              icon: _zipEnCurso
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.folder_zip_outlined, size: 18),
              label: const Text('ZIP comprobantes del mes'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _rnc,
          decoration: const InputDecoration(
            labelText: 'RNC proveedor (9) o cédula (11)',
          ),
        ),
        TextField(
          controller: _razon,
          decoration: const InputDecoration(labelText: 'Razón social'),
        ),
        TextField(
          controller: _ncf,
          decoration: const InputDecoration(
            labelText: 'NCF del gasto (serie B 11 / e-NCF E 13)',
          ),
        ),
        TextField(
          controller: _concepto,
          decoration: const InputDecoration(
            labelText: 'Concepto (Firebase, Maps, publicidad…)',
          ),
        ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _base,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Monto sin ITBIS'),
                onChanged: (_) => _calcItbisDesdeBase(),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _itbis,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'ITBIS pagado 18%'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _guardando ? null : _elegirAdjunto,
          icon: const Icon(Icons.attach_file),
          label: Text(
            _adjunto == null
                ? 'Adjuntar comprobante fiscal *'
                : _adjunto!.name,
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _guardando ? null : _guardar,
          icon: _guardando
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined),
          label: const Text('Registrar gasto'),
        ),
        const SizedBox(height: 16),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: GastosFiscalesRepo.streamTodos(),
          builder: (context, snap) {
            final docs = (snap.data?.docs ?? const [])
                .where((d) => GastosFiscalesRepo.enMes(
                      d.data()['fecha'] as Timestamp?,
                      widget.mes,
                    ))
                .toList();
            if (docs.isEmpty) {
              return Text(
                'Sin gastos en este mes.',
                style: TextStyle(color: AdminUi.secondary(context)),
              );
            }
            return Column(
              children: docs.map((doc) {
                final g = doc.data();
                final base = (g['montoSinItbis'] as num?)?.toDouble() ?? 0;
                final tieneAdj =
                    (g['adjuntoStoragePath'] ?? '').toString().isNotEmpty;
                return Card(
                  color: AdminUi.card(context),
                  child: ListTile(
                    title: Text(
                      (g['concepto'] ?? '').toString(),
                      style: TextStyle(
                        color: AdminUi.onCard(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${g['razonSocial'] ?? ''} · NCF ${g['ncfGasto'] ?? ''}'
                      '${tieneAdj ? '' : ' · sin adjunto (legado)'}',
                      style: TextStyle(
                        color: AdminUi.secondary(context),
                        fontSize: 12,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          FormatosMoneda.rd(base),
                          style: TextStyle(
                            color: cs.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Eliminar',
                          onPressed: () =>
                              GastosFiscalesRepo.eliminar(doc.id),
                          icon: const Icon(Icons.delete_outline, size: 20),
                        ),
                      ],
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