import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  esReferenciaRecargaPrepagoValida,
  generarReferenciaRecargaPrepago,
} from "../src/recarga_prepago_referencia.ts";

describe("recarga_prepago_referencia", () => {
  it("mismo recargaId → misma referencia RAI-R", () => {
    const id = "k9xRecargaDoc01";
    const a = generarReferenciaRecargaPrepago(id);
    const b = generarReferenciaRecargaPrepago(id);
    assert.equal(a, b);
    assert.ok(esReferenciaRecargaPrepagoValida(a));
    assert.ok(a.startsWith("RAI-R-"));
  });
});