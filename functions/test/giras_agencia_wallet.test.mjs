import test from "node:test";
import assert from "node:assert/strict";

import {
  comisionRdDesdeBruto,
  GIRAS_AGENCIA_COMISION_PCT_DEFAULT,
  round2Rd,
} from "../lib/giras_agencia/agencia_comision_config.js";
import { publicacionBloqueadaPorDeuda } from "../lib/giras_agencia/agencia_wallet.js";

test("comision giras agencia default 15% sobre bruto", () => {
  assert.equal(GIRAS_AGENCIA_COMISION_PCT_DEFAULT, 15);
  assert.equal(comisionRdDesdeBruto(1000, 15), 150);
  assert.equal(round2Rd(1000 * 0.15), 150);
});

test("publicacion bloqueada cuando deuda supera umbral", () => {
  assert.equal(publicacionBloqueadaPorDeuda(0, 0.01), false);
  assert.equal(publicacionBloqueadaPorDeuda(0.02, 0.01), true);
});