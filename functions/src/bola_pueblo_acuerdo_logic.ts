import { FieldValue, getFirestore, type Firestore, type Transaction } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";
import { randomInt } from "crypto";
import {
  comisionCentsDesdePrecioCents,
  getComisionViajePorcentajeCached,
} from "./comision_viaje_pct.js";

export type AnyMap = Record<string, unknown>;

export function esRolTaxistaBola(r: string): boolean {
  const x = (r || "").trim().toLowerCase();
  return x === "taxista" || x === "driver";
}

export function generarCodigoVerificacionBola(): string {
  return String(randomInt(100000, 1000000));
}

export async function comisionDesdeMontoAcordadoBola(montoAcordado: number): Promise<{
  comisionPct: number;
  comision: number;
  gananciaNeta: number;
  precioCents: number;
  comisionCents: number;
  gananciaCents: number;
}> {
  const pctLabel = await getComisionViajePorcentajeCached();
  const comisionPct = pctLabel / 100;
  const precioCents = Math.round(montoAcordado * 100);
  const comisionCents = comisionCentsDesdePrecioCents(precioCents, pctLabel);
  const comision = Number.parseFloat((comisionCents / 100).toFixed(2));
  const gananciaCents = Math.max(0, precioCents - comisionCents);
  const gananciaNeta = Number.parseFloat((gananciaCents / 100).toFixed(2));
  return {
    comisionPct,
    comision,
    gananciaNeta,
    precioCents,
    comisionCents,
    gananciaCents,
  };
}

/** Exportado para tests. */
export function montoDentroDeRangoBola(
  montoRd: number,
  minRd: number,
  maxRd: number,
): boolean {
  if (!Number.isFinite(montoRd) || montoRd <= 0) return false;
  if (!Number.isFinite(minRd) || !Number.isFinite(maxRd)) return false;
  if (minRd <= 0 || maxRd <= 0) return true;
  return montoRd >= minRd - 1e-6 && montoRd <= maxRd + 1e-6;
}

/** Contraoferta: hasta +25% sobre ofertaMaxRd (misma regla que cliente Flutter). */
export const CONTRAOFERTA_FLEX_FACTOR_SOBRE_MAX = 1.25;

export function topeContraofertaFlexible(maxRd: number): number {
  if (!Number.isFinite(maxRd) || maxRd <= 0) return maxRd;
  return Math.round(maxRd * CONTRAOFERTA_FLEX_FACTOR_SOBRE_MAX * 100) / 100;
}

export function montoDentroDeRangoContraofertaBola(
  montoRd: number,
  minRd: number,
  maxRd: number,
): boolean {
  if (!Number.isFinite(montoRd) || montoRd <= 0) return false;
  if (!Number.isFinite(minRd) || !Number.isFinite(maxRd)) return false;
  if (minRd <= 0 && maxRd <= 0) return true;
  if (minRd > 0 && montoRd < minRd - 1e-6) return false;
  const flex = topeContraofertaFlexible(maxRd);
  if (flex > 0 && montoRd > flex + 1e-6) return false;
  return true;
}

export function exigirMontoEnRangoBola(montoRd: number, minRd: number, maxRd: number): void {
  if (!montoDentroDeRangoBola(montoRd, minRd, maxRd)) {
    throw new HttpsError(
      "invalid-argument",
      "El monto debe estar entre el mínimo y el máximo permitidos para esta publicación.",
    );
  }
}

export function esAcuerdoIdempotente(
  pub: AnyMap,
  ofertaId: string,
  actorUid: string,
): boolean {
  if (String(pub.estado ?? "") !== "acordada") return false;
  if (String(pub.ofertaAceptadaId ?? "") !== ofertaId) return false;
  const u = actorUid.trim();
  if (!u) return false;
  const createdBy = String(pub.createdByUid ?? "").trim();
  const uidTx = String(pub.uidTaxista ?? "").trim();
  const uidCli = String(pub.uidCliente ?? "").trim();
  return u === createdBy || u === uidTx || u === uidCli;
}

export type ModoAcuerdoBola =
  | "oferta_publicador"
  | "contraoferta_cliente_taxista"
  | "contraoferta_conductor_cliente";

export type AcuerdoBolaTxResult = {
  idempotent: boolean;
  montoAcordado: number;
  uidTaxista: string;
  uidCliente: string;
  codigo: string;
  comisionPct: number;
  comision: number;
  gananciaNeta: number;
  precioCents: number;
  comisionCents: number;
  gananciaCents: number;
};

function validarOfertaEstandar(pub: AnyMap, ofData: AnyMap): {
  uidTaxista: string;
  uidCliente: string;
  montoAcordado: number;
} {
  if (
    ofData.esContraofertaCliente === true ||
    ofData.esContraofertaConductor === true
  ) {
    throw new HttpsError(
      "failed-precondition",
      "Usá el flujo de contraoferta para aceptar este monto.",
    );
  }
  const createdByUid = String(pub.createdByUid ?? "");
  const createdByRol = String(pub.createdByRol ?? "").toLowerCase();
  const offerUid = String(ofData.fromUid ?? "");
  const offerRol = String(ofData.fromRol ?? "").toLowerCase();

  let uidTaxista = "";
  let uidCliente = "";
  if (esRolTaxistaBola(createdByRol)) {
    uidTaxista = createdByUid;
    uidCliente = offerUid;
  } else if (esRolTaxistaBola(offerRol)) {
    uidTaxista = offerUid;
    uidCliente = createdByUid;
  }
  if (!uidTaxista || !uidCliente) {
    throw new HttpsError(
      "failed-precondition",
      "No se pudo asignar cliente y conductor. La oferta debe ser de un conductor (rol taxista o driver).",
    );
  }

  const tipoPub = String(pub.tipo ?? "").trim().toLowerCase();
  if (tipoPub === "oferta") {
    if (!esRolTaxistaBola(createdByRol)) {
      throw new HttpsError(
        "failed-precondition",
        "«Voy para» debe ser una publicación de conductor.",
      );
    }
    if (esRolTaxistaBola(offerRol)) {
      throw new HttpsError(
        "failed-precondition",
        "Solo un pasajero puede quedar vinculado a esta ruta.",
      );
    }
  } else if (tipoPub === "pedido") {
    if (esRolTaxistaBola(createdByRol)) {
      throw new HttpsError(
        "failed-precondition",
        "Un pedido Bola debe ser del pasajero.",
      );
    }
    if (!esRolTaxistaBola(offerRol)) {
      throw new HttpsError(
        "failed-precondition",
        "Solo se puede aceptar una oferta de conductor en un pedido.",
      );
    }
  }

  const montoAcordado = Number(ofData.montoRd ?? 0);
  if (!(montoAcordado > 0)) {
    throw new HttpsError("invalid-argument", "Monto acordado inválido.");
  }
  return { uidTaxista, uidCliente, montoAcordado };
}

function validarContraofertaCliente(pub: AnyMap, ofData: AnyMap, uidTaxista: string): {
  uidTaxista: string;
  uidCliente: string;
  montoAcordado: number;
} {
  if (String(pub.tipo ?? "") !== "pedido") {
    throw new HttpsError("failed-precondition", "Solo aplica a publicaciones tipo pedido.");
  }
  if (esRolTaxistaBola(String(pub.createdByRol ?? "").toLowerCase())) {
    throw new HttpsError("failed-precondition", "El pedido debe ser del pasajero.");
  }
  if (ofData.esContraofertaCliente !== true) {
    throw new HttpsError("invalid-argument", "Esta fila no es una contraoferta del pasajero.");
  }
  if (String(ofData.contraOfertaParaUid ?? "") !== uidTaxista) {
    throw new HttpsError("permission-denied", "Solo el conductor indicado puede aceptar esta contraoferta.");
  }
  const uidCliente = String(pub.createdByUid ?? "");
  if (String(ofData.fromUid ?? "") !== uidCliente) {
    throw new HttpsError("failed-precondition", "La contraoferta no coincide con el publicador del pedido.");
  }
  const montoAcordado = Number(ofData.montoRd ?? 0);
  if (!(montoAcordado > 0)) {
    throw new HttpsError("invalid-argument", "Monto inválido.");
  }
  return { uidTaxista, uidCliente, montoAcordado };
}

function validarContraofertaConductor(pub: AnyMap, ofData: AnyMap, uidCliente: string): {
  uidTaxista: string;
  uidCliente: string;
  montoAcordado: number;
} {
  if (String(pub.tipo ?? "") !== "oferta") {
    throw new HttpsError("failed-precondition", "Solo aplica a publicaciones tipo oferta.");
  }
  if (!esRolTaxistaBola(String(pub.createdByRol ?? "").toLowerCase())) {
    throw new HttpsError("failed-precondition", "La publicación debe ser del conductor.");
  }
  if (ofData.esContraofertaConductor !== true) {
    throw new HttpsError("invalid-argument", "Esta fila no es una contraoferta del conductor.");
  }
  if (String(ofData.contraOfertaParaUid ?? "") !== uidCliente) {
    throw new HttpsError("permission-denied", "Solo el pasajero indicado puede aceptar esta contraoferta.");
  }
  const uidTaxista = String(pub.createdByUid ?? "");
  if (String(ofData.fromUid ?? "") !== uidTaxista) {
    throw new HttpsError("failed-precondition", "La contraoferta no coincide con el conductor publicador.");
  }
  const montoAcordado = Number(ofData.montoRd ?? 0);
  if (!(montoAcordado > 0)) {
    throw new HttpsError("invalid-argument", "Monto inválido.");
  }
  return { uidTaxista, uidCliente, montoAcordado };
}

function patchPubAcordada(
  ofertaId: string,
  montoAcordado: number,
  comisionCalc: Awaited<ReturnType<typeof comisionDesdeMontoAcordadoBola>>,
  codigo: string,
  uidTaxista: string,
  uidCliente: string,
): AnyMap {
  const { comisionPct, comision, gananciaNeta, precioCents, comisionCents, gananciaCents } =
    comisionCalc;
  return {
    estado: "acordada",
    ofertaAceptadaId: ofertaId,
    montoAcordadoRd: Number.parseFloat(montoAcordado.toFixed(2)),
    comisionPct,
    comisionRd: comision,
    gananciaNetaChoferRd: gananciaNeta,
    uidTaxista,
    uidCliente,
    estadoViajeBola: "acordada",
    codigoVerificacionBola: codigo,
    codigoGeneradoEn: FieldValue.serverTimestamp(),
    codigoVerificado: false,
    codigoVerificadoEn: FieldValue.delete(),
    metodoPago: "efectivo",
    metodoPagoUpdatedAt: FieldValue.serverTimestamp(),
    pickupConfirmadoTaxista: false,
    pickupConfirmadoTaxistaEn: FieldValue.delete(),
    acordadaEn: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
  };
}

export async function ejecutarAcuerdoBolaEnTransaccion(params: {
  db: Firestore;
  bolaId: string;
  ofertaId: string;
  actorUid: string;
  modo: ModoAcuerdoBola;
  /** Solo oferta_publicador: debe ser createdByUid */
  publicadorUid?: string;
}): Promise<AcuerdoBolaTxResult> {
  const { db, bolaId, ofertaId, actorUid, modo } = params;
  const pubRef = db.collection("bolas_pueblo").doc(bolaId);
  const ofRef = pubRef.collection("ofertas").doc(ofertaId);

  let out: AcuerdoBolaTxResult | null = null;

  await db.runTransaction(async (tx: Transaction) => {
    const pubSnap = await tx.get(pubRef);
    if (!pubSnap.exists) {
      throw new HttpsError("not-found", "Publicación no encontrada.");
    }
    const pub = pubSnap.data()! as AnyMap;

    if (esAcuerdoIdempotente(pub, ofertaId, actorUid)) {
      const montoAcordado = Number(pub.montoAcordadoRd ?? 0);
      out = {
        idempotent: true,
        montoAcordado,
        uidTaxista: String(pub.uidTaxista ?? ""),
        uidCliente: String(pub.uidCliente ?? ""),
        codigo: String(pub.codigoVerificacionBola ?? ""),
        comisionPct: Number(pub.comisionPct ?? 0),
        comision: Number(pub.comisionRd ?? 0),
        gananciaNeta: Number(pub.gananciaNetaChoferRd ?? 0),
        precioCents: Math.round(montoAcordado * 100),
        comisionCents: Math.round(Number(pub.comisionRd ?? 0) * 100),
        gananciaCents: Math.round(Number(pub.gananciaNetaChoferRd ?? 0) * 100),
      };
      return;
    }

    const estado = String(pub.estado ?? "");
    if (estado === "acordada") {
      throw new HttpsError(
        "failed-precondition",
        "Este pedido ya fue aceptado con otra oferta.",
      );
    }
    if (estado !== "abierta") {
      throw new HttpsError(
        "failed-precondition",
        "Esta publicación ya no está abierta.",
      );
    }

    if (modo === "oferta_publicador") {
      const createdByUid = String(pub.createdByUid ?? "");
      if (createdByUid !== actorUid) {
        throw new HttpsError(
          "permission-denied",
          "Solo quien publicó puede aceptar una oferta.",
        );
      }
    }

    const ofSnap = await tx.get(ofRef);
    if (!ofSnap.exists) {
      throw new HttpsError("not-found", "Oferta no encontrada.");
    }
    const ofData = ofSnap.data()! as AnyMap;
    if (String(ofData.estado ?? "") !== "pendiente") {
      throw new HttpsError(
        "failed-precondition",
        "Esta oferta ya no está pendiente.",
      );
    }

    let parties: { uidTaxista: string; uidCliente: string; montoAcordado: number };
    switch (modo) {
      case "oferta_publicador":
        parties = validarOfertaEstandar(pub, ofData);
        break;
      case "contraoferta_cliente_taxista":
        parties = validarContraofertaCliente(pub, ofData, actorUid);
        break;
      case "contraoferta_conductor_cliente":
        parties = validarContraofertaConductor(pub, ofData, actorUid);
        break;
      default:
        throw new HttpsError("internal", "Modo de acuerdo inválido.");
    }

    const { uidTaxista, uidCliente, montoAcordado } = parties;
    const comisionCalc = await comisionDesdeMontoAcordadoBola(montoAcordado);
    const codigo = generarCodigoVerificacionBola();

    tx.set(
      pubRef,
      patchPubAcordada(ofertaId, montoAcordado, comisionCalc, codigo, uidTaxista, uidCliente),
      { merge: true },
    );
    tx.set(
      ofRef,
      { estado: "aceptada", updatedAt: FieldValue.serverTimestamp() },
      { merge: true },
    );

    out = {
      idempotent: false,
      montoAcordado,
      uidTaxista,
      uidCliente,
      codigo,
      ...comisionCalc,
    };
  });

  if (!out) {
    throw new HttpsError("internal", "No se pudo completar el acuerdo.");
  }
  return out;
}

export async function rechazarOtrasOfertasTrasAcuerdo(
  db: Firestore,
  bolaId: string,
  ofertaAceptadaId: string,
): Promise<void> {
  const pubRef = db.collection("bolas_pueblo").doc(bolaId);
  const ofertasSnap = await pubRef.collection("ofertas").get();
  const batch = db.batch();
  for (const d of ofertasSnap.docs) {
    if (d.id === ofertaAceptadaId) continue;
    const st = String(d.data().estado ?? "");
    if (st === "pendiente") {
      batch.set(
        d.ref,
        { estado: "rechazada", updatedAt: FieldValue.serverTimestamp() },
        { merge: true },
      );
    }
  }
  await batch.commit();
}

export type EspejoSyncBolaResult = {
  ok: boolean;
  viajeEspejoId?: string;
  codigo: "ok" | "sin_espejo" | "idempotent_skip";
};

export async function sincronizarViajeEspejoTrasAcuerdoBola(
  db: Firestore,
  bolaId: string,
  pubAntes: AnyMap,
  result: AcuerdoBolaTxResult,
): Promise<EspejoSyncBolaResult> {
  if (result.idempotent) {
    const prev = String(pubAntes.viajeEspejoId ?? "").trim();
    return {
      ok: true,
      codigo: "idempotent_skip",
      ...(prev ? { viajeEspejoId: prev } : {}),
    };
  }

  const pubRef = db.collection("bolas_pueblo").doc(bolaId);

  const {
    uidTaxista,
    uidCliente,
    montoAcordado,
    comision,
    gananciaNeta,
    precioCents,
    comisionCents,
    gananciaCents,
    codigo,
  } = result;

  const viajesSnap = await db
    .collection("viajes")
    .where("bolaPuebloId", "==", bolaId)
    .limit(8)
    .get();

  if (viajesSnap.empty) {
    await pubRef.set(
      {
        errorSync: true,
        errorSyncViajeEspejo: true,
        errorSyncViajeEspejoDetalle:
          "No se encontró el viaje espejo al acordar. Reintentá desde el tablero o contactá soporte.",
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
    return { ok: false, codigo: "sin_espejo" };
  }

  const uSnap = await db.collection("usuarios").doc(uidTaxista).get();
  const ud = uSnap.data() ?? {};
  const nombreTaxista = String(ud.nombre ?? "").trim() || "Conductor";
  const telefonoTx = String(ud.telefono ?? "").trim();
  const placaTx = String(ud.placa ?? "").trim();

  const viajePatch: Record<string, unknown> = {
    bolaNegociacionAbierta: false,
    uidTaxista,
    taxistaId: uidTaxista,
    uidCliente,
    clienteId: uidCliente,
    nombreTaxista,
    telefono: telefonoTx,
    telefonoTaxista: telefonoTx,
    placa: placaTx,
    precio: Number.parseFloat(montoAcordado.toFixed(2)),
    comision: Number.parseFloat(comision.toFixed(2)),
    gananciaTaxista: Number.parseFloat(gananciaNeta.toFixed(2)),
    precio_cents: precioCents,
    comision_cents: comisionCents,
    ganancia_cents: gananciaCents,
    estado: "aceptado",
    aceptado: true,
    activo: true,
    codigoVerificacion: codigo,
    codigoVerificado: false,
    updatedAt: FieldValue.serverTimestamp(),
    actualizadoEn: FieldValue.serverTimestamp(),
  };

  const primaryViajeId = viajesSnap.docs[0].id;
  for (const v of viajesSnap.docs) {
    await v.ref.set(viajePatch, { merge: true });
  }

  await db.collection("usuarios").doc(uidTaxista).set(
    {
      viajeActivoId: primaryViajeId,
      updatedAt: FieldValue.serverTimestamp(),
      actualizadoEn: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );
  await db.collection("usuarios").doc(uidCliente).set(
    {
      viajeActivoId: primaryViajeId,
      updatedAt: FieldValue.serverTimestamp(),
      actualizadoEn: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );

  const patchPub: Record<string, unknown> = {
    viajeEspejoId: primaryViajeId,
    errorSync: false,
    errorSyncViajeEspejo: false,
    errorSyncViajeEspejoDetalle: FieldValue.delete(),
    updatedAt: FieldValue.serverTimestamp(),
  };
  await pubRef.set(patchPub, { merge: true });

  return { ok: true, viajeEspejoId: primaryViajeId, codigo: "ok" };
}

export function dbBola(): Firestore {
  return getFirestore();
}