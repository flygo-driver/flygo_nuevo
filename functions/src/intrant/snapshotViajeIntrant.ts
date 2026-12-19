import { FieldValue } from "firebase-admin/firestore";
import { onDocumentUpdated } from "firebase-functions/v2/firestore";
import { logger } from "firebase-functions";

import {
  carnetDesdeUsuario,
  vehiculoDesdeUsuario,
} from "./intrant_validacion.js";
import {
  INTRANT_CANAL_RECLAMACION,
  type AnyMap,
  type IntrantTarifaTransparente,
} from "./tipos.js";
import { asString } from "./tipos.js";

function wasCompleted(data: AnyMap | undefined): boolean {
  if (!data) return false;
  if (data.completado === true) return true;
  const e = asString(data.estado).toLowerCase();
  return e === "completado" || e === "finalizado";
}

function tarifaDesdeViaje(v: AnyMap): IntrantTarifaTransparente {
  const extra = (v.extras ?? {}) as AnyMap;
  const cot = (extra.cotizacionDesglose ?? extra.desglose ?? {}) as AnyMap;
  const base = Number(cot.base ?? cot.tarifaBase ?? v.precio ?? 0);
  const distancia = Number(cot.distanciaKm ?? cot.distancia ?? 0);
  const tiempo = Number(cot.tiempoMin ?? cot.tiempo ?? 0);
  const total = Number(v.precio ?? cot.total ?? base);
  return {
    base: Number.isFinite(base) ? base : 0,
    distancia: Number.isFinite(distancia) ? distancia : 0,
    tiempo: Number.isFinite(tiempo) ? tiempo : 0,
    total: Number.isFinite(total) ? total : 0,
  };
}

/**
 * Idempotente: escribe intrantSnapshot una sola vez al completar el viaje.
 */
export const onViajeCompletadoIntrantSnapshot = onDocumentUpdated(
  "viajes/{viajeId}",
  async (event) => {
    const before = event.data?.before.data() as AnyMap | undefined;
    const after = event.data?.after.data() as AnyMap | undefined;
    if (!before || !after) return;
    if (wasCompleted(before)) return;
    if (!wasCompleted(after)) return;

    const prevSnap = after.intrantSnapshot;
    if (prevSnap !== null && prevSnap !== undefined && typeof prevSnap === "object") {
      return;
    }

    const taxistaUid =
      asString(after.uidTaxista) ||
      asString(after.taxistaId) ||
      asString(after.conductorId);
    if (!taxistaUid) return;

    try {
      const uref = event.data!.after.ref.firestore.collection("usuarios").doc(taxistaUid);
      const us = await uref.get();
      const u = (us.data() ?? {}) as AnyMap;
      const carnet = carnetDesdeUsuario(u);
      const veh = vehiculoDesdeUsuario(u);

      const snapshot = {
        carnetNumero: asString(carnet.numero),
        vehiculoPlaca: asString(veh.placa),
        tarifaTransparente: tarifaDesdeViaje(after),
        canalReclamacion: INTRANT_CANAL_RECLAMACION,
        generadoEn: FieldValue.serverTimestamp(),
      };

      await event.data!.after.ref.set(
        { intrantSnapshot: snapshot },
        { merge: true },
      );
    } catch (e) {
      logger.warn("[onViajeCompletadoIntrantSnapshot] no fatal", {
        viajeId: event.params.viajeId,
        error: String(e),
      });
    }
  },
);