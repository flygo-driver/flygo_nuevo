import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Cabecera fija en fase **a bordo + PIN**: nombre, placa grande, código y llamada.
class ClienteAbordoPinHeroBar extends StatelessWidget {
  const ClienteAbordoPinHeroBar({
    super.key,
    required this.uidTaxista,
    required this.nombreFallback,
    this.placaFallback = '',
    required this.codigoVerificacion,
    this.pinCargando = false,
    this.esMotor = false,
    this.onLlamar,
    this.onChat,
    this.onWhatsApp,
  });

  final String uidTaxista;
  final String nombreFallback;
  final String placaFallback;
  final String codigoVerificacion;
  final bool pinCargando;
  final bool esMotor;
  final VoidCallback? onLlamar;
  final VoidCallback? onChat;
  final VoidCallback? onWhatsApp;

  @override
  Widget build(BuildContext context) {
    if (uidTaxista.trim().isEmpty) return const SizedBox.shrink();

    final Color accent =
        esMotor ? const Color(0xFFFF5A00) : const Color(0xFF49F18B);
    final String pin = codigoVerificacion.replaceAll(RegExp(r'\D'), '');
    final bool tienePin = pin.length == 6;

    final DocumentReference<Map<String, dynamic>> taxistaRef =
        FirebaseFirestore.instance.collection('usuarios').doc(uidTaxista.trim());

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: taxistaRef.snapshots(),
      builder: (context, snap) {
        final Map<String, dynamic> tx = (snap.hasData && snap.data!.exists)
            ? (snap.data!.data() ?? const <String, dynamic>{})
            : const <String, dynamic>{};

        final String nombre = nombreFallback.trim().isNotEmpty
            ? nombreFallback.trim()
            : (tx['nombre'] ?? tx['displayName'] ?? 'Tu conductor')
                .toString()
                .trim();

        final String placa = placaFallback.trim().isNotEmpty
            ? placaFallback.trim()
            : (tx['placa'] ?? '').toString().trim();

        final String? fotoUrl = tx['fotoUrl']?.toString().trim();

        return Material(
          color: Colors.black.withValues(alpha: 0.94),
          elevation: 12,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'ESTÁS A BORDO',
                        style: TextStyle(
                          color: accent,
                          fontWeight: FontWeight.w900,
                          fontSize: 11,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const Spacer(),
                    const Text(
                      'Dicta el PIN al conductor',
                      style: TextStyle(
                        color: Colors.white60,
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: Colors.white12,
                      backgroundImage:
                          fotoUrl != null && fotoUrl.isNotEmpty
                              ? NetworkImage(fotoUrl)
                              : null,
                      child: fotoUrl == null || fotoUrl.isEmpty
                          ? const Icon(Icons.person_rounded,
                              color: Colors.white70, size: 28)
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            nombre,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 20,
                              height: 1.1,
                            ),
                          ),
                          if (placa.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                placa.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.black,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 22,
                                  letterSpacing: 2.2,
                                  height: 1.05,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                  decoration: BoxDecoration(
                    color: esMotor
                        ? const Color(0xFF3A1E0C)
                        : const Color(0xFF1A1330),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: accent, width: 1.8),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.pin_rounded, color: accent, size: 28),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const Text(
                              'Tu PIN',
                              style: TextStyle(
                                color: Colors.white70,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              pinCargando || !tienePin
                                  ? 'Generando…'
                                  : pin,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize:
                                    pinCargando || !tienePin ? 16 : 34,
                                fontWeight: FontWeight.w900,
                                letterSpacing:
                                    pinCargando || !tienePin ? 0 : 10,
                                height: 1.05,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (tienePin && !pinCargando)
                        IconButton(
                          tooltip: 'Copiar PIN',
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: pin));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('PIN copiado.')),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded,
                              color: Colors.white70),
                        ),
                    ],
                  ),
                ),
                if (onLlamar != null ||
                    onChat != null ||
                    onWhatsApp != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      if (onLlamar != null)
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            onPressed: onLlamar,
                            icon: const Icon(Icons.phone_rounded, size: 22),
                            label: const Text('Llamar'),
                            style: FilledButton.styleFrom(
                              backgroundColor: accent,
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              textStyle: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ),
                      if (onLlamar != null &&
                          (onWhatsApp != null || onChat != null))
                        const SizedBox(width: 8),
                      if (onWhatsApp != null)
                        Expanded(
                          child: OutlinedButton(
                            onPressed: onWhatsApp,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white38),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            child: const Icon(Icons.chat_bubble_outline_rounded,
                                size: 22),
                          ),
                        ),
                      if (onWhatsApp != null && onChat != null)
                        const SizedBox(width: 8),
                      if (onChat != null)
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: onChat,
                            icon: const Icon(Icons.chat_rounded, size: 20),
                            label: const Text('Chat'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white38),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              textStyle: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}