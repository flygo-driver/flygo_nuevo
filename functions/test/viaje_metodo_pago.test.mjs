// El cliente cambia entre efectivo y transferencia durante el viaje. Si el
// servidor rechaza un estado que la app sí muestra, la elección "vuelve atrás"
// sola en pantalla: por eso el gate de estados tiene que ser el mismo.
import test from "node:test";
import assert from "node:assert/strict";

import {
  cobroPermiteCambioMetodoPostCierre,
  estadoPermiteCambioMetodoPago,
  normalizeEstadoViajeDoc,
} from "../lib/viaje_metodo_pago.js";

test("acepta los estados activos que la app ofrece", () => {
  for (const estado of [
    "aceptado",
    "asignado",
    "en_camino_pickup",
    "en camino",
    "a_bordo",
    "abordo",
    "en_curso",
    "encurso",
  ]) {
    const norm = normalizeEstadoViajeDoc(estado);
    assert.ok(
      estadoPermiteCambioMetodoPago(norm, false),
      `${estado} debería permitir cambiar el pago`,
    );
  }
});

test("viaje asignado por administración (pendiente_admin + aceptado) también", () => {
  const norm = normalizeEstadoViajeDoc("pendiente_admin");
  assert.equal(estadoPermiteCambioMetodoPago(norm, false, false), false);
  assert.equal(estadoPermiteCambioMetodoPago(norm, false, true), true);
});

test("viaje cerrado o cancelado no cambia de método", () => {
  for (const estado of ["completado", "finalizado", "cancelado", "rechazado"]) {
    assert.equal(
      estadoPermiteCambioMetodoPago(normalizeEstadoViajeDoc(estado), false, true),
      false,
      `${estado} no debería permitir cambios`,
    );
  }
  assert.equal(estadoPermiteCambioMetodoPago("en_curso", true, true), false);
});

test("comprobante post-cierre: viaje cerrado por estado aunque completado sea false", () => {
  assert.equal(
    cobroPermiteCambioMetodoPostCierre({
      completado: false,
      estado: "completado",
      metodoPago: "Tarjeta",
      estadoPago: "pendiente",
    }),
    true,
  );
});

test("comprobante post-cierre: efectivo sin confirmar conductor", () => {
  assert.equal(
    cobroPermiteCambioMetodoPostCierre({
      completado: true,
      metodoPago: "Efectivo",
      estadoPago: "pendiente",
      pagoRegistrado: true,
    }),
    true,
  );
  assert.equal(
    cobroPermiteCambioMetodoPostCierre({
      completado: true,
      metodoPago: "Efectivo",
      estadoPago: "pagado",
    }),
    false,
  );
});

test("comprobante post-cierre: tarjeta sin cobrar o transfer sin validar", () => {
  assert.equal(
    cobroPermiteCambioMetodoPostCierre({
      completado: true,
      estado: "completado",
      metodoPago: "Tarjeta",
      estadoPago: "pendiente",
    }),
    true,
  );
  assert.equal(
    cobroPermiteCambioMetodoPostCierre({
      completado: true,
      metodoPago: "Tarjeta",
      estadoPago: "verificado",
      payment: { status: "captured" },
    }),
    false,
  );
  assert.equal(
    cobroPermiteCambioMetodoPostCierre({
      completado: true,
      metodoPago: "Transferencia",
      transferenciaConfirmada: false,
      estadoPago: "pendiente",
    }),
    true,
  );
});
