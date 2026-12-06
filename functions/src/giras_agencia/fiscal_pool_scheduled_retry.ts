import { onSchedule } from "firebase-functions/v2/scheduler";
import { logger } from "firebase-functions";

import { pronesoftRuntimeSecrets } from "../facturacion/pronesoft_secrets.js";
import {
  ejecutarEmisionFiscalPoolReservaSiAplica,
  listarReservasGiraFiscalesPendientesReintento,
} from "./fiscal_pool_reserva_emit.js";

/** Reintento Pronesoft reservas gira (ventana 72 h, máx. 5 intentos). */
export const scheduledFiscalGiraReservaReintento = onSchedule(
  {
    schedule: "every 60 minutes",
    secrets: pronesoftRuntimeSecrets,
    timeoutSeconds: 540,
  },
  async () => {
    const pendientes = await listarReservasGiraFiscalesPendientesReintento(40);
    if (pendientes.length === 0) {
      logger.info("[scheduledFiscalGiraReservaReintento] sin pendientes");
      return;
    }

    let ok = 0;
    let fail = 0;

    for (const { poolId, reservaId } of pendientes) {
      try {
        const res = await ejecutarEmisionFiscalPoolReservaSiAplica(poolId, reservaId, {
          origen: "scheduled",
        });
        if (res.emitido) ok += 1;
        else fail += 1;
      } catch (e) {
        fail += 1;
        logger.warn("[scheduledFiscalGiraReservaReintento] fallo", {
          poolId,
          reservaId,
          error: String(e),
        });
      }
    }

    logger.info("[scheduledFiscalGiraReservaReintento] lote", {
      total: pendientes.length,
      ok,
      fail,
    });
  },
);