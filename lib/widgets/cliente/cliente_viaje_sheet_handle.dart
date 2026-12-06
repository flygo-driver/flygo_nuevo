import 'package:flutter/material.dart';

import 'package:flygo_nuevo/widgets/cliente_viaje_sheet_policy.dart';

/// Handle estándar del bottom sheet (viaje en curso, turismo, multi, motor).
class ClienteViajeSheetHandle extends StatelessWidget {
  const ClienteViajeSheetHandle({
    super.key,
    this.mostrarHintDeslizar = true,
    this.hint,
    this.dark = true,
  });

  final bool mostrarHintDeslizar;
  final String? hint;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final Color bar =
        dark ? Colors.white24 : const Color(0xFFD0D5DD);
  final Color hintColor =
        dark ? Colors.white.withValues(alpha: 0.45) : const Color(0xFF667085);

    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: ClienteViajeSheetPolicy.kHandleDragOvershoot + 32,
              height: 5,
              decoration: BoxDecoration(
                color: bar,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          if (mostrarHintDeslizar) ...[
            const SizedBox(height: 6),
            Text(
              hint ?? 'Deslizá la tarjeta desde la barrita gris',
              textAlign: TextAlign.center,
              style: TextStyle(color: hintColor, fontSize: 11, height: 1.3),
            ),
          ],
        ],
      ),
    );
  }
}