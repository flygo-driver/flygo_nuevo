import 'package:flutter/material.dart';

/// Datos legales del emisor — OPEN ASK SERVICE, S.R.L. (comprobantes internos RAI).
class EmpresaEmisorLegal {
  EmpresaEmisorLegal._();

  static const String razonSocial = 'OPEN ASK SERVICE, S.R.L.';
  static const String marcaComercial = 'RAI DRIVER';
  static const String rnc = '1-32-01176-7';
  static const String registroMercantil = '161167SD';
  static const String direccionLinea =
      'Calle 23 Este, No. 39, Ens. Luperón, Santo Domingo, D.N.';

  static const String pieIntermediacionTecnologica =
      'AVISO LEGAL DE INTERMEDIACIÓN TECNOLÓGICA: OPEN ASK SERVICE, S.R.L., '
      'RNC 1-32-01176-7, Registro Mercantil núm. 161167SD, con domicilio en la '
      'Calle 23 Este, No. 39, Ens. Luperón, Santo Domingo, D.N., opera exclusivamente '
      'como una plataforma tecnológica de intermediación que conecta a usuarios con '
      'proveedores/conductores independientes. El servicio de transporte o entrega es '
      'prestado de manera directa, autónoma y bajo exclusiva responsabilidad del '
      'proveedor/conductor independiente. El presente comprobante fiscal ampara '
      'únicamente los cargos por concepto de comisión, uso de plataforma y servicios '
      'de intermediación tecnológica prestados por OPEN ASK SERVICE, S.R.L. Cuando el '
      'pago se procesa mediante pasarela electrónica (AZUL) o transferencia bancaria, '
      'la sociedad actúa únicamente como mandataria de cobro por cuenta y orden del '
      'proveedor independiente respecto a la tarifa del servicio principal.';
}

/// Encabezado obligatorio en comprobante de viaje (UI).
class FacturaEmisorLegalEncabezado extends StatelessWidget {
  const FacturaEmisorLegalEncabezado({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: cs.outline.withValues(alpha: isDark ? 0.35 : 0.45),
        ),
        color: isDark
            ? cs.surfaceContainerHigh.withValues(alpha: 0.5)
            : cs.surfaceContainerLowest,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            EmpresaEmisorLegal.razonSocial,
            style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            '${EmpresaEmisorLegal.marcaComercial} · RNC ${EmpresaEmisorLegal.rnc}',
            style: tt.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Registro Mercantil: ${EmpresaEmisorLegal.registroMercantil}',
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(
            EmpresaEmisorLegal.direccionLinea,
            style: tt.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

/// Pie legal (letra pequeña) en comprobante de viaje.
class FacturaEmisorLegalPie extends StatelessWidget {
  const FacturaEmisorLegalPie({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Text(
      EmpresaEmisorLegal.pieIntermediacionTecnologica,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            fontSize: 11,
            color: cs.onSurfaceVariant,
            height: 1.35,
          ),
    );
  }
}