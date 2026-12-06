import 'package:flutter/material.dart';

/// CTA principal azul (posición y estilo unificados en flujos cliente).
class ClienteViajeCtaPrimary extends StatelessWidget {
  const ClienteViajeCtaPrimary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expanded = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool expanded;

  static const Color kAzulRai = Color(0xFF1565C0);
  static const Color kAzulRaiDisabled = Color(0xFF5C7FA8);

  @override
  Widget build(BuildContext context) {
    final Widget btn = FilledButton(
      onPressed: loading ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: kAzulRai,
        disabledBackgroundColor: kAzulRaiDisabled,
        foregroundColor: Colors.white,
        disabledForegroundColor: Colors.white70,
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
      ),
      child: loading
          ? const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : icon != null
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 22),
                    const SizedBox(width: 8),
                    Text(label),
                  ],
                )
              : Text(label),
    );

    if (!expanded) return btn;
    return SizedBox(width: double.infinity, child: btn);
  }
}