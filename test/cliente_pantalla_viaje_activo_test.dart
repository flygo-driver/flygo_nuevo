import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/widgets/cliente_pantalla_viaje_activo.dart';

void main() {
  const String viajeId = 'turismo_shell_routing_01';

  final Map<String, dynamic> turismoEsperandoChofer = <String, dynamic>{
    'tipoServicio': 'turismo',
    'estado': 'pendiente',
    'programado': false,
    'esAhora': true,
  };

  final Map<String, dynamic> turismoChoferConfirmado = <String, dynamic>{
    'tipoServicio': 'turismo',
    'estado': 'aceptado',
    'uidTaxista': 'taxista_mock_01',
    'aceptado': true,
  };

  group('ClientePantallaViajeActivo — reserva programada', () {
    test('reserva pendiente sin conductor no abre viaje en curso', () {
      final Map<String, dynamic> reserva = <String, dynamic>{
        'programado': true,
        'esAhora': false,
        'activo': true,
        'estado': 'pendiente',
        'uidCliente': 'uid_reserva',
      };
      expect(
        ClientePantallaViajeActivo.destinoShellParaViajeData(
          reserva,
          uidCliente: 'uid_reserva',
        ),
        ClienteShellViajeActivoDestino.ocultarReservaLejana,
      );
    });
  });

  group('ClientePantallaViajeActivo — turismo espera ↔ en curso', () {
    test('viajeTurismoEsperandoChofer elige rama esperaTurismo', () {
      expect(
        ClientePantallaViajeActivo.debeMostrarEsperaTurismo(turismoEsperandoChofer),
        isTrue,
      );
      expect(
        ClientePantallaViajeActivo.destinoShellParaViajeData(
          turismoEsperandoChofer,
        ),
        ClienteShellViajeActivoDestino.esperaTurismo,
      );
    });

    test('chofer confirmado elige rama enCurso', () {
      expect(
        ClientePantallaViajeActivo.debeMostrarEsperaTurismo(
          turismoChoferConfirmado,
        ),
        isFalse,
      );
      expect(
        ClientePantallaViajeActivo.destinoShellParaViajeData(
          turismoChoferConfirmado,
        ),
        ClienteShellViajeActivoDestino.enCurso,
      );
    });

    testWidgets('shellChildForViajeDoc cambia de espera a en curso', (
      WidgetTester tester,
    ) async {
      Future<void> pumpDoc(Map<String, dynamic> data) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ClientePantallaViajeActivo.shellChildForViajeDoc(
                viajeId: viajeId,
                data: data,
                liteForTests: true,
              ),
            ),
          ),
        );
      }

      await pumpDoc(turismoEsperandoChofer);
      expect(
        find.byKey(const ValueKey<String>('espera_turismo_$viajeId')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('viaje_curso_$viajeId')),
        findsNothing,
      );

      await pumpDoc(turismoChoferConfirmado);
      expect(
        find.byKey(const ValueKey<String>('viaje_curso_$viajeId')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('espera_turismo_$viajeId')),
        findsNothing,
      );
    });
  });
}