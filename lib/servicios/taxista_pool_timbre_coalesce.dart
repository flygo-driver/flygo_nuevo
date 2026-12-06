import 'dart:async';

import 'package:flygo_nuevo/servicios/notification_service.dart';

/// Oferta nueva detectada en el stream del pool (antes de timbre).
class TaxistaPoolTimbreOferta {
  const TaxistaPoolTimbreOferta({
    required this.clave,
    required this.data,
    required this.titulo,
    required this.cuerpo,
  });

  final String clave;
  final Map<String, dynamic>? data;
  final String titulo;
  final String cuerpo;
}

/// Agrupa entradas al pool: **un timbre** por ráfaga aunque entren muchos viajes.
class TaxistaPoolTimbreCoalesce {
  TaxistaPoolTimbreCoalesce._();

  static final TaxistaPoolTimbreCoalesce instance = TaxistaPoolTimbreCoalesce._();

  static const Duration ventana = Duration(milliseconds: 520);

  Timer? _timer;
  final List<TaxistaPoolTimbreOferta> _cola = <TaxistaPoolTimbreOferta>[];

  Future<void> Function(
    TaxistaPoolTimbreOferta oferta, {
    required bool notificarBandeja,
  })? _onCadaOferta;

  void configurar({
    required Future<void> Function(
      TaxistaPoolTimbreOferta oferta, {
      required bool notificarBandeja,
    }) onCadaOferta,
  }) {
    _onCadaOferta = onCadaOferta;
  }

  void encolar(TaxistaPoolTimbreOferta oferta) {
    if (_cola.any((TaxistaPoolTimbreOferta e) => e.clave == oferta.clave)) {
      return;
    }
    _cola.add(oferta);
    _timer?.cancel();
    _timer = Timer(ventana, () {
      unawaited(_vaciar());
    });
  }

  void descartarPendientes() {
    _timer?.cancel();
    _timer = null;
    _cola.clear();
  }

  Future<void> _vaciar() async {
    _timer = null;
    if (_cola.isEmpty) return;

    final List<TaxistaPoolTimbreOferta> lote =
        List<TaxistaPoolTimbreOferta>.from(_cola);
    _cola.clear();

    await NotificationService.I.playPoolOfferSoundInApp();
    await NotificationService.I.vibratePoolOfferInApp();

    if (lote.length > 1) {
      final TaxistaPoolTimbreOferta primero = lote.first;
      final String origen = (primero.data?['origen'] ?? '').toString().trim();
      final String destino = (primero.data?['destino'] ?? '').toString().trim();
      final String ruta = origen.isNotEmpty && destino.isNotEmpty
          ? '$origen → $destino'
          : primero.cuerpo;
      await NotificationService.I.notifyNuevoViaje(
        viajeId:
            'pool_rafaga_${DateTime.now().millisecondsSinceEpoch ~/ 1000}',
        titulo: '${lote.length} viajes nuevos en el pool',
        cuerpo: lote.length <= 4
            ? ruta
            : '$ruta y ${lote.length - 1} más',
        skipSound: true,
      );
    }

    final Future<void> Function(
      TaxistaPoolTimbreOferta oferta, {
      required bool notificarBandeja,
    })? cb = _onCadaOferta;
    if (cb == null) return;
    final bool varios = lote.length > 1;
    for (final TaxistaPoolTimbreOferta o in lote) {
      await cb(o, notificarBandeja: !varios);
    }
  }
}