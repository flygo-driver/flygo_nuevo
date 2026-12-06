import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/widgets/cliente_viaje_sheet_policy.dart';

/// Scroll del sheet de viaje cliente enlazado al [DraggableScrollableSheet].
class ClienteViajeSheetScrollHost extends StatefulWidget {
  const ClienteViajeSheetScrollHost({
    super.key,
    required this.contentSig,
    required this.scrollController,
    required this.bottomInset,
    required this.keyboardInset,
    required this.faseAbordoPin,
    required this.handle,
    required this.childrenBuilder,
    required this.onScrollDragStart,
    required this.onScrollDragEnd,
  });

  final String contentSig;
  final ScrollController scrollController;
  final double bottomInset;
  final double keyboardInset;
  final bool faseAbordoPin;
  final Widget handle;
  final List<Widget> Function() childrenBuilder;
  final VoidCallback onScrollDragStart;
  final VoidCallback onScrollDragEnd;

  @override
  State<ClienteViajeSheetScrollHost> createState() =>
      _ClienteViajeSheetScrollHostState();
}

class _ClienteViajeSheetScrollHostState
    extends State<ClienteViajeSheetScrollHost> {
  List<Widget>? _cachedChildren;
  String? _cachedSig;

  @override
  Widget build(BuildContext context) {
  if (_cachedSig != widget.contentSig || _cachedChildren == null) {
      _cachedSig = widget.contentSig;
      _cachedChildren = widget.childrenBuilder();
    }

    final double padBottom = (widget.faseAbordoPin ? 120 : 40) +
        widget.bottomInset +
        widget.keyboardInset;

    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification n) {
        if (n is ScrollStartNotification && n.dragDetails != null) {
          widget.onScrollDragStart();
        } else if (n is ScrollEndNotification) {
          widget.onScrollDragEnd();
        }
        return false;
      },
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          dragDevices: <PointerDeviceKind>{
            PointerDeviceKind.touch,
            PointerDeviceKind.mouse,
            PointerDeviceKind.trackpad,
            PointerDeviceKind.stylus,
          },
        ),
        child: ListView(
          controller: widget.scrollController,
          physics: ClienteViajeSheetPolicy.scrollPhysics,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(16, 0, 16, padBottom),
          children: <Widget>[
            widget.handle,
            ..._cachedChildren!,
            SizedBox(height: 48 + widget.bottomInset),
          ],
        ),
      ),
    );
  }
}