import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { onDocumentUpdated } from "firebase-functions/v2/firestore";
import { logger } from "firebase-functions";

import {
  debeEmitirFiscalAutomaticoAlCompletar,
  marcarFiscalEsperandoEleccionCliente,
} from "../facturacion/fiscal_espera_cliente.js";
import { ejecutarEmisionFiscalViajeSiAplica } from "../facturacion/fiscal_viaje_emit.js";
import { pronesoftRuntimeSecrets } from "../facturacion/pronesoft_secrets.js";
import { registrarViajeConTarjeta } from "./billetera_service.js";
import {
  type AnyMap,
  type ComisionResuelta,
  esViajeTarjetaParaBilleteraV2,
  metodoPagoFiscalDesdeViaje,
  resolverComisionAppViaje,
  tarifaBaseDesdeViaje,
  taxistaIdDesdeViaje,
  viajeFiscalV2Procesado,
  viajeTransicionACompletado,
  viajeYaTieneBilleteraV2,
} from "./viaje_cierre_helpers.js";

const db = () => getFirestore();

/**
 * Cierre de viaje: factura fiscal si RNC/auto; si no, espera elección en recibo;
 * billetera v2 solo tarjeta. Comisión: documento del viaje; fallback config/comision.
 */
export const onViajeCompletadoBilleteraV2 = onDocumentUpdated(
  {
    document: "viajes/{viajeId}",
    secrets: pronesoftRuntimeSecrets,
  },
  async (event) => {
    const viajeId = String(event.params?.viajeId ?? "").trim();
    if (!viajeId) return;

    const before = event.data?.before.data() as AnyMap | undefined;
    const after = event.data?.after.data() as AnyMap | undefined;
    if (!after) return;

    try {
      if (!viajeTransicionACompletado(before, after)) return;

      const tarifaBase = tarifaBaseDesdeViaje(after);
      const metodoFiscal = metodoPagoFiscalDesdeViaje(after);

      let comisionCierre: ComisionResuelta | undefined;

      if (metodoFiscal && !viajeFiscalV2Procesado(after)) {
        const encfPrevio = String(after.encf ?? "").trim();
        if (!encfPrevio) {
          if (debeEmitirFiscalAutomaticoAlCompletar(after)) {
            const fiscalRes = await ejecutarEmisionFiscalViajeSiAplica(
              viajeId,
              after,
              { origen: "trigger" },
            );
            comisionCierre = fiscalRes.comisionCierre ?? comisionCierre;
          } else {
            await marcarFiscalEsperandoEleccionCliente(viajeId);
            logger.info(
              "[onViajeCompletadoBilleteraV2] fiscal en espera elección cliente",
              { viajeId },
            );
          }
        }
      } else if (!metodoFiscal) {
        logger.warn("[onViajeCompletadoBilleteraV2] método fiscal no mapeable", {
          viajeId,
        });
      }

      if (!esViajeTarjetaParaBilleteraV2(after)) {
        return;
      }

      if (viajeYaTieneBilleteraV2(after)) return;

      const taxistaId = taxistaIdDesdeViaje(after);
      if (!taxistaId) {
        logger.warn("[onViajeCompletadoBilleteraV2] sin taxista para billetera", {
          viajeId,
        });
        return;
      }

      if (tarifaBase == null || tarifaBase < 0) {
        logger.warn("[onViajeCompletadoBilleteraV2] tarifa inválida billetera", {
          viajeId,
        });
        return;
      }

      if (!comisionCierre) {
        try {
          comisionCierre = await resolverComisionAppViaje(after, tarifaBase);
        } catch (e) {
          logger.warn("[onViajeCompletadoBilleteraV2] comisión billetera", {
            viajeId,
            error: String(e),
          });
          return;
        }
      }

      const movimiento = await registrarViajeConTarjeta(
        taxistaId,
        tarifaBase,
        comisionCierre.comisionApp,
      );

      await db()
        .collection("viajes")
        .doc(viajeId)
        .set(
          {
            billeteraV2Aplicada: true,
            billeteraV2SaldoAFavor: movimiento.billetera.saldoAFavor,
            billeteraV2MontoAplicado: movimiento.montoAplicado,
            billeteraV2AplicadaEn: FieldValue.serverTimestamp(),
          },
          { merge: true },
        );

      logger.info("[onViajeCompletadoBilleteraV2] saldo tarjeta acreditado", {
        viajeId,
        taxistaId,
        tarifaBase,
        comisionApp: comisionCierre.comisionApp,
        saldoAFavor: movimiento.billetera.saldoAFavor,
      });
    } catch (e) {
      logger.error("[onViajeCompletadoBilleteraV2] error (no fatal)", {
        viajeId,
        error: String(e),
      });
    }
  },
);
