import 'package:flutter/material.dart';

/// Tras elegir tipo de servicio, re-evaluar identidad y destino.
abstract final class ConductorOnboardingNav {
  ConductorOnboardingNav._();

  static void irAuthCheck(BuildContext context) {
    if (!context.mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/auth_check', (r) => false);
  }
}