import 'package:flutter/material.dart';

/// Salida «inicio» en onboarding conductor: conserva sesión y re-evalúa [TaxistaEntry].
abstract final class TaxistaOnboardingNav {
  TaxistaOnboardingNav._();

  static void volverAlInicioOperativo(BuildContext context) {
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pushNamedAndRemoveUntil(
      '/taxista_entry',
      (Route<dynamic> route) => false,
    );
  }

  static void continuarTrasOnboarding(BuildContext context) {
    volverAlInicioOperativo(context);
  }
}