import { onSchedule } from "firebase-functions/v2/scheduler";
import { logger } from "firebase-functions";
import { getFirestore } from "firebase-admin/firestore";

import { pronesoftRuntimeSecrets } from "./pronesoft_secrets.js";
import {
  ejecutarEmisionFiscalViajeSiAplica,
  listarViajesFiscalesPendientesAutoE32Vencimiento,
  listarViajesFiscalesPendientesReintento,
} from "./fiscal_viaje_emit.js";
import type { AnyMap } from "../billetera/viaje_cierre_helpers.js";

const db = () => getFirestore();

/** Reintento automático Pronesoft (ventana 72 h, máx. 5 intentos). */
export const scheduledFiscalReintentoPronesoft = onSchedule(
  {
    schedule: "every 15 minutes",
    secrets: pronesoftRuntimeSecrets,
    timeoutSeconds: 540,
  },
  async () => {
    const idsError = await listarViajesFiscalesPendientesReintento(200);
    const idsVencimiento =
      await listarViajesFiscalesPendientesAutoE32Vencimiento(200);

    if (idsError.length === 0 && idsVencimiento.length === 0) {
      logger.info("[scheduledFiscalReintento] sin pendientes");
      return;
    }

    let ok = 0;
    let fail = 0;

    for (const viajeId of idsError) {
      const snap = await db().collection("viajes").doc(viajeId).get();
      if (!snap.exists) continue;
      const data = (snap.data() ?? {}) as AnyMap;
      try {
        const res = await ejecutarEmisionFiscalViajeSiAplica(viajeId, data, {
          origen: "scheduled",
        });
        if (res.emitido) ok += 1;
        else fail += 1;
      } catch (e) {
        fail += 1;
        logger.warn("[scheduledFiscalReintento] fallo error-reintento", {
          viajeId,
          error: String(e),
        });
      }
    }

    for (const viajeId of idsVencimiento) {
      const snap = await db().collection("viajes").doc(viajeId).get();
      if (!snap.exists) continue;
      const data = (snap.data() ?? {}) as AnyMap;
      try {
        const res = await ejecutarEmisionFiscalViajeSiAplica(viajeId, data, {
          origen: "scheduled_e32_vencimiento",
        });
        if (res.emitido) ok += 1;
        else fail += 1;
      } catch (e) {
        fail += 1;
        logger.warn("[scheduledFiscalReintento] fallo e32-vencimiento", {
          viajeId,
          error: String(e),
        });
      }
    }

    logger.info("[scheduledFiscalReintento] lote", {
      errorReintento: idsError.length,
      e32Vencimiento: idsVencimiento.length,
      ok,
      fail,
    });
  },
);