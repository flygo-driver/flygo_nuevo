import test from "node:test";
import assert from "node:assert/strict";
import { HttpsError } from "firebase-functions/v2/https";
import { assertCodigoVerificadoParaFinalizarViaje } from "../lib/finance.js";

function expectPinPrecondition(fn) {
  assert.throws(
    fn,
    (e) =>
      e instanceof HttpsError &&
      e.code === "failed-precondition" &&
      e.message.includes("PIN"),
    "debe rechazar con failed-precondition por PIN",
  );
}

test("finalizar: motor sin codigoVerificado rechazado", () => {
  expectPinPrecondition(() =>
    assertCodigoVerificadoParaFinalizarViaje({
      tipoServicio: "motor",
      codigoVerificado: false,
      estado: "en_curso",
    }),
  );
});

test("finalizar: taxi pool en_curso sin codigoVerificado rechazado", () => {
  expectPinPrecondition(() =>
    assertCodigoVerificadoParaFinalizarViaje({
      tipoServicio: "normal",
      estado: "en_curso",
      codigoVerificado: false,
    }),
  );
});

test("finalizar: corporativo informativo sin PIN permitido", () => {
  assert.doesNotThrow(() =>
    assertCodigoVerificadoParaFinalizarViaje({
      corporativo: true,
      codigoVerificado: false,
      estado: "en_curso",
    }),
  );
});

test("finalizar: pool con codigoVerificado true permitido", () => {
  assert.doesNotThrow(() =>
    assertCodigoVerificadoParaFinalizarViaje({
      tipoServicio: "motor",
      codigoVerificado: true,
      estado: "en_curso",
    }),
  );
});