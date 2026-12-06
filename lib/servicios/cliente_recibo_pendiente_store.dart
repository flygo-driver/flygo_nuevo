import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Recuperación cuando el cierre post-viaje no pudo leer/guardar en Firestore.
class ClienteReciboPendiente {
  const ClienteReciboPendiente({
    required this.viajeId,
    this.destino,
  });

  final String viajeId;
  final String? destino;
}

/// Un solo recibo pendiente (el más reciente).
class ClienteReciboPendienteStore extends ChangeNotifier {
  ClienteReciboPendienteStore._();

  static final ClienteReciboPendienteStore instance =
      ClienteReciboPendienteStore._();

  static const String _prefsViajeId = 'rai_cliente_recibo_pendiente_viaje_id';
  static const String _prefsDestino = 'rai_cliente_recibo_pendiente_destino';

  ClienteReciboPendiente? _pending;
  bool _hydrated = false;

  ClienteReciboPendiente? get pending => _pending;

  Future<void> hydrate() async {
    if (_hydrated) return;
    _hydrated = true;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String id = (prefs.getString(_prefsViajeId) ?? '').trim();
      if (id.isEmpty) return;
      final String destino = (prefs.getString(_prefsDestino) ?? '').trim();
      _pending = ClienteReciboPendiente(
        viajeId: id,
        destino: destino.isEmpty ? null : destino,
      );
      notifyListeners();
    } catch (e) {
      debugPrint('[ReciboPendiente] hydrate $e');
    }
  }

  Future<void> markPending({
    required String viajeId,
    String? destino,
  }) async {
    final String id = viajeId.trim();
    if (id.isEmpty) return;
    final String? dest = destino?.trim();
    _pending = ClienteReciboPendiente(
      viajeId: id,
      destino: dest != null && dest.isNotEmpty ? dest : _pending?.destino,
    );
    notifyListeners();
    unawaited(_persist(id, _pending?.destino));
  }

  Future<void> clear({String? viajeId}) async {
    final String? filtro = viajeId?.trim();
    if (filtro != null &&
        filtro.isNotEmpty &&
        _pending != null &&
        _pending!.viajeId != filtro) {
      return;
    }
    _pending = null;
    notifyListeners();
    unawaited(_clearPrefs());
  }

  static Future<void> _persist(String viajeId, String? destino) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsViajeId, viajeId);
      final String d = (destino ?? '').trim();
      if (d.isEmpty) {
        await prefs.remove(_prefsDestino);
      } else {
        await prefs.setString(_prefsDestino, d);
      }
    } catch (e) {
      debugPrint('[ReciboPendiente] persist $e');
    }
  }

  static Future<void> _clearPrefs() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsViajeId);
      await prefs.remove(_prefsDestino);
    } catch (e) {
      debugPrint('[ReciboPendiente] clear $e');
    }
  }
}
