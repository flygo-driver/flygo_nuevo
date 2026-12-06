import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flygo_nuevo/pantallas/chat/chat_screen.dart';
import 'package:flygo_nuevo/servicios/chat_repo.dart';

/// Navegación unificada al chat de viaje (cliente, taxista, corporativo, turismo).
class ChatViajeNav {
  ChatViajeNav._();

  static Future<void> abrir({
    required BuildContext context,
    required String miUid,
    required String otroUid,
    required String otroNombre,
    String? viajeId,
    Set<String>? participantesExtra,
    bool tituloCompacto = false,
  }) async {
    final mi = miUid.trim();
    final otro = otroUid.trim();
    final v = (viajeId ?? '').trim();
    if (mi.isEmpty) {
      _snack(context, 'Iniciá sesión para usar el chat.');
      return;
    }
    if (otro.isEmpty) {
      _snack(context, 'No hay otro participante para este chat.');
      return;
    }

    // No bloquear la navegación: [ChatScreen] prepara en paralelo (con atajo por viajeId).
    if (v.isNotEmpty) {
      unawaited(
        ChatRepo.prepareViajeChat(
          viajeId: v,
          uidA: mi,
          uidB: otro,
          participantesExtra: participantesExtra,
        ).timeout(const Duration(seconds: 12)),
      );
    }

    if (!context.mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(
          otroUid: otro,
          otroNombre: otroNombre,
          viajeId: v.isEmpty ? null : v,
          tituloCompacto: tituloCompacto,
        ),
      ),
    );
  }

  static void _snack(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}
