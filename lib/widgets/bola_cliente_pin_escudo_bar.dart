import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flygo_nuevo/pantallas/comun/bola_pueblo_visual.dart';
import 'package:flygo_nuevo/widgets/cliente/evidencia_seguridad_pin_button.dart';

/// PIN de abordo + escudo de evidencia (mismo flujo RAI, scoped a viaje espejo Bola).
class BolaClientePinEscudoBar extends StatelessWidget {
  const BolaClientePinEscudoBar({
    super.key,
    required this.codigoBola,
    required this.codigoVerificado,
    required this.viajeEspejoId,
    this.compact = false,
  });

  final String codigoBola;
  final bool codigoVerificado;
  final String viajeEspejoId;
  final bool compact;

  static bool codigoValido(String raw) =>
      raw.replaceAll(RegExp(r'\D'), '').length == 6;

  @override
  Widget build(BuildContext context) {
    final c = BolaPuebloColors.of(context);
    final String digits = codigoBola.replaceAll(RegExp(r'\D'), '');
    final bool mostrarPin = codigoValido(codigoBola) && !codigoVerificado;
    final String vid = viajeEspejoId.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (mostrarPin) ...[
          Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  BolaPuebloTheme.accent.withValues(alpha: 0.22),
                  c.surfaceRaised.withValues(alpha: 0.5),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: BolaPuebloTheme.accent.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.shield_rounded,
                        color: BolaPuebloTheme.accent, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Código único de abordo',
                      style: TextStyle(
                        color: c.onSurface,
                        fontWeight: FontWeight.w800,
                        fontSize: compact ? 13 : 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SelectableText(
                  digits,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: c.onSurface,
                    fontSize: compact ? 30 : 34,
                    letterSpacing: 8,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Dictá este PIN al conductor para iniciar el viaje.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: c.onMuted,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: digits));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      BolaPuebloTheme.snack(context, 'PIN copiado'),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('Copiar PIN'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (vid.isNotEmpty)
          EvidenciaSeguridadPinButton(viajeId: vid, compact: compact),
      ],
    );
  }
}