import 'package:flutter/material.dart';

import 'package:flygo_nuevo/widgets/cliente/cliente_sheet_map_pointer_gate.dart';
import 'package:flygo_nuevo/widgets/cliente_viaje_sheet_policy.dart';

/// Mapa a pantalla completa + sheet inferior con gate de puntero en el mapa.
class ClienteMapDraggableSheetScaffold extends StatelessWidget {
  const ClienteMapDraggableSheetScaffold({
    super.key,
    required this.mapGate,
    required this.map,
    required this.sheetController,
    required this.sheetBuilder,
    this.mapOverlays = const <Widget>[],
    this.minChildSize = ClienteViajeSheetPolicy.kMinNormal,
    this.initialChildSize = ClienteViajeSheetPolicy.kInicialFase,
    this.maxChildSize = ClienteViajeSheetPolicy.kMax,
    this.snapSizes,
    this.onSheetExtentChanged,
  });

  final ClienteSheetMapPointerGate mapGate;
  final Widget map;
  final DraggableScrollableController sheetController;
  final Widget Function(BuildContext context, ScrollController scrollController)
      sheetBuilder;

  final List<Widget> mapOverlays;

  final double minChildSize;
  final double initialChildSize;
  final double maxChildSize;
  final List<double>? snapSizes;
  final ValueChanged<double>? onSheetExtentChanged;

  @override
  Widget build(BuildContext context) {
    final List<double> snaps = snapSizes ??
        <double>[
          minChildSize,
          initialChildSize,
          ClienteViajeSheetPolicy.kAbordoSheetInicial,
          ClienteViajeSheetPolicy.kContenidoExpandido,
        ];

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(child: mapGate.wrapMap(map)),
        ...mapOverlays,
        NotificationListener<DraggableScrollableNotification>(
          onNotification: (DraggableScrollableNotification n) {
            if (n.extent != n.initialExtent) {
              mapGate.onSheetInteractionStart();
            }
            onSheetExtentChanged?.call(n.extent);
            return false;
          },
          child: DraggableScrollableSheet(
            controller: sheetController,
            expand: true,
            minChildSize: minChildSize,
            maxChildSize: maxChildSize,
            initialChildSize: initialChildSize,
            snap: true,
            snapAnimationDuration: ClienteViajeSheetPolicy.kSnapDuration,
            snapSizes: snaps,
            builder: (BuildContext sheetCtx, ScrollController scrollController) {
              return ClienteSheetScrollPointerListener(
                gate: mapGate,
                child: sheetBuilder(sheetCtx, scrollController),
              );
            },
          ),
        ),
      ],
    );
  }
}