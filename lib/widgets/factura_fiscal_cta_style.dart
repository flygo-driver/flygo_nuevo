import 'package:flutter/material.dart';

import 'package:flygo_nuevo/widgets/rai_driver_ui.dart';

/// Texto e íconos sobre el verde RAI (modo claro y oscuro).
const Color kFacturaFiscalCtaForeground = Color(0xFF111827);

/// CTA verde de factura fiscal: alto contraste (no blanco sobre verde claro).
ButtonStyle facturaFiscalVerdeCtaStyle(BuildContext context) {
  final ColorScheme cs = Theme.of(context).colorScheme;
  final bool isDark = Theme.of(context).brightness == Brightness.dark;
  final Color fondo = isDark ? RaiDriverColors.neon : cs.primary;
  return FilledButton.styleFrom(
    backgroundColor: fondo,
    disabledBackgroundColor: fondo.withValues(alpha: 0.5),
    foregroundColor: kFacturaFiscalCtaForeground,
    disabledForegroundColor: kFacturaFiscalCtaForeground.withValues(alpha: 0.55),
    minimumSize: const Size.fromHeight(48),
    textStyle: const TextStyle(
      fontWeight: FontWeight.w700,
      letterSpacing: 0.1,
    ),
  );
}