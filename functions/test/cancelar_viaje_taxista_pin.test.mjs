import test from "node:test";
import assert from "node:assert/strict";
import { HttpsError } from "firebase-functions/v2/https";
import { resolverMotivoCancelacionTaxistaSeguro } from "../lib/finance.js";

test("cancelar taxista: a_bordo sin PIN → permitido (sin_pin_abordo)", () => {
  assert.equal(
    resolverMotivoCancelacionTaxistaSeguro({
      estado: "a_bordo",
      codigoVerificado: false,
    }),
    "sin_pin_abordo",
  );
});

test("cancelar taxista: a_bordo con PIN verificado → rechazo", () => {
  assert.throws(
    () =>
      resolverMotivoCancelacionTaxistaSeguro({
        estado: "a_bordo",
        codigoVerificado: true,
      }),
    (e) =>
      e instanceof HttpsError &&
      e.code === "failed-precondition" &&
      e.message.includes("PIN"),
  );
});

test("cancelar taxista: en_curso → rechazo", () => {
  assert.throws(
    () =>
      resolverMotivoCancelacionTaxistaSeguro({
        estado: "en_curso",
        codigoVerificado: false,
      }),
    (e) =>
      e instanceof HttpsError &&
      e.code === "failed-precondition" &&
      e.message.includes("en curso"),
  );
});