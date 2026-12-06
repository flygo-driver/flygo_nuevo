import test from "node:test";
import assert from "node:assert/strict";

import {
  buildAzulOrderIdPoolReserva,
  pagoAzulGiraDocId,
  esAzulOrderIdGiraPool,
} from "../lib/giras_agencia/azul_order_ids.js";
import {
  buildAzulOrderIdDeterministic,
  buildAzulOrderIdRecargaTaxista,
} from "../lib/azul_webhook_logic.js";

test("buildAzulOrderIdPoolReserva es determinista", () => {
  const a = buildAzulOrderIdPoolReserva("poolA1", "resB2", 15000, false);
  const b = buildAzulOrderIdPoolReserva("poolA1", "resB2", 15000, false);
  assert.equal(a, b);
  assert.ok(a.startsWith("GIRA"));
  assert.ok(!a.includes("-"));
});

test("order id gira no colisiona con viaje ni recarga", () => {
  const viaje = buildAzulOrderIdDeterministic("viaje123", 15000, false);
  const rec = buildAzulOrderIdRecargaTaxista("rec123", 15000, false);
  const gira = buildAzulOrderIdPoolReserva("pool123", "res456", 15000, false);
  assert.ok(viaje.startsWith("AZUL-") && !viaje.startsWith("AZUL-GIRA-"));
  assert.ok(rec.startsWith("AZUL-REC-"));
  assert.ok(gira.startsWith("GIRA"));
  assert.ok(!gira.includes("-"));
  assert.notEqual(viaje, gira);
  assert.notEqual(rec, gira);
});

test("pagoAzulGiraDocId estable", () => {
  const id = pagoAzulGiraDocId("abc", "xyz");
  assert.equal(id, "azul_gira_abc_xyz");
});

test("esAzulOrderIdGiraPool reconoce prefijos", () => {
  assert.equal(esAzulOrderIdGiraPool("GIRAABC123"), true);
  assert.equal(esAzulOrderIdGiraPool("AZUL-GIRA-ABC"), true);
  assert.equal(esAzulOrderIdGiraPool("AZUL-VIAJE-XX"), false);
});