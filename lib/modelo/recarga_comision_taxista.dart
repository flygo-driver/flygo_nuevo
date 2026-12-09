import 'package:cloud_firestore/cloud_firestore.dart';

/// Solicitud de recarga por comisión de viajes en efectivo (comprobante + monto).
class RecargaComisionTaxista {
  final String id;
  final String uidTaxista;
  final String nombreTaxista;
  final double comisionPendienteAlEnviar;
  final double saldoPrepagoAlEnviar;
  final double montoDeclaradoRd;
  final double? montoElegidoRd;
  final String? paqueteRecarga;
  final String comprobanteUrl;
  final String metodoPago;
  final String estado;
  final DateTime? createdAt;
  final String? notaAdmin;
  final String? azulOrderId;
  final String? encf;
  final String? urlPdf;
  /// Concepto único en transferencia (RAI-R-…); conciliación admin.
  final String referenciaDeposito;

  const RecargaComisionTaxista({
    required this.id,
    required this.uidTaxista,
    required this.nombreTaxista,
    required this.comisionPendienteAlEnviar,
    required this.saldoPrepagoAlEnviar,
    required this.montoDeclaradoRd,
    this.montoElegidoRd,
    this.paqueteRecarga,
    required this.comprobanteUrl,
    required this.metodoPago,
    required this.estado,
    this.createdAt,
    this.notaAdmin,
    this.azulOrderId,
    this.encf,
    this.urlPdf,
    this.referenciaDeposito = '',
  });

  static RecargaComisionTaxista fromDoc(
      DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? <String, dynamic>{};
    final created = m['createdAt'];
    return RecargaComisionTaxista(
      id: d.id,
      uidTaxista: (m['uidTaxista'] ?? '').toString(),
      nombreTaxista: (m['nombreTaxista'] ?? '').toString(),
      comisionPendienteAlEnviar: _asDouble(m['comisionPendienteAlEnviar']),
      saldoPrepagoAlEnviar: _asDouble(m['saldoPrepagoAlEnviar']),
      montoDeclaradoRd: _asDouble(m['montoDeclaradoRd']),
      montoElegidoRd:
          m['montoElegidoRd'] == null ? null : _asDouble(m['montoElegidoRd']),
      paqueteRecarga: m['paqueteRecarga']?.toString(),
      comprobanteUrl: (m['comprobanteUrl'] ?? '').toString(),
      metodoPago: (m['metodoPago'] ?? 'transferencia').toString(),
      estado: (m['estado'] ?? '').toString(),
      createdAt: created is Timestamp ? created.toDate() : null,
      notaAdmin: m['notaAdmin']?.toString(),
      azulOrderId: m['azulOrderId']?.toString(),
      encf: m['encf']?.toString(),
      urlPdf: (m['urlPdf'] ?? m['documentStampUrl'])?.toString(),
      referenciaDeposito: (m['referenciaDeposito'] ?? '').toString(),
    );
  }

  double get montoMostrarRd =>
      (montoElegidoRd != null && montoElegidoRd! > 0)
          ? montoElegidoRd!
          : montoDeclaradoRd;

  String get estadoLegible {
    switch (estado) {
      case 'pagado':
        return 'Aprobada';
      case 'rechazada':
        return 'Rechazada';
      case 'pendiente_verificacion':
        return 'Pendiente (transferencia)';
      case 'pendiente_pago_azul':
        return 'Pendiente (AZUL)';
      default:
        return estado.isEmpty ? '—' : estado;
    }
  }

  bool get tieneFacturaDgii {
    final e = (encf ?? '').trim();
    final u = (urlPdf ?? '').trim();
    return e.isNotEmpty && u.isNotEmpty;
  }

  static double _asDouble(dynamic v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0;
  }
}
