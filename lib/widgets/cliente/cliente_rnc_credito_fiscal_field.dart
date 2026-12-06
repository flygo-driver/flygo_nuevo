import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// RNC opcional para e-CF (E31) al confirmar un viaje.
class ClienteRncCreditoFiscalField extends StatelessWidget {
  const ClienteRncCreditoFiscalField({
    super.key,
    required this.controller,
    this.fondoOscuro = true,
    this.onChanged,
  });

  final TextEditingController controller;
  final bool fondoOscuro;
  final ValueChanged<String>? onChanged;

  /// Normaliza dígitos; null si vacío; lanza [FormatException] si inválido.
  static String? normalizadoOpcional(String? raw) {
    final String digits = (raw ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return null;
    if (digits.length < 9 || digits.length > 11) {
      throw const FormatException(
        'El RNC debe tener entre 9 y 11 dígitos.',
      );
    }
    return digits;
  }

  static String? mensajeErrorValidacion(String? raw) {
    try {
      normalizadoOpcional(raw);
      return null;
    } on FormatException catch (e) {
      return e.message;
    }
  }

  /// Camino crítico confirmar viaje → viaje en curso: **nunca bloquea**.
  /// Vacío o formato inválido → `null` (el viaje se crea igual).
  static String? paraCrearViajeSinBloquear(String? raw) {
    try {
      return normalizadoOpcional(raw);
    } on FormatException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final Color label = fondoOscuro ? Colors.white70 : cs.onSurfaceVariant;
    final Color fieldText = fondoOscuro ? Colors.white : cs.onSurface;
    final Color fill = fondoOscuro
        ? Colors.white.withValues(alpha: 0.06)
        : cs.surfaceContainerHighest.withValues(alpha: 0.5);

    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: <TextInputFormatter>[
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(11),
      ],
      onChanged: onChanged,
      style: TextStyle(color: fieldText, fontSize: 15),
      decoration: InputDecoration(
        labelText: 'RNC para crédito fiscal (opcional)',
        labelStyle: TextStyle(color: label, fontSize: 13),
        hintText: 'Ej. 123456789',
        hintStyle: TextStyle(color: label.withValues(alpha: 0.7)),
        filled: true,
        fillColor: fill,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: fondoOscuro
                ? Colors.white24
                : cs.outline.withValues(alpha: 0.35),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: fondoOscuro ? Colors.greenAccent : cs.primary,
            width: 1.5,
          ),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        isDense: true,
        helperText:
            'Vacío = comprobante de consumo (E32) al finalizar, en RD\$. '
            'Con RNC válido = factura crédito fiscal (E31). Opcional.',
        helperStyle: TextStyle(color: label, fontSize: 11.5, height: 1.3),
        helperMaxLines: 3,
      ),
    );
  }
}