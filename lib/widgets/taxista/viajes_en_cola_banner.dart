import 'package:flutter/material.dart';

import 'package:flygo_nuevo/design_system/rai_ds_colors.dart';
import 'package:flygo_nuevo/servicios/viajes_en_cola_policy.dart';
import 'package:flygo_nuevo/utils/formato_distancia_cercania.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';

/// Banner flotante + bottom sheet solo lectura (Fase A).
class ViajesEnColaTaxistaBanner extends StatelessWidget {
  const ViajesEnColaTaxistaBanner({
    super.key,
    required this.host,
    required this.escuchaActiva,
    required this.destinoEtiqueta,
  });

  final ViajesEnColaUiHost host;
  final ValueNotifier<bool> escuchaActiva;
  final ValueNotifier<String> destinoEtiqueta;

  void _abrirLista(BuildContext context) {
    final List<ViajeCandidatoCola> lista = host.viajesEnColaCercanos;
    if (lista.isEmpty) return;
    final String destLabel = destinoEtiqueta.value.trim();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0B1220),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext ctx) {
        final double maxH = MediaQuery.sizeOf(ctx).height * 0.55;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxH),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Cerca de tu destino',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (destLabel.isNotEmpty)
                        Text(
                          destLabel,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.65),
                            fontSize: 13,
                          ),
                        ),
                    ],
                  ),
                ),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    itemCount: lista.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (BuildContext context, int i) {
                      final ViajeCandidatoCola v = lista[i];
                      final double metros = v.distanciaKmDesdeDestino * 1000;
                      final String distTxt =
                          FormatoDistanciaCercania.pickupCercaDeDestinoActual(
                        metros,
                        destinoActual: destLabel,
                      );
                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.1),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              distTxt,
                              style: const TextStyle(
                                color: RaiDsColors.teal,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              v.origen.isNotEmpty ? v.origen : 'Origen',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '→ ${v.destino.isNotEmpty ? v.destino : 'Destino'}',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.72),
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              FormatosMoneda.rd(v.precio),
                              style: const TextStyle(
                                color: Colors.greenAccent,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Terminá el viaje actual para poder aceptar.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 10),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white12,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Listo'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        host,
        escuchaActiva,
        destinoEtiqueta,
      ]),
      builder: (BuildContext context, Widget? _) {
        if (!escuchaActiva.value) return const SizedBox.shrink();
        if (host.modoViajesEnCola != ModoViajeEnCola.viajeActivoConCercanos) {
          return const SizedBox.shrink();
        }
        final int n = host.viajesEnColaCount;
        if (n <= 0) return const SizedBox.shrink();

        return Positioned(
          left: 12,
          right: 12,
          bottom: 116,
          child: Material(
            elevation: 10,
            borderRadius: BorderRadius.circular(14),
            color: const Color(0xE6101620),
            child: InkWell(
              onTap: () => _abrirLista(context),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: RaiDsColors.teal.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.near_me_rounded,
                      color: RaiDsColors.teal,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        n == 1
                            ? 'Hay 1 viaje cerca de tu destino. Ver lista'
                            : 'Hay $n viajes cerca de tu destino. Ver lista',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white.withValues(alpha: 0.65),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}