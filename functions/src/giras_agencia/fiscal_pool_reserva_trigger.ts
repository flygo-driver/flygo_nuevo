import { onDocumentUpdated } from "firebase-functions/v2/firestore";
import { logger } from "firebase-functions";

import { pronesoftRuntimeSecrets } from "../facturacion/pronesoft_secrets.js";
import {
  ejecutarEmisionFiscalPoolReservaSiAplica,
  reservaEstaPagada,
} from "./fiscal_pool_reserva_emit.js";
import type { AnyMap } from "./types.js";

function normEstado(raw: unknown): string {
  return String(raw ?? "").trim().toLowerCase();
}

/** Emite e-CF cuando la reserva pasa a `pagado` (transferencia, tarjeta o efectivo). */
export const onGiraPoolReservaPagadaFiscalV2 = onDocumentUpdated(
  {
    document: "viajes_pool/{poolId}/reservas/{reservaId}",
    secrets: pronesoftRuntimeSecrets,
    timeoutSeconds: 120,
  },
  async (event) => {
    const poolId = String(event.params?.poolId ?? "").trim();
    const reservaId = String(event.params?.reservaId ?? "").trim();
    if (!poolId || !reservaId) return;

    const before = event.data?.before.data() as AnyMap | undefined;
    const after = event.data?.after.data() as AnyMap | undefined;
    if (!after) return;

    const wasPagado = normEstado(before?.estado) === "pagado";
    const isPagado = reservaEstaPagada(after);
    if (wasPagado || !isPagado) return;

    try {
      const res = await ejecutarEmisionFiscalPoolReservaSiAplica(poolId, reservaId, {
        origen: "trigger",
      });
      if (!res.emitido) {
        logger.info("[onGiraPoolReservaPagadaFiscalV2] sin emisión (idempotente o pendiente)", {
          poolId,
          reservaId,
        });
      }
    } catch (e) {
      logger.error("[onGiraPoolReservaPagadaFiscalV2] fallo", {
        poolId,
        reservaId,
        error: String(e),
      });
    }
  },
);