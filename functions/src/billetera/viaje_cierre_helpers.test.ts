import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { itbisDesdeComision } from "../facturacion/calculadora_costos.js";
import {
  comisionAppDesdeCamposViaje,
  esViajeTarjetaParaBilleteraV2,
  metodoComisionDesdeViaje,
  metodoPagoFiscalDesdeViaje,
  tarifaBaseDesdeViaje,
  viajeTransicionACompletado,
} from "./viaje_cierre_helpers.js";

describe("viaje cierre billetera v2", () => {
  it("solo dispara en la transición a completado", () => {
    assert.equal(
      viajeTransicionACompletado(
        { estado: "en_curso" },
        { estado: "completado", completado: true },
      ),
      true,
    );
    assert.equal(
      viajeTransicionACompletado(
        { completado: true },
        { completado: true, estado: "completado" },
      ),
      false,
    );
  });

  it("billetera v2 solo para tarjeta", () => {
    assert.equal(
      esViajeTarjetaParaBilleteraV2({ metodoPagoNormalizado: "tarjeta" }),
      true,
    );
    assert.equal(
      esViajeTarjetaParaBilleteraV2({ metodoPagoNormalizado: "efectivo" }),
      false,
    );
    assert.equal(
      esViajeTarjetaParaBilleteraV2({ metodoPagoNormalizado: "transferencia" }),
      false,
    );
  });

  it("fiscal usa efectivo para transferencia", () => {
    assert.equal(
      metodoPagoFiscalDesdeViaje({ metodoPagoNormalizado: "transferencia" }),
      "efectivo",
    );
  });

  it("tarifa desde precio", () => {
    assert.equal(tarifaBaseDesdeViaje({ precio: 1000 }), 1000);
  });

  it("comisión desde comision_cents incluye cero", () => {
    assert.equal(comisionAppDesdeCamposViaje({ comision_cents: 20000 }), 200);
    assert.equal(comisionAppDesdeCamposViaje({ comision_cents: 0 }), 0);
    assert.equal(comisionAppDesdeCamposViaje({ comision: 75.5 }), 75.5);
    assert.equal(comisionAppDesdeCamposViaje({ precio: 1000 }), null);
  });

  it("método comisión operativo por viaje", () => {
    assert.equal(
      metodoComisionDesdeViaje({ metodoPagoNormalizado: "tarjeta" }),
      "tarjeta",
    );
    assert.equal(
      metodoComisionDesdeViaje({ metodoPagoNormalizado: "transferencia" }),
      "transferencia",
    );
    assert.equal(
      metodoComisionDesdeViaje({ metodoPagoNormalizado: "efectivo" }),
      "efectivo",
    );
  });

  it("ITBIS sobre comisión", () => {
    assert.equal(itbisDesdeComision(200), 36);
    assert.equal(itbisDesdeComision(0), 0);
  });
});
