import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flygo_nuevo/widgets/cliente/cliente_evidencia_presenter.dart';

/// Acción paralela al PIN: no altera verificación ni inicio del viaje.
class EvidenciaSeguridadPinButton extends StatefulWidget {
  const EvidenciaSeguridadPinButton({
    super.key,
    required this.viajeId,
    this.compact = false,
  });

  final String viajeId;
  final bool compact;

  @override
  State<EvidenciaSeguridadPinButton> createState() =>
      _EvidenciaSeguridadPinButtonState();
}

class _EvidenciaSeguridadPinButtonState extends State<EvidenciaSeguridadPinButton> {
  bool _abriendo = false;

  Future<void> _abrir(BuildContext context) async {
    final id = widget.viajeId.trim();
    if (id.isEmpty || _abriendo) return;
    setState(() => _abriendo = true);
    try {
      await ClienteEvidenciaPresenter.abrirModalConFallback(
        context: context,
        viajeId: id,
      );
    } finally {
      if (mounted) setState(() => _abriendo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = SizedBox(
      width: double.infinity,
      height: widget.compact ? 48 : 54,
      child: FilledButton.icon(
        onPressed: _abriendo ? null : () => unawaited(_abrir(context)),
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFFFFB300),
          foregroundColor: const Color(0xFF1A1200),
          disabledBackgroundColor: Colors.white12,
          disabledForegroundColor: Colors.white38,
          padding: EdgeInsets.symmetric(
            vertical: widget.compact ? 10 : 12,
            horizontal: widget.compact ? 12 : 16,
          ),
          textStyle: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: widget.compact ? 13 : 15,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: _abriendo
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.shield_outlined, size: 20),
        label: Text(
          _abriendo
              ? 'Abriendo…'
              : (widget.compact
                  ? 'Reportar evidencia'
                  : 'Reportar / Grabar evidencia'),
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: widget.compact ? 13 : 15,
          ),
        ),
      ),
    );
    return child;
  }
}