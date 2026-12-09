import test from "node:test";
import assert from "node:assert/strict";
import { Timestamp } from "firebase-admin/firestore";
import {
  clienteViajeExistenteBloqueaNuevoPedido,
  patchUsuarioTrasCrearViajeCliente,
} from "../lib/viaje_cliente_duplicado.js";

const UID = "uid_reserva_paralela";

test("reserva lejana no bloquea viaje ahora", () => {
  const now = Date.now();
  const pickup = now + 2 * 86_400_000;
  const publishAt = pickup - 45 * 60_000;
  const vd = {
    programado: true,
    esAhora: false,
    activo: false,
    estado: "pendiente",
    uidCliente: UID,
    fechaHora: Timestamp.fromMillis(pickup),
    publishAt: Timestamp.fromMillis(publishAt),
    acceptAfter: Timestamp.fromMillis(publishAt),
  };
  assert.equal(
    clienteViajeExistenteBloqueaNuevoPedido(vd, UID, true),
    false,
  );
  assert.equal(
    clienteViajeExistenteBloqueaNuevoPedido(vd, UID, false),
    true,
  );
});

test("reserva en pool sin taxista no bloquea viaje ahora", () => {
  const now = Date.now();
  const vd = {
    programado: true,
    esAhora: false,
    activo: true,
    estado: "pendiente",
    uidCliente: UID,
    publishAt: Timestamp.fromMillis(now - 5 * 60_000),
    acceptAfter: Timestamp.fromMillis(now - 5 * 60_000),
  };
  assert.equal(
    clienteViajeExistenteBloqueaNuevoPedido(vd, UID, true),
    false,
  );
});

test("viaje en ruta sí bloquea viaje ahora", () => {
  const vd = {
    programado: false,
    esAhora: true,
    estado: "en_camino_pickup",
    uidCliente: UID,
  };
  assert.equal(
    clienteViajeExistenteBloqueaNuevoPedido(vd, UID, true),
    true,
  );
});

test("patch usuario — ahora con reserva previa enlaza siguienteViajeId", () => {
  const reservaId = "viaje_reserva_1";
  const nuevoId = "viaje_ahora_2";
  const vd = {
    programado: true,
    esAhora: false,
    activo: false,
    estado: "pendiente",
    uidCliente: UID,
    publishAt: Timestamp.fromMillis(Date.now() + 86_400_000),
    acceptAfter: Timestamp.fromMillis(Date.now() + 86_400_000),
  };
  const patch = patchUsuarioTrasCrearViajeCliente({
    uidCliente: UID,
    nuevoViajeId: nuevoId,
    nuevoEsAhora: true,
    userData: { viajeActivoId: reservaId, siguienteViajeId: "" },
    viajeActivoDoc: vd,
  });
  assert.equal(patch.viajeActivoId, nuevoId);
  assert.equal(patch.siguienteViajeId, reservaId);
});