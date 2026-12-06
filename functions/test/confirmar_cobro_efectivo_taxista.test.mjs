import test from "node:test";
import assert from "node:assert/strict";

import {
  aplicarConfirmarCobroEfectivoEnMemoria,
  calcularPatchConfirmarCobroEfectivo,
  validarActorConfirmarCobroEfectivo,
} from "../lib/confirmar_cobro_efectivo_taxista_logic.js";

const VIAJE_BASE = {
  uidTaxista: "taxista_real",
  uidCliente: "cliente_1",
  metodoPago: "Efectivo",
  estadoPago: "pendiente",
  cobroClientePendiente: true,
  cobroClienteMontoRd: 350,
  completado: true,
};

test("rechaza taxista que no es el dueño del viaje", () => {
  const val = validarActorConfirmarCobroEfectivo({
    uidActor: "taxista_falso",
    role: "taxista",
    viaje: VIAJE_BASE,
  });
  assert.equal(val.ok, false);
  if (!val.ok) {
    assert.equal(val.code, "permission-denied");
  }
});

test("acepta solo el taxista dueño del viaje", () => {
  const val = validarActorConfirmarCobroEfectivo({
    uidActor: "taxista_real",
    role: "taxista",
    viaje: VIAJE_BASE,
  });
  assert.equal(val.ok, true);
});

test("doble toque: la deuda del cliente se limpia una sola vez", () => {
  let viaje = { ...VIAJE_BASE };
  let usuario = { deudaViajesClienteRd: 350, tieneCobroViajePendiente: true };

  const r1 = aplicarConfirmarCobroEfectivoEnMemoria({
    viaje,
    usuario,
    role: "taxista",
  });
  assert.equal(r1.limpioDeuda, true);
  assert.equal(r1.usuario.deudaViajesClienteRd, 0);
  assert.equal(r1.usuario.tieneCobroViajePendiente, false);
  assert.equal(r1.viaje.estadoPago, "pagado");

  viaje = r1.viaje;
  usuario = r1.usuario;

  const r2 = aplicarConfirmarCobroEfectivoEnMemoria({
    viaje,
    usuario,
    role: "taxista",
  });
  assert.equal(r2.yaConfirmado, true);
  assert.equal(r2.limpioDeuda, false);
  assert.equal(r2.usuario.deudaViajesClienteRd, 0);
  assert.deepEqual(calcularPatchConfirmarCobroEfectivo(viaje, "taxista").yaConfirmado, true);
});