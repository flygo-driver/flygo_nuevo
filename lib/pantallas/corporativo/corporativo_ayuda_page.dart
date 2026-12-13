import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flygo_nuevo/pantallas/corporativo/corporativo_manual_markdown_body.dart';
import 'package:flygo_nuevo/pantallas/corporativo/corporativo_ui.dart';
import 'package:flygo_nuevo/widgets/rai_app_bar.dart';

/// Guía del encargado (manual embebido desde assets).
class CorporativoAyudaPage extends StatefulWidget {
  const CorporativoAyudaPage({super.key});

  static const assetManual =
      'assets/corporativo/MANUAL_EMPRESA_CORPORATIVO_COMPARTIDO.md';

  @override
  State<CorporativoAyudaPage> createState() => _CorporativoAyudaPageState();
}

class _CorporativoAyudaPageState extends State<CorporativoAyudaPage> {
  late final Future<String> _manualFuture;

  @override
  void initState() {
    super.initState();
    _manualFuture = rootBundle.loadString(CorporativoAyudaPage.assetManual);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.corporativoPalette;
    return corporativoResponsive(
      child: Scaffold(
        backgroundColor: p.scaffold,
        appBar: const RaiAppBar(
          title: 'Guía Corporativo',
          centerTitle: true,
          showBackWhenCanPop: true,
        ),
        body: FutureBuilder<String>(
          future: _manualFuture,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return Center(
                child: CircularProgressIndicator(color: p.primary),
              );
            }
            if (snap.hasError || !snap.hasData) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'No se pudo cargar la guía. Actualice la app o contacte a RAI.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.muted, fontSize: 15),
                  ),
                ),
              );
            }
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              child: corporativoCard(
                context,
                child: CorporativoManualMarkdownBody(markdown: snap.data!),
              ),
            );
          },
        ),
      ),
    );
  }
}