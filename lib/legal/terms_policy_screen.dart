import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/legal/legal_acceptance_service.dart';
import 'package:flygo_nuevo/legal/legal_urls.dart';
import 'package:flygo_nuevo/legal/terms_data.dart';
import 'package:flygo_nuevo/servicios/logout.dart';
import 'package:flygo_nuevo/widgets/rai_app_bar.dart';

class TermsPolicyScreen extends StatefulWidget {
  const TermsPolicyScreen({
    super.key,
    this.requireAcceptance = false,
    this.onAccepted,
  });

  final bool requireAcceptance;
  final VoidCallback? onAccepted;

  @override
  State<TermsPolicyScreen> createState() => _TermsPolicyScreenState();
}

class _TermsPolicyScreenState extends State<TermsPolicyScreen> {
  bool _accepted = false;
  bool _saving = false;

  Future<void> _acceptAndContinue() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    setState(() => _saving = true);
    try {
      // Si ya hay sesión, guardamos aceptación en backend.
      // Si aún no hay sesión (login), solo confirmamos localmente vía callback.
      if (uid != null) {
        await LegalAcceptanceService.saveAcceptance(uid: uid);
      }
      if (!mounted) return;
      // Siempre navegar desde esta pantalla: el callback suele apuntar a un
      // contexto ya desmontado (p. ej. AuthCheck reemplazado por pushAndRemoveUntil).
      if (widget.requireAcceptance) {
        Navigator.of(context).pushNamedAndRemoveUntil(
          '/auth_check',
          (route) => false,
        );
      } else {
        Navigator.of(context).maybePop();
      }
      widget.onAccepted?.call();
    } catch (e) {
      if (!mounted) return;
      final String msg = e is StateError && (e.message?.isNotEmpty ?? false)
          ? e.message!
          : 'No se pudo completar la aceptación en este momento. Inténtalo de nuevo.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: RaiAppBar(
        title: 'Términos y condiciones',
        centerTitle: true,
        showBackWhenCanPop: !widget.requireAcceptance,
        actions: widget.requireAcceptance
            ? [
                TextButton(
                  onPressed: _saving ? null : () => cerrarSesion(context),
                  child: const Text('Volver al inicio'),
                ),
              ]
            : null,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              color: cs.surfaceContainerHighest,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Versión $kTermsVersion · Última actualización: $kTermsLastUpdate',
                    style: TextStyle(color: cs.onSurface.withValues(alpha: 0.7)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'La política de privacidad es un documento aparte (enlace web abajo).',
                    style: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.65),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: () => abrirPoliticaPrivacidadWeb(context),
                        icon: const Icon(Icons.open_in_new, size: 16),
                        label: const Text('Privacidad (web)'),
                      ),
                      TextButton.icon(
                        onPressed: () => abrirTerminosWeb(context),
                        icon: const Icon(Icons.open_in_new, size: 16),
                        label: const Text('Términos (web)'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: SelectableText(
                  kTermsFullText,
                  style: TextStyle(color: cs.onSurface, height: 1.5),
                ),
              ),
            ),
            if (widget.requireAcceptance)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: cs.outline.withValues(alpha: 0.35)),
                  ),
                  color: cs.surface,
                ),
                child: Column(
                  children: [
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: cs.primary,
                      checkColor: cs.onSurface,
                      value: _accepted,
                      onChanged: (v) => setState(() => _accepted = v ?? false),
                      title: Text(
                        'Acepto los Términos y Condiciones de RAI DRIVER y la Política de Privacidad, operados por OPEN ASK SERVICE, S.R.L. (RNC 1-32-01176-7).',
                        style: TextStyle(color: cs.onSurface),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed:
                            (_accepted && !_saving) ? _acceptAndContinue : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: cs.primary,
                          foregroundColor: cs.onPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: Text(
                            _saving ? 'Guardando...' : 'Aceptar y continuar'),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
