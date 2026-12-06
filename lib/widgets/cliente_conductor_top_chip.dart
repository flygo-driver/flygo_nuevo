import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// Barra superior compacta: conductor asignado + datos en vivo (estilo Uber).
class ClienteConductorAsignadoTopChip extends StatelessWidget {
  const ClienteConductorAsignadoTopChip({
    super.key,
    required this.uidTaxista,
    required this.nombreFallback,
    this.placaFallback = '',
    this.vehiculoFallback = '',
    this.etaTitulo,
    this.subtitulo,
    this.enVivo = true,
    this.onTap,
    this.onLlamar,
    this.onChat,
  });

  final String uidTaxista;
  final String nombreFallback;
  final String placaFallback;
  final String vehiculoFallback;
  final String? etaTitulo;
  final String? subtitulo;
  final bool enVivo;
  final VoidCallback? onTap;
  final VoidCallback? onLlamar;
  final VoidCallback? onChat;

  @override
  Widget build(BuildContext context) {
    if (uidTaxista.trim().isEmpty) return const SizedBox.shrink();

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

        final String vehiculo = vehiculoFallback.trim().isNotEmpty
            ? vehiculoFallback.trim()
            : <String>[
                (tx['tipoVehiculo'] ?? '').toString().trim(),
                (tx['marca'] ?? tx['vehiculoMarca'] ?? '').toString().trim(),
                (tx['modelo'] ?? tx['vehiculoModelo'] ?? '').toString().trim(),
              ].where((s) => s.isNotEmpty).join(' · ');

        final String? fotoUrl = tx['fotoUrl']?.toString().trim();

        final String lineaEta = etaTitulo?.trim().isNotEmpty == true
            ? etaTitulo!.trim()
            : (subtitulo?.trim().isNotEmpty == true
                ? subtitulo!.trim()
                : 'Conductor en camino hacia ti');

        return Material(
          color: Colors.black.withValues(alpha: 0.92),
          elevation: 10,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF49F18B).withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'TE ACEPTÓ',
                          style: TextStyle(
                            color: Color(0xFF49F18B),
                            fontWeight: FontWeight.w900,
                            fontSize: 10.5,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (enVivo)
                        const Text(
                          'En vivo',
                          style: TextStyle(
                            color: Colors.white70,
                            fontWeight: FontWeight.w700,
                            fontSize: 11.5,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: Colors.white12,
                            backgroundImage:
                                fotoUrl != null && fotoUrl.isNotEmpty
                                    ? NetworkImage(fotoUrl)
                                    : null,
                            child: fotoUrl == null || fotoUrl.isEmpty
                                ? const Icon(Icons.person_rounded,
                                    color: Colors.white70)
                                : null,
                          ),
                          if (enVivo)
                            Positioned(
                              right: -1,
                              bottom: -1,
                              child: Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF49F18B),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.black,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              nombre,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                            if (placa.isNotEmpty || vehiculo.isNotEmpty)
                              Text(
                                <String>[
                                  if (placa.isNotEmpty) placa,
                                  if (vehiculo.isNotEmpty) vehiculo,
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12.5,
                                ),
                              ),
                            const SizedBox(height: 2),
                            Text(
                              lineaEta,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF49F18B),
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                                height: 1.25,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.local_taxi_rounded,
                        color: Color(0xFF49F18B),
                        size: 26,
                      ),
                    ],
                  ),
                  if (onLlamar != null || onChat != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (onLlamar != null)
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: onLlamar,
                              icon: const Icon(Icons.phone_rounded, size: 18),
                              label: const Text('Llamar'),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF49F18B),
                                foregroundColor: Colors.black,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                textStyle: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        if (onLlamar != null && onChat != null)
                          const SizedBox(width: 8),
                        if (onChat != null)
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: onChat,
                              icon: const Icon(Icons.chat_rounded, size: 18),
                              label: const Text('Escribir'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white38),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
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
          ),
        );
      },
    );
  }
}
