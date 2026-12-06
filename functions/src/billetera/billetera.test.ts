import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  aplicarRetiro,
  aplicarViajeConTarjeta,
  billeteraVacia,
  datosBancariosCompletosDeUsuario,
  parteTaxistaTarjeta,
} from "./billetera_service.js";

describe("billetera ganancias tarjeta", () => {
  it("tarjeta RD$1000 con comisión 15% acredita 850", () => {
    assert.equal(parteTaxistaTarjeta(1000, 150), 850);
    const movimiento = aplicarViajeConTarjeta(billeteraVacia("tx1"), 1000, 150);
    assert.equal(movimiento.billetera.saldoAFavor, 850);
  });

  it("tarjeta RD$1000 con comisión 20% acredita 800", () => {
    assert.equal(parteTaxistaTarjeta(1000, 200), 800);
    const movimiento = aplicarViajeConTarjeta(billeteraVacia("tx1"), 1000, 200);
    assert.equal(movimiento.billetera.saldoAFavor, 800);
  });

  it("dos viajes con comisiones distintas suman correcto", () => {
    const uno = aplicarViajeConTarjeta(billeteraVacia("tx1"), 1000, 150);
    const dos = aplicarViajeConTarjeta(uno.billetera, 500, 100);
    assert.equal(dos.billetera.saldoAFavor, 1250);
  });

  it("comisión cero deja toda la tarifa al taxista", () => {
    const movimiento = aplicarViajeConTarjeta(billeteraVacia("tx1"), 500, 0);
    assert.equal(movimiento.billetera.saldoAFavor, 500);
  });

  it("retiro resta del saldo a favor el monto solicitado", () => {
    const conTarjeta = aplicarViajeConTarjeta(billeteraVacia("tx1"), 1000, 150);
    const retirado = aplicarRetiro(conTarjeta.billetera, 500);
    assert.equal(retirado.saldoAFavor, 350);
  });

  it("datos bancarios completos reconoce flag y campos", () => {
    assert.equal(
      datosBancariosCompletosDeUsuario({ datosBancariosCompletos: true }),
      true,
    );
    assert.equal(
      datosBancariosCompletosDeUsuario({
        banco: "Popular",
        numeroCuenta: "123",
        tipoCuenta: "Ahorros",
        titularCuenta: "Juan",
      }),
      true,
    );
    assert.equal(
      datosBancariosCompletosDeUsuario({ banco: "Popular" }),
      false,
    );
  });
});
