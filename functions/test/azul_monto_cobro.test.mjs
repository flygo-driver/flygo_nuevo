import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  montoCentsCobroAzulViaje,
  precioCentsViaje,
} from "../lib/conciliacion.js";

describe("montoCentsCobroAzulViaje", () => {
  it("tarjeta base 1000 → total 1045 (fee 4.5%)", () => {
    const data = {
      metodoPago: "Tarjeta",
      metodoPagoNormalizado: "tarjeta",
      precio_cents: 100_000,
    };
    assert.equal(precioCentsViaje(data), 100_000);
    assert.equal(montoCentsCobroAzulViaje(data), 104_500);
  });

  it("tarjeta base 100 → total 115 (fee mínimo 15)", () => {
    const data = {
      metodoPago: "Tarjeta",
      precio_cents: 10_000,
    };
    assert.equal(montoCentsCobroAzulViaje(data), 11_500);
  });

  it("efectivo no añade fee", () => {
    const data = {
      metodoPago: "Efectivo",
      metodoPagoNormalizado: "efectivo",
      precio_cents: 50_000,
    };
    assert.equal(montoCentsCobroAzulViaje(data), 50_000);
  });
});