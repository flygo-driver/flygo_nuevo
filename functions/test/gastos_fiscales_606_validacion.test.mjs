import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  nombreAdjunto606,
  validarNcfGasto,
  validarRncOCedulaProveedor,
} from "../lib/gastos_fiscales_606_validacion.js";

describe("validación gastos 606", () => {
  it("RNC 9 dígitos", () => {
    const r = validarRncOCedulaProveedor("1-32-01176-7");
    assert.equal(r.ok, true);
    assert.equal(r.normalizado.length, 9);
  });

  it("cédula 11 dígitos", () => {
    const r = validarRncOCedulaProveedor("00123456789");
    assert.equal(r.ok, true);
    assert.equal(r.normalizado.length, 11);
  });

  it("NCF serie B 11", () => {
    const r = validarNcfGasto("B0100000001");
    assert.equal(r.ok, true);
  });

  it("e-NCF serie E 13", () => {
    const r = validarNcfGasto("E310000000001");
    assert.equal(r.ok, true);
  });

  it("nombre adjunto AAAAMM_RNC_NCF", () => {
    const n = nombreAdjunto606({
      anio: 2026,
      mes: 3,
      rncDigitos: "132011767",
      ncf: "E310000000001",
      ext: "pdf",
    });
    assert.equal(n, "202603_132011767_E310000000001.pdf");
  });
});