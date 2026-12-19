import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flygo_nuevo/servicios/taxista_post_viaje_incidencia.dart';

/// Recuperación cuando el cierre post-viaje taxista no terminó (bloqueo recarga, etc.).
class TaxistaReciboPendiente {
  const TaxistaReciboPendiente({
    required this.viajeId,
    this.destino,
    this.cobroManualPendiente = false,
  });

  final String viajeId;
  final String? destino;

  /// Efectivo/transfer sin «Ya cobré» al marcar pendiente.
  final bool cobroManualPendiente;
}

class TaxistaReciboPendienteStore extends ChangeNotifier {
  TaxistaReciboPendienteStore._();

  static final TaxistaReciboPendienteStore instance =
      TaxistaReciboPendienteStore._();

  static const String _prefsQueueJson = 'rai_taxista_recibo_pendiente_queue_v1';
  static const String _prefsViajeIdLegacy =
      'rai_taxista_recibo_pendiente_viaje_id';
  static const String _prefsDestinoLegacy =
      'rai_taxista_recibo_pendiente_destino';

  final List<TaxistaReciboPendiente> _queue = <TaxistaReciboPendiente>[];
  bool _hydrated = false;

  /// El más antiguo pendiente (prioridad en banner / reintento).
  TaxistaReciboPendiente? get pending =>
      _queue.isEmpty ? null : _queue.first;

  int get pendingCount => _queue.length;

  List<TaxistaReciboPendiente> get pendingList =>
      List<TaxistaReciboPendiente>.unmodifiable(_queue);

  bool tienePendiente(String viajeId) {
    final String id = viajeId.trim();
    if (id.isEmpty) return false;
    return _queue.any((TaxistaReciboPendiente p) => p.viajeId == id);
  }

  Future<void> hydrate() async {
    if (_hydrated) return;
    _hydrated = true;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String raw = (prefs.getString(_prefsQueueJson) ?? '').trim();
      if (raw.isNotEmpty) {
        final dynamic decoded = jsonDecode(raw);
        if (decoded is List<dynamic>) {
          for (final dynamic item in decoded) {
            if (item is! Map<String, dynamic>) continue;
            final String id = (item['viajeId'] ?? '').toString().trim();
            if (id.isEmpty) continue;
            final String destino =
                (item['destino'] ?? '').toString().trim();
            final bool cobro = item['cobroManual'] == true ||
                (item['cobroManual'] ?? '').toString() == '1';
            _upsertInMemory(
              viajeId: id,
              destino: destino.isEmpty ? null : destino,
              cobroManualPendiente: cobro,
            );
          }
        }
      } else {
        final String legacyId =
            (prefs.getString(_prefsViajeIdLegacy) ?? '').trim();
        if (legacyId.isNotEmpty) {
          final String legacyDest =
              (prefs.getString(_prefsDestinoLegacy) ?? '').trim();
          _upsertInMemory(
            viajeId: legacyId,
            destino: legacyDest.isEmpty ? null : legacyDest,
          );
          await _persistQueue();
          await prefs.remove(_prefsViajeIdLegacy);
          await prefs.remove(_prefsDestinoLegacy);
        }
      }
      notifyListeners();
    } catch (e) {
      debugPrint('[TaxistaReciboPendiente] hydrate $e');
    }
  }

  void _upsertInMemory({
    required String viajeId,
    String? destino,
    bool cobroManualPendiente = false,
  }) {
    final int idx = _queue.indexWhere(
      (TaxistaReciboPendiente p) => p.viajeId == viajeId,
    );
    final String? dest =
        destino != null && destino.trim().isNotEmpty ? destino.trim() : null;
    if (idx >= 0) {
      final TaxistaReciboPendiente prev = _queue[idx];
      _queue[idx] = TaxistaReciboPendiente(
        viajeId: viajeId,
        destino: dest ?? prev.destino,
        cobroManualPendiente:
            cobroManualPendiente || prev.cobroManualPendiente,
      );
      return;
    }
    _queue.add(
      TaxistaReciboPendiente(
        viajeId: viajeId,
        destino: dest,
        cobroManualPendiente: cobroManualPendiente,
      ),
    );
  }

  Future<void> markPending({
    required String viajeId,
    String? destino,
    bool cobroManualPendiente = false,
  }) async {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    _upsertInMemory(
      viajeId: id,
      destino: destino,
      cobroManualPendiente: cobroManualPendiente,
    );
    notifyListeners();
    unawaited(_persistQueue());
    TaxistaPostViajeIncidencia.syncUsuarioActualEnSegundoPlano();
  }

  /// Tras «Ya cobré» o incidencia: quita bloqueo de aceptar otro viaje.
  Future<void> marcarCobroManualResuelto(String viajeId) async {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    final int idx = _queue.indexWhere(
      (TaxistaReciboPendiente p) => p.viajeId == id,
    );
    if (idx < 0) return;
    final TaxistaReciboPendiente prev = _queue[idx];
    if (!prev.cobroManualPendiente) return;
    _queue[idx] = TaxistaReciboPendiente(
      viajeId: prev.viajeId,
      destino: prev.destino,
      cobroManualPendiente: false,
    );
    notifyListeners();
    unawaited(_persistQueue());
    TaxistaPostViajeIncidencia.syncUsuarioActualEnSegundoPlano();
  }

  Future<void> clear({String? viajeId}) async {
    final String? filtro = viajeId?.trim();
    if (filtro != null && filtro.isNotEmpty) {
      _queue.removeWhere(
        (TaxistaReciboPendiente p) => p.viajeId == filtro,
      );
    } else {
      _queue.clear();
    }
    notifyListeners();
    unawaited(_persistQueue());
    TaxistaPostViajeIncidencia.syncUsuarioActualEnSegundoPlano();
  }

  static Future<void> _persistQueue() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<Map<String, dynamic>> payload = instance._queue
          .map(
            (TaxistaReciboPendiente p) => <String, dynamic>{
              'viajeId': p.viajeId,
              if (p.destino != null && p.destino!.isNotEmpty)
                'destino': p.destino!,
              if (p.cobroManualPendiente) 'cobroManual': true,
            },
          )
          .toList();
      if (payload.isEmpty) {
        await prefs.remove(_prefsQueueJson);
        return;
      }
      await prefs.setString(_prefsQueueJson, jsonEncode(payload));
    } catch (e) {
      debugPrint('[TaxistaReciboPendiente] persist $e');
    }
  }
}