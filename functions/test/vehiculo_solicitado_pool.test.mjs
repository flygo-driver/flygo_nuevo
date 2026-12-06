import test from "node:test";
import assert from "node:assert/strict";
import {
  conductorPuedeTomarPorVehiculo,
  tipoSolicitadoDesdeViaje,
} from "../lib/vehiculo_solicitado_pool.js";

test("jeepeta pedido vs carro chofer → false", () => {
  const viaje = {
    tipoServicio: "normal",
    tipoVehiculoSolicitado: "Jeepeta",
  };
  assert.equal(tipoSolicitadoDesdeViaje(viaje), "Jeepeta");
  assert.equal(
    conductorPuedeTomarPorVehiculo(viaje, "Carro"),
    false,
  );
  assert.equal(
    conductorPuedeTomarPorVehiculo(viaje, "Jeepeta"),
    true,
  );
});

test("solicitado Jeepeta con conductor vacío → false", () => {
  const viaje = {
    tipoServicio: "normal",
    tipoVehiculoSolicitado: "Jeepeta",
  };
  assert.equal(conductorPuedeTomarPorVehiculo(viaje, ""), false);
  assert.equal(conductorPuedeTomarPorVehiculo(viaje, null), false);
});