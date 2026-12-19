import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:flygo_nuevo/config/soporte_config.dart';

class SoporteService {
  SoporteService._();

  static String generarMensajeSoporte({
    required String userId,
    required String rol,
    String? problema,
  }) {
    final p = (problema ?? '').trim();
    final descripcion = p.isEmpty ? '(sin describir en la app)' : p;
    return 'Hola equipo RAI Driver,\n\n'
        'Necesito ayuda con:\n'
        '$descripcion\n\n'
        '---\n'
        'UID: ${userId.isEmpty ? "(no disponible)" : userId}\n'
        'Rol: ${rol.isEmpty ? "(desconocido)" : rol}\n'
        'Enviado desde la app móvil.';
  }

  static String generarAsuntoEmail({
    required String rol,
    String? userId,
  }) {
    final uid = (userId ?? '').trim();
    final uidCorto = uid.length > 8 ? '${uid.substring(0, 8)}…' : uid;
    final r = rol.isEmpty ? 'usuario' : rol;
    if (uidCorto.isEmpty) return 'Soporte RAI Driver · $r';
    return 'Soporte RAI Driver · $r · $uidCorto';
  }

  static Future<void> abrirWhatsApp({
    required String mensaje,
    BuildContext? context,
  }) async {
    final texto = Uri.encodeComponent(mensaje.trim());
    const numero = SoporteConfig.soporteWhatsAppE164;

    final messenger = context != null
        ? ScaffoldMessenger.maybeOf(context)
        : null;

    final waScheme = Uri.parse('whatsapp://send?phone=$numero&text=$texto');
    if (await canLaunchUrl(waScheme)) {
      final ok = await launchUrl(waScheme);
      if (ok) return;
    }

    final waWeb = Uri.parse('https://wa.me/$numero?text=$texto');
    final okWeb = await launchUrl(waWeb, mode: LaunchMode.externalApplication);
    if (okWeb) return;

  _mostrarAlternativasConMessenger(
      messenger,
      'No se pudo abrir WhatsApp. Prueba correo o llamada.',
    );
  }

  static Future<void> abrirEmail({
    required String asunto,
    required String cuerpo,
    BuildContext? context,
  }) async {
    final uri = Uri.parse(
      'mailto:${SoporteConfig.soporteEmail}'
      '?subject=${Uri.encodeComponent(asunto)}'
      '&body=${Uri.encodeComponent(cuerpo)}',
    );
    final messenger = context != null
        ? ScaffoldMessenger.maybeOf(context)
        : null;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok) {
      _mostrarAlternativasConMessenger(
        messenger,
        'No se pudo abrir el cliente de correo.',
      );
    }
  }

  static Future<void> abrirLlamada({BuildContext? context}) async {
    final messenger = context != null
        ? ScaffoldMessenger.maybeOf(context)
        : null;
    final uri = Uri.parse('tel:${SoporteConfig.soporteTelefonoUri}');
    final ok = await launchUrl(uri, mode: LaunchMode.platformDefault);
    if (!ok) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('No se pudo iniciar la llamada.')),
      );
    }
  }

  static void _mostrarAlternativasConMessenger(
    ScaffoldMessengerState? messenger,
    String mensaje,
  ) {
    messenger?.showSnackBar(
      SnackBar(content: Text(mensaje)),
    );
  }
}