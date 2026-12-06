import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/utils/vehiculo_solicitado_pool.dart';

void main() {
  test('normaliza y compara tipo pedido vs conductor', () {
    final Map<String, dynamic> viaje = <String, dynamic>{
      'tipoServicio': 'normal',
      'tipoVehiculoSolicitado': 'Minibús',
      'tipoVehiculo': '🚗 NORMAL',
    };

    expect(
      VehiculoSolicitadoPool.conductorPuedeTomarPorVehiculo(
        viajeData: viaje,
        tipoVehiculoConductor: 'Minibús',
      ),
      isTrue,
    );
    expect(
      VehiculoSolicitadoPool.conductorPuedeTomarPorVehiculo(
        viajeData: viaje,
        tipoVehiculoConductor: 'Carro',
      ),
      isFalse,
    );
    expect(
      VehiculoSolicitadoPool.etiquetaPidenClienteDesdeViaje(viaje),
      'Piden: Minibús',
    );
  });

  test('solicitado Jeepeta con conductor vacío → false (fail-closed)', () {
    final Map<String, dynamic> viaje = <String, dynamic>{
      'tipoServicio': 'normal',
      'tipoVehiculoSolicitado': 'Jeepeta',
    };

    expect(
      VehiculoSolicitadoPool.conductorPuedeTomarPorVehiculo(
        viajeData: viaje,
        tipoVehiculoConductor: '',
      ),
      isFalse,
    );
    expect(
      VehiculoSolicitadoPool.conductorPuedeTomarPorVehiculo(
        viajeData: viaje,
      ),
      isFalse,
    );
  });

  test('viajes legacy sin tipo solicitado no bloquean', () {
    final Map<String, dynamic> viaje = <String, dynamic>{
      'tipoServicio': 'normal',
      'tipoVehiculo': '🚗 NORMAL',
    };

    expect(
      VehiculoSolicitadoPool.conductorPuedeTomarPorVehiculo(
        viajeData: viaje,
        tipoVehiculoConductor: 'Jeepeta',
      ),
      isTrue,
    );
  });

  test('tipoVehiculoSolicitado generico usa tipoVehiculoOriginal Carro', () {
    final Map<String, dynamic> viaje = <String, dynamic>{
      'tipoServicio': 'normal',
      'tipoVehiculoSolicitado': '🚗 NORMAL',
      'tipoVehiculoOriginal': 'Carro',
    };

    expect(VehiculoSolicitadoPool.tipoSolicitadoDesdeViaje(viaje), 'Carro');
    expect(
      VehiculoSolicitadoPool.conductorPuedeTomarPorVehiculo(
        viajeData: viaje,
        tipoVehiculoConductor: 'Carro',
      ),
      isTrue,
    );
    expect(
      VehiculoSolicitadoPool.conductorPuedeTomarPorVehiculo(
        viajeData: viaje,
        tipoVehiculoConductor: 'Minibús',
      ),
      isFalse,
    );
  });

  test('autobus y guagua del taxista coinciden con AutobusGuagua pedido', () {
    final Map<String, dynamic> viaje = <String, dynamic>{
      'tipoServicio': 'normal',
      'tipoVehiculoSolicitado': 'AutobusGuagua',
    };

    expect(
      VehiculoSolicitadoPool.conductorPuedeTomarPorVehiculo(
        viajeData: viaje,
        tipoVehiculoConductor: 'Autobús',
      ),
      isTrue,
    );
    expect(
      VehiculoSolicitadoPool.conductorPuedeTomarPorVehiculo(
        viajeData: viaje,
        tipoVehiculoConductor: 'Guagua',
      ),
      isTrue,
    );
  });
}
