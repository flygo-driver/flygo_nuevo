/**
 * Puente webhook/return AZUL → captura reserva pool/gira.
 */
import { logger } from "firebase-functions";

import {
  debeAplicarTransicionAzul,
  extraerMetadatosReciboAzul,
  normalizarEstadoAzul,
  type AzulPagoEstado,
} from "../azul_webhook_logic.js";
import { isPoolPagoTarjetaAzulHabilitado } from "./agencia_comision_config.js";
import { esAzulOrderIdGiraPool } from "./azul_order_ids.js";
import {
  aplicarCapturaAzulPoolReserva,
  aplicarFalloAzulPoolReserva,
  buscarPagoAzulGiraPorOrderId,
  resolverPagoAzulGiraIds,
} from "./azul_pool_captura.js";
import type { AnyMap } from "./types.js";

export async function tryProcesarAzulWebhookGiraPool(input: {
  azulOrderId: string;
  estadoNuevo: AzulPagoEstado;
  body: AnyMap;
  eventId: string;
}): Promise<
  | { handled: true; processed: boolean; motivo: string; pagoAzulId: string; poolId: string; reservaId: string }
  | { handled: false }
> {
  const order = String(input.azulOrderId ?? "").trim();
  if (!order) return { handled: false };

  let pago = await buscarPagoAzulGiraPorOrderId(order);
  if (!pago && esAzulOrderIdGiraPool(order)) {
    pago = await buscarPagoAzulGiraPorOrderId(order);
  }
  if (!pago) return { handled: false };

  if (!(await isPoolPagoTarjetaAzulHabilitado())) {
    logger.info("[azulWebhook] pool_pago_tarjeta_azul_off", { azulOrderId: order });
    return {
      handled: true,
      processed: false,
      motivo: "pool_pago_tarjeta_azul_off",
      pagoAzulId: pago.pagoAzulId,
      poolId: String(pago.data.poolId ?? ""),
      reservaId: String(pago.data.reservaId ?? ""),
    };
  }

  const { pagoAzulId, poolId, reservaId } = resolverPagoAzulGiraIds(
    pago.data,
    String(pago.data.poolId ?? ""),
    String(pago.data.reservaId ?? ""),
  );
  if (!poolId || !reservaId) {
    return {
      handled: true,
      processed: false,
      motivo: "gira_pool_sin_ids",
      pagoAzulId,
      poolId,
      reservaId,
    };
  }

  const trans = debeAplicarTransicionAzul(pago.data.estado, input.estadoNuevo);
  if (!trans.aplicar && input.estadoNuevo !== "captured") {
    return {
      handled: true,
      processed: false,
      motivo: trans.motivo,
      pagoAzulId,
      poolId,
      reservaId,
    };
  }

  if (input.estadoNuevo === "captured") {
    const reciboMeta = extraerMetadatosReciboAzul(input.body);
    await aplicarCapturaAzulPoolReserva({
      poolId,
      reservaId,
      pagoAzulId,
      azulOrderId: order,
      actorUid: "azul_webhook",
      reciboMeta,
    });
    return {
      handled: true,
      processed: true,
      motivo: trans.aplicar ? trans.motivo : "reconcile_captured",
      pagoAzulId,
      poolId,
      reservaId,
    };
  }

  if (input.estadoNuevo === "failed") {
    await aplicarFalloAzulPoolReserva({ poolId, reservaId, pagoAzulId, azulOrderId: order });
    return {
      handled: true,
      processed: trans.aplicar,
      motivo: trans.motivo,
      pagoAzulId,
      poolId,
      reservaId,
    };
  }

  return {
    handled: true,
    processed: false,
    motivo: `estado_intermedio_${input.estadoNuevo}`,
    pagoAzulId,
    poolId,
    reservaId,
  };
}

export async function buscarPagoAzulGiraLaunchPorOrderId(azulOrderId: string): Promise<{
  pagoAzulId: string;
  data: AnyMap;
} | null> {
  return buscarPagoAzulGiraPorOrderId(azulOrderId);
}

export function pagoAzulGiraPermitido(data: AnyMap | undefined): boolean {
  return String(data?.dominio ?? "") === "pool_reserva";
}