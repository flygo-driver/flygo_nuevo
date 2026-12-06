import 'package:flutter/material.dart';

/// Bloquea toques al mapa mientras el usuario arrastra el sheet inferior
/// (misma regla que [ViajeEnCursoCliente]).
class ClienteSheetMapPointerGate {
  ClienteSheetMapPointerGate();

  final ValueNotifier<bool> blockMapPointers = ValueNotifier<bool>(false);

  void onSheetInteractionStart() {
    if (!blockMapPointers.value) blockMapPointers.value = true;
  }

  void onSheetInteractionEnd() {
    if (blockMapPointers.value) blockMapPointers.value = false;
  }

  Widget wrapMap(Widget map) {
    return ValueListenableBuilder<bool>(
      valueListenable: blockMapPointers,
      builder: (BuildContext context, bool block, Widget? child) {
        return IgnorePointer(ignoring: block, child: child);
      },
      child: map,
    );
  }

  void dispose() {
    blockMapPointers.dispose();
  }
}

/// Enlaza arrastre del [ListView] / sheet al gate del mapa.
class ClienteSheetScrollPointerListener extends StatelessWidget {
  const ClienteSheetScrollPointerListener({
    super.key,
    required this.gate,
    required this.child,
  });

  final ClienteSheetMapPointerGate gate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification n) {
        if (n is ScrollStartNotification && n.dragDetails != null) {
          gate.onSheetInteractionStart();
        } else if (n is ScrollEndNotification) {
          gate.onSheetInteractionEnd();
        }
        return false;
      },
      child: child,
    );
  }
}