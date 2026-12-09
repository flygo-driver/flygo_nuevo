import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { onDocumentCreated } from "firebase-functions/v2/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { logger } from "firebase-functions";

import { logAdminAudit } from "./audit.js";
import { datosBancariosCompletosDeUsuario } from "./billetera/billetera_service.js";
import { pronesoftRuntimeSecrets } from "./facturacion/pronesoft_secrets.js";
import { syncTaxistaBloqueoOperativo } from "./finance.js";
import { acreditarRecargaPrepagoEnTx } from "./recarga_prepago_credit.js";
import { enviarPushUid } from "./corporativo_notificaciones.js";
import { emitirFiscalRecargaPrepagoSiAplica } from "./taxista_prepago_ledger.js";

type AnyMap = Record<string, unknown>;

const db = () => getFirestore();

/** Umbral documentado: transferencias prepago por debajo de este monto pueden auto-aprobarse. */
export const RECARGA_AUTO_APROBACION_MAX_MONTO_RD = 1000;

/**
 * Interruptor de producto: `false` deja todas las recargas en cola manual admin.
 * Criterios con `true`: monto < [RECARGA_AUTO_APROBACION_MAX_MONTO_RD], método transferencia/efectivo
 * y `datosBancariosCompletos` en `usuarios/{uidTaxista}`.
 */
export const RECARGA_AUTO_APROBACION_HABILITADA = true;

export const RECARGA_AUTO_APROBACION_ACTOR_UID = "system-auto-recarga-prepago";

function normalizeRole(raw: unknown): string {
  const r = String(raw ?? "").trim().toLowerCase();
  return r === "administrador" ? "admin" : r;
}

async function getRole(uid: string): Promise<string> {
  const u = await db().collection("usuarios").doc(uid).get();
  const r1 = normalizeRole((u.data() as AnyMap | undefined)?.rol);
  if (r1) return r1;
  const r = await db().collection("roles").doc(uid).get();
  return normalizeRole((r.data() as AnyMap | undefined)?.rol);
}

async function assertAdmin(uid: string): Promise<void> {
  const role = await getRole(uid);
  if (role !== "admin") throw new HttpsError("permission-denied", "Solo admin");
}

function montoRecargaRd(m: AnyMap): number {
  const montoRaw = m.montoDeclaradoRd;
  let monto = typeof montoRaw === "number" ? montoRaw : Number(montoRaw ?? 0);
  if (!Number.isFinite(monto) || monto <= 0) {
    const altRaw = m.montoElegidoRd;
    const alt = typeof altRaw === "number" ? altRaw : Number(altRaw ?? 0);
    if (Number.isFinite(alt) && alt > 0) monto = alt;
  }
  return monto;
}

export function elegibleAutoAprobacionRecargaPrepago(
  recarga: AnyMap,
  usuarioTaxista: AnyMap | undefined,
): { elegible: boolean; razon: string } {
  if (!RECARGA_AUTO_APROBACION_HABILITADA) {
    return { elegible: false, razon: "auto_aprobacion_deshabilitada" };
  }
  const estado = String(recarga.estado ?? "").trim().toLowerCase();
  if (estado !== "pendiente_verificacion") {
    return { elegible: false, razon: `estado_${estado || "desconocido"}` };
  }
  const metodo = String(recarga.metodoPago ?? "").trim().toLowerCase();
  if (metodo.includes("azul") || metodo.includes("tarjeta")) {
    return { elegible: false, razon: "metodo_tarjeta" };
  }
  const monto = montoRecargaRd(recarga);
  if (!Number.isFinite(monto) || monto <= 0) {
    return { elegible: false, razon: "monto_invalido" };
  }
  if (monto >= RECARGA_AUTO_APROBACION_MAX_MONTO_RD) {
    return { elegible: false, razon: "monto_sobre_umbral" };
  }
  if (!datosBancariosCompletosDeUsuario(usuarioTaxista)) {
    return { elegible: false, razon: "datos_bancarios_incompletos" };
  }
  return { elegible: true, razon: "ok" };
}

/** Aviso al chofer; nunca debe tumbar la aprobación/rechazo. */
async function notificarTaxistaRecarga(args: {
  uidTaxista: string;
  recargaId: string;
  aprobada: boolean;
  montoRd?: number;
  notaAdmin?: string;
}): Promise<void> {
  const uid = args.uidTaxista.trim();
  if (!uid) return;
  const monto = Number(args.montoRd ?? 0);
  const titulo = args.aprobada ? "Recarga aprobada" : "Recarga rechazada";
  const cuerpo = args.aprobada
    ? `Se acreditó RD$${monto.toFixed(0)} a tu prepago de comisión. Ya podés seguir operando.`
    : `Tu recarga no fue aprobada. ${args.notaAdmin ?? "Revisá el comprobante y volvé a enviarlo."}`;
  try {
    await enviarPushUid(uid, titulo, cuerpo, {
      tipo: args.aprobada ? "recarga_aprobada" : "recarga_rechazada",
      recargaId: args.recargaId,
    });
  } catch (e) {
    console.error("[notificarTaxistaRecarga]", args.recargaId, e);
  }
}

/**
 * Fiscal + bloqueo + push tras acreditar (approve manual, auto o conciliación banco).
 */
export async function completarServiciosTrasRecargaAcreditada(args: {
  recargaId: string;
  uidTaxista: string;
  montoRd: number;
  notaAdmin?: string;
}): Promise<void> {
  const uid = args.uidTaxista.trim();
  const recargaId = args.recargaId.trim();
  if (!uid || !recargaId) return;

  await reconciliarBloqueoTaxista(uid);

  const monto = Number(args.montoRd);
  if (Number.isFinite(monto) && monto > 0) {
    try {
      await emitirFiscalRecargaPrepagoSiAplica({
        recargaId,
        uidTaxista: uid,
        montoRd: monto,
        metodoPago: "efectivo",
      });
    } catch (e) {
      logger.error("[completarServiciosTrasRecargaAcreditada] fiscal", {
        recargaId,
        error: String(e),
      });
    }
  }

  await notificarTaxistaRecarga({
    uidTaxista: uid,
    recargaId,
    aprobada: true,
    montoRd: monto,
    notaAdmin: args.notaAdmin,
  });
}

/**
 * Reconciliar el bloqueo operativo es parte del resultado: si falla, el chofer
 * queda bloqueado con saldo acreditado, así que se registra y se reintenta una vez.
 */
async function reconciliarBloqueoTaxista(uidTaxista: string): Promise<boolean> {
  const uid = uidTaxista.trim();
  if (!uid) return true;
  for (let intento = 0; intento < 2; intento++) {
    try {
      await syncTaxistaBloqueoOperativo(uid);
      return true;
    } catch (e) {
      console.error("[reconciliarBloqueoTaxista]", uid, intento, e);
    }
  }
  return false;
}

type AprobarRecargaResult = {
  ok: true;
  recargaId: string;
  uidTaxista: string;
  montoAcreditadoRd: number;
  abonoComisionLegacyRd: number;
  saldoPrepagoIncrementoRd: number;
  alreadyApproved: boolean;
  bloqueoReconciliado: boolean;
  fiscalRecargaEmitido: boolean;
  autoAprobada: boolean;
};

async function procesarAprobacionRecargaComisionInterna(args: {
  recargaId: string;
  actorUid: string;
  notaAdmin: string;
  autoAprobada?: boolean;
}): Promise<AprobarRecargaResult> {
  const recargaId = args.recargaId.trim();
  const actorUid = args.actorUid.trim();
  const notaAdmin = args.notaAdmin.trim();
  if (!recargaId || !actorUid) {
    throw new HttpsError("invalid-argument", "Faltan parámetros de aprobación");
  }

  let uidTaxista = "";
  let montoAcreditado = 0;
  let yaEstabaPagada = false;
  let abonoComisionLegacyRd = 0;
  let saldoPrepagoIncrementoRd = 0;

  await db().runTransaction(async (tx) => {
    try {
      const credit = await acreditarRecargaPrepagoEnTx(tx, {
        recargaId,
        actorUid,
        notaAdmin,
        estadosPermitidos: ["pendiente_verificacion"],
        metodoVerificacion: "admin",
      });
      uidTaxista = credit.uidTaxista;
      yaEstabaPagada = credit.yaEstabaPagada;
      montoAcreditado = credit.montoAcreditado;
      abonoComisionLegacyRd = credit.abonoComisionLegacyRd;
      saldoPrepagoIncrementoRd = credit.saldoPrepagoIncrementoRd;
    } catch (e) {
      const msg = e instanceof Error ? e.message : String(e);
      if (msg.includes("no encontrada")) throw new HttpsError("not-found", msg);
      throw new HttpsError("failed-precondition", msg);
    }
  });

  const bloqueoReconciliado = await reconciliarBloqueoTaxista(uidTaxista);

  let referenciaDeposito = "";
  try {
    const recMeta = await db().collection("recargas_comision_taxista").doc(recargaId).get();
    referenciaDeposito = String((recMeta.data() as AnyMap | undefined)?.referenciaDeposito ?? "").trim();
  } catch (_) {
    /* no bloquea aprobación */
  }

  logAdminAudit({
    action: args.autoAprobada ? "approve_recarga_comision_auto" : "approve_recarga_comision",
    actorUid,
    resourceType: "recarga_comision_taxista",
    resourceId: recargaId,
    metadata: {
      uidTaxista,
      montoAcreditadoRd: Number(montoAcreditado.toFixed(2)),
      abonoComisionLegacyRd: Number(abonoComisionLegacyRd.toFixed(2)),
      saldoPrepagoIncrementoRd: Number(saldoPrepagoIncrementoRd.toFixed(2)),
      notaAdminLen: notaAdmin.length,
      reintentoIdempotente: yaEstabaPagada,
      bloqueoReconciliado,
      autoAprobada: args.autoAprobada === true,
      umbralAutoRd: RECARGA_AUTO_APROBACION_MAX_MONTO_RD,
      ...(referenciaDeposito ? { referenciaDeposito } : {}),
    },
  });

  let fiscalRecargaEmitido = false;
  if (!yaEstabaPagada && montoAcreditado > 0) {
    const fiscalRes = await emitirFiscalRecargaPrepagoSiAplica({
      recargaId,
      uidTaxista,
      montoRd: montoAcreditado,
      metodoPago: "efectivo",
    });
    fiscalRecargaEmitido = fiscalRes.emitido;
    await notificarTaxistaRecarga({
      uidTaxista,
      recargaId,
      aprobada: true,
      montoRd: montoAcreditado,
    });
  }

  return {
    ok: true,
    recargaId,
    uidTaxista,
    montoAcreditadoRd: Number(montoAcreditado.toFixed(2)),
    abonoComisionLegacyRd: Number(abonoComisionLegacyRd.toFixed(2)),
    saldoPrepagoIncrementoRd: Number(saldoPrepagoIncrementoRd.toFixed(2)),
    alreadyApproved: yaEstabaPagada,
    bloqueoReconciliado,
    fiscalRecargaEmitido,
    autoAprobada: args.autoAprobada === true,
  };
}

export const approveRecargaComision = onCall(
  { secrets: pronesoftRuntimeSecrets },
  async (request) => {
    if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
    const actorUid = request.auth.uid;
    await assertAdmin(actorUid);

    const recargaId = typeof request.data?.recargaId === "string" ? request.data.recargaId.trim() : "";
    const notaAdmin = typeof request.data?.notaAdmin === "string" ? request.data.notaAdmin.trim() : "";
    if (!recargaId) throw new HttpsError("invalid-argument", "Falta recargaId");

    return procesarAprobacionRecargaComisionInterna({
      recargaId,
      actorUid,
      notaAdmin,
      autoAprobada: false,
    });
  },
);

/** Auto-aprobación en servidor (no reemplaza admin para montos ≥ umbral). */
export const onRecargaComisionTaxistaCreadaAutoAprobar = onDocumentCreated(
  {
    document: "recargas_comision_taxista/{recargaId}",
    secrets: pronesoftRuntimeSecrets,
  },
  async (event) => {
    const recargaId = String(event.params?.recargaId ?? "").trim();
    const data = event.data?.data() as AnyMap | undefined;
    if (!recargaId || !data) return;

    const uidTaxista = String(data.uidTaxista ?? "").trim();
    if (!uidTaxista) return;

    const uSnap = await db().collection("usuarios").doc(uidTaxista).get();
    const elig = elegibleAutoAprobacionRecargaPrepago(data, uSnap.data() as AnyMap | undefined);
    if (!elig.elegible) {
      logger.info("[onRecargaComisionTaxistaCreadaAutoAprobar] omitido", {
        recargaId,
        uidTaxista,
        razon: elig.razon,
      });
      return;
    }

    try {
      const res = await procesarAprobacionRecargaComisionInterna({
        recargaId,
        actorUid: RECARGA_AUTO_APROBACION_ACTOR_UID,
        notaAdmin:
          `Auto-aprobación: monto < RD$${RECARGA_AUTO_APROBACION_MAX_MONTO_RD}, ` +
          "transferencia con datos bancarios completos en perfil.",
        autoAprobada: true,
      });
      logger.info("[onRecargaComisionTaxistaCreadaAutoAprobar] ok", {
        recargaId,
        uidTaxista,
        montoAcreditadoRd: res.montoAcreditadoRd,
      });
    } catch (e) {
      logger.warn("[onRecargaComisionTaxistaCreadaAutoAprobar] fallo", {
        recargaId,
        uidTaxista,
        error: String(e),
      });
    }
  },
);

export const rejectRecargaComision = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  const actorUid = request.auth.uid;
  await assertAdmin(actorUid);

  const recargaId = typeof request.data?.recargaId === "string" ? request.data.recargaId.trim() : "";
  const notaAdminRaw = typeof request.data?.notaAdmin === "string" ? request.data.notaAdmin.trim() : "";
  const notaAdmin = notaAdminRaw || "Comprobante no válido";
  if (!recargaId) throw new HttpsError("invalid-argument", "Falta recargaId");

  const recRef = db().collection("recargas_comision_taxista").doc(recargaId);
  let uidTaxista = "";
  let yaEstabaRechazada = false;

  await db().runTransaction(async (tx) => {
    const recSnap = await tx.get(recRef);
    if (!recSnap.exists) throw new HttpsError("not-found", "Recarga no encontrada");
    const m = (recSnap.data() ?? {}) as AnyMap;
    // Se lee siempre: sin uid no se puede reconciliar el bloqueo ni auditar.
    uidTaxista = String(m.uidTaxista ?? "").trim();
    const estado = String(m.estado ?? "").trim().toLowerCase();
    if (estado === "rechazado") {
      yaEstabaRechazada = true;
      return;
    }
    if (estado === "pagado") throw new HttpsError("failed-precondition", "Recarga ya aprobada");
    if (estado !== "pendiente_verificacion") {
      throw new HttpsError("failed-precondition", "Recarga no está pendiente de verificación");
    }
    tx.update(recRef, {
      estado: "rechazado",
      rechazadoPor: actorUid,
      rechazadoEn: FieldValue.serverTimestamp(),
      notaAdmin,
      updatedAt: FieldValue.serverTimestamp(),
    });
  });

  const bloqueoReconciliado = await reconciliarBloqueoTaxista(uidTaxista);

  if (!yaEstabaRechazada) {
    logAdminAudit({
      action: "reject_recarga_comision",
      actorUid,
      resourceType: "recarga_comision_taxista",
      resourceId: recargaId,
      metadata: { uidTaxista, notaAdminLen: notaAdmin.length, bloqueoReconciliado },
    });
    await notificarTaxistaRecarga({
      uidTaxista,
      recargaId,
      aprobada: false,
      notaAdmin,
    });
  }

  return { ok: true, recargaId, uidTaxista, alreadyRejected: yaEstabaRechazada, bloqueoReconciliado };
});