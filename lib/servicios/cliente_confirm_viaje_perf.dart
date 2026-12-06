import 'package:flutter/foundation.dart';

/// Tiempos del flujo confirmar → viaje en curso (solo debug; filtrá `CONFIRM_PERF` en logcat).
abstract final class ClienteConfirmViajePerf {
  ClienteConfirmViajePerf._();

  static final Stopwatch _sw = Stopwatch();
  static int _ultimoMs = 0;
  static bool _activo = false;

  static void iniciar() {
    if (!kDebugMode) return;
    _sw
      ..reset()
      ..start();
    _ultimoMs = 0;
    _activo = true;
    debugPrint('[CONFIRM_PERF] ▶ inicio');
  }

  static void marca(String etapa) {
    if (!kDebugMode || !_activo) return;
    final int total = _sw.elapsedMilliseconds;
    final int delta = total - _ultimoMs;
    _ultimoMs = total;
    debugPrint('[CONFIRM_PERF]   $etapa +${delta}ms (Σ ${total}ms)');
  }

  static void cerrar({String? nota}) {
    if (!kDebugMode || !_activo) return;
    _activo = false;
    final int total = _sw.elapsedMilliseconds;
    debugPrint(
      '[CONFIRM_PERF] ◼ fin Σ ${total}ms'
      '${nota != null && nota.isNotEmpty ? ' — $nota' : ''}',
    );
    _sw.stop();
  }
}