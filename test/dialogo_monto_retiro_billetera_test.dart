import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flygo_nuevo/pantallas/taxista/dialogo_monto_retiro_billetera.dart';

void main() {
  Future<void> abrirDialogo(WidgetTester tester, {double saldo = 2000}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () {
                  showDialog<void>(
                    context: context,
                    builder: (_) => DialogoMontoRetiroBilletera(
                      saldoDisponible: saldo,
                    ),
                  );
                },
                child: const Text('Abrir'),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
  }

  testWidgets('muestra título y saldo disponible', (tester) async {
    await abrirDialogo(tester);

    expect(find.text('¿Cuánto deseas retirar?'), findsOneWidget);
    expect(find.textContaining('Saldo disponible:'), findsOneWidget);
  });

  testWidgets('rechaza monto mayor al saldo', (tester) async {
    await abrirDialogo(tester, saldo: 500);

    await tester.enterText(find.byType(TextField), '501');
    await tester.tap(find.text('Confirmar'));
    await tester.pump();

    expect(find.textContaining('saldo disponible'), findsOneWidget);
  });

  testWidgets('rechaza retiro bajo el mínimo', (tester) async {
    await abrirDialogo(tester);

    await tester.enterText(find.byType(TextField), '250');
    await tester.tap(find.text('Confirmar'));
    await tester.pump();

    expect(find.textContaining('retiro mínimo'), findsOneWidget);
  });

  testWidgets('muestra desglose neto y confirma monto válido', (tester) async {
    double? resultado;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () async {
                  resultado = await showDialog<double>(
                    context: context,
                    builder: (_) => const DialogoMontoRetiroBilletera(
                      saldoDisponible: 2000,
                    ),
                  );
                },
                child: const Text('Abrir'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '600');
    await tester.pump();
    expect(find.text('Recibirás en tu banco'), findsOneWidget);
    expect(find.textContaining('575'), findsOneWidget);

    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();

    expect(resultado, 600);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('retirar todo llena saldo y muestra neto', (tester) async {
    await abrirDialogo(tester, saldo: 500);

    await tester.tap(find.text('Retirar todo'));
    await tester.pump();

    expect(find.textContaining('475'), findsOneWidget);
    expect(find.textContaining('500'), findsWidgets);
  });
}
