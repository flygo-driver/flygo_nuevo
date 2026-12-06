import 'package:flutter/material.dart';

import 'package:flygo_nuevo/legal/terms_data.dart';
import 'package:flygo_nuevo/widgets/rai_app_bar.dart';

/// Lectura de términos v2.0 (misma fuente que [TermsPolicyScreen], sin flujo de aceptación).
class TerminosCondicionesPage extends StatelessWidget {
  const TerminosCondicionesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: const RaiAppBar(
        title: 'Términos y Condiciones',
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              color: cs.surfaceContainerHighest,
              child: Text(
                'Versión $kTermsVersion · Última actualización: $kTermsLastUpdate\n'
                'Operador: OPEN ASK SERVICE, S.R.L. · RNC 1-32-01176-7',
                style: TextStyle(
                  color: cs.onSurface.withValues(alpha: 0.75),
                  height: 1.35,
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: SelectableText(
                  kTermsFullText,
                  style: TextStyle(
                    color: cs.onSurface,
                    height: 1.5,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}