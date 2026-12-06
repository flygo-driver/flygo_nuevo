import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  FISCAL_ESPERA_CLIENTE_MS,
  debeEmitirFiscalAutomaticoAlCompletar,
  rncFiscalValidoEnViaje,
  viajeEsperaClienteVencidaParaE32,
} from "../lib/facturacion/fiscal_espera_cliente.js";

describe("fiscal espera elección cliente (opción B)", () => {
  it("auto solo con RNC válido o fiscalV2AutoEmitir", () => {
    assert.equal(rncFiscalValidoEnViaje({ rncFiscal: "123456789" }), true);
    assert.equal(rncFiscalValidoEnViaje({ rncFiscal: "12345" }), false);

    assert.equal(
      debeEmitirFiscalAutomaticoAlCompletar({ rncFiscal: "" }),
      false,
    );
    assert.equal(
      debeEmitirFiscalAutomaticoAlCompletar({ rncFiscal: "101234567" }),
      true,
    );
    assert.equal(
      debeEmitirFiscalAutomaticoAlCompletar({ fiscalV2AutoEmitir: true }),
      true,
    );
  });

  it("vencimiento 24h solo si está en espera y pasó el plazo", () => {
    const hace25h = Date.now() - FISCAL_ESPERA_CLIENTE_MS - 60_000;
    assert.equal(
      viajeEsperaClienteVencidaParaE32({
        fiscalV2EsperandoEleccionCliente: true,
        fiscalV2EsperandoDesde: hace25h,
      }),
      true,
    );
    assert.equal(
      viajeEsperaClienteVencidaParaE32({
        fiscalV2EsperandoEleccionCliente: true,
        fiscalV2EsperandoDesde: Date.now() - 60_000,
      }),
      false,
    );
    assert.equal(
      viajeEsperaClienteVencidaParaE32({
        fiscalV2EsperandoEleccionCliente: false,
        fiscalV2EsperandoDesde: hace25h,
      }),
      false,
    );
  });
});