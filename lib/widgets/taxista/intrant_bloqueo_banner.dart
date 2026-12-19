import 'package:flutter/material.dart';

import 'package:flygo_nuevo/pantallas/taxista/cumplimiento_intrant_screen.dart';
import 'package:flygo_nuevo/servicios/intrant_taxista_service.dart';

/// Banner INTRANT en pool taxista (NT 001-2021).
///
/// - `intrantCumple === true` → no muestra nada.
/// - `intrantBloqueoActivo === false` y no cumple → amarillo (informativo).
/// - `intrantBloqueoActivo === true` y no cumple → rojo (bloqueo operativo en aceptar).
class IntrantBloqueoBanner extends StatelessWidget {
  const IntrantBloqueoBanner({
    super.key,
    required this.userData,
    required this.intrantBloqueoActivo,
  });

  final Map<String, dynamic>? userData;
  final bool intrantBloqueoActivo;

  @override
  Widget build(BuildContext context) {
    if (IntrantTaxistaService.intrantCumple(userData)) {
      return const SizedBox.shrink();
    }

    final bloqueo = intrantBloqueoActivo;
    final Color bg;
    final Color fg;
    final IconData icon;
    final String titulo;
    final String subtitulo;

    if (bloqueo) {
      bg = Colors.red.shade900.withValues(alpha: 0.92);
      fg = Colors.white;
      icon = Icons.block;
      titulo = 'Cumplimiento INTRANT obligatorio';
      subtitulo =
          'No puedes aceptar viajes hasta completar y aprobar tu expediente.';
    } else {
      bg = Colors.amber.shade800.withValues(alpha: 0.95);
      fg = Colors.black87;
      icon = Icons.warning_amber_rounded;
      titulo = 'Completa tu expediente INTRANT';
      subtitulo =
          'Por ahora puedes aceptar viajes; sube tu carné y documentos para evitar bloqueos futuros.';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const CumplimientoIntrantScreen(),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: fg, size: 26),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        style: TextStyle(
                          color: fg,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitulo,
                        style: TextStyle(color: fg, fontSize: 12.5, height: 1.25),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        IntrantTaxistaService.estadoRevisionLabel(userData),
                        style: TextStyle(
                          color: fg.withValues(alpha: 0.85),
                          fontSize: 11.5,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: fg),
              ],
            ),
          ),
        ),
      ),
    );
  }
}