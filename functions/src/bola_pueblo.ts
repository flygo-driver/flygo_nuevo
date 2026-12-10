import { onCall, HttpsError } from "firebase-functions/v2/https";
import { onDocumentCreated } from "firebase-functions/v2/firestore";
import { FieldValue, getFirestore, type Firestore } from "firebase-admin/firestore";

import { getFinanceConfig, syncTaxistaComisionTrasBola } from "./finance.js";
import {
  debitarComisionBolaPuebloEnTx,
  sincronizarFiscalBolaDesdeViajeEspejo,
} from "./taxista_prepago_ledger.js";
import {
  ejecutarAcuerdoBolaEnTransaccion,
  exigirMontoEnRangoBola,
  montoDentroDeRangoBola,
  montoDentroDeRangoContraofertaBola,
  rechazarOtrasOfertasTrasAcuerdo,
  sincronizarViajeEspejoTrasAcuerdoBola,
  type AcuerdoBolaTxResult,
  type AnyMap,
} from "./bola_pueblo_acuerdo_logic.js";
import {
  asegurarViajeEspejoBola,
  lanzarErrorEspejoBolaNoCreado,
  revertirAcuerdoBolaPorFalloEspejo,
  viajeEspejoBolaUtilizable,
} from "./bola_pueblo_espejo_logic.js";

function esRolTaxista(r: string): boolean {
  const x = (r || "").trim().toLowerCase();
  return x === "taxista" || x === "driver";
}

async function rolUsuario(db: Firestore, uid: string): Promise<string> {
  const snap = await db.collection("usuarios").doc(uid).get();
  const r = snap.data()?.rol;
  return typeof r === "string" ? r.trim().toLowerCase() : "";
}

async function espejoBolaSincronizadoTrasAcuerdo(params: {
  db: Firestore;
  bolaId: string;
  ofertaId: string;
  pubAntes: AnyMap;
  result: AcuerdoBolaTxResult;
}): Promise<string> {
  const { db, bolaId, ofertaId, pubAntes, result } = params;
  const pubSnap = await db.collection("bolas_pueblo").doc(bolaId).get();
  const pubMerged: AnyMap = {
    ...pubAntes,
    ...(pubSnap.exists ? (pubSnap.data() as AnyMap) : {}),
  };

  const ensured = await asegurarViajeEspejoBola(
    db,
    bolaId,
    pubMerged,
    result.uidCliente,
    result.montoAcordado,
  );
  if (!ensured) {
    await revertirAcuerdoBolaPorFalloEspejo(db, bolaId, ofertaId, {
      uidTaxista: result.uidTaxista,
      uidCliente: result.uidCliente,
    });
    lanzarErrorEspejoBolaNoCreado();
  }

  const sync = await sincronizarViajeEspejoTrasAcuerdoBola(
    db,
    bolaId,
    pubAntes,
    result,
  );
  if (!sync.ok || !sync.viajeEspejoId) {
    await revertirAcuerdoBolaPorFalloEspejo(db, bolaId, ofertaId, {
      uidTaxista: result.uidTaxista,
      uidCliente: result.uidCliente,
    });
    lanzarErrorEspejoBolaNoCreado();
  }
  return sync.viajeEspejoId;
}

async function acuerdoBolaConEspejo(params: {
  db: Firestore;
  bolaId: string;
  ofertaId: string;
  actorUid: string;
  modo: Parameters<typeof ejecutarAcuerdoBolaEnTransaccion>[0]["modo"];
  pubAntes: AnyMap;
}): Promise<{
  idempotent: boolean;
  espejoSincronizado: boolean;
  viajeEspejoId: string;
}> {
  const { db, bolaId, ofertaId, actorUid, modo, pubAntes } = params;
  const result: AcuerdoBolaTxResult = await ejecutarAcuerdoBolaEnTransaccion({
    db,
    bolaId,
    ofertaId,
    actorUid,
    modo,
  });

  if (result.idempotent) {
    const prevEspejo = String(pubAntes.viajeEspejoId ?? "").trim();
    let viajeOk = false;
    if (prevEspejo) {
      const vSnap = await db.collection("viajes").doc(prevEspejo).get();
      viajeOk =
        vSnap.exists &&
        viajeEspejoBolaUtilizable(vSnap.data() as AnyMap);
    }
    if (viajeOk) {
      return {
        idempotent: true,
        espejoSincronizado: true,
        viajeEspejoId: prevEspejo,
      };
    }
    const viajeEspejoId = await espejoBolaSincronizadoTrasAcuerdo({
      db,
      bolaId,
      ofertaId,
      pubAntes,
      result,
    });
    return {
      idempotent: true,
      espejoSincronizado: true,
      viajeEspejoId,
    };
  }

  await rechazarOtrasOfertasTrasAcuerdo(db, bolaId, ofertaId);
  const viajeEspejoId = await espejoBolaSincronizadoTrasAcuerdo({
    db,
    bolaId,
    ofertaId,
    pubAntes,
    result,
  });
  return {
    idempotent: false,
    espejoSincronizado: true,
    viajeEspejoId,
  };
}

/** Borra bola + ofertas + viaje espejo (pruebas / publicación retirada por el dueño). */
async function borrarBolaPuebloCompleta(
  db: Firestore,
  bolaId: string,
  opts: {
    viajeEspejoId?: string;
    uidsLimpiarViajeActivo?: string[];
  } = {},
): Promise<void> {
  const ref = db.collection("bolas_pueblo").doc(bolaId);
  const ofertasSnap = await ref.collection("ofertas").get();
  let batch = db.batch();
  let ops = 0;
  for (const doc of ofertasSnap.docs) {
    batch.delete(doc.ref);
    ops++;
    if (ops >= 450) {
      await batch.commit();
      batch = db.batch();
      ops = 0;
    }
  }
  batch.delete(ref);
  await batch.commit();

  const viajeEspejoId = String(opts.viajeEspejoId ?? "").trim();
  if (viajeEspejoId) {
    try {
      await db.collection("viajes").doc(viajeEspejoId).delete();
    } catch (e) {
      console.error("[borrarBolaPuebloCompleta] viaje", viajeEspejoId, e);
    }
  }

  const uids = [
    ...new Set((opts.uidsLimpiarViajeActivo ?? []).filter((x) => x.length > 0)),
  ];
  await Promise.all(
    uids.map((u) =>
      db.collection("usuarios").doc(u).set(
        {
          viajeActivoId: "",
          siguienteViajeId: "",
          updatedAt: FieldValue.serverTimestamp(),
          actualizadoEn: FieldValue.serverTimestamp(),
        },
        { merge: true },
      ),
    ),
  );
}

/**
 * Aceptar oferta en Bola Ahorro (servidor).
 * Transacción: solo `estado === abierta'`; idempotente si ya se aceptó la misma oferta.
 */
export const aceptarOfertaBola = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
  }

  const bolaId = String(request.data?.bolaId ?? "").trim();
  const ofertaId = String(request.data?.ofertaId ?? "").trim();
  if (!bolaId || !ofertaId) {
    throw new HttpsError("invalid-argument", "Faltan bolaId u ofertaId.");
  }

  const db = getFirestore();
  const pubSnap = await db.collection("bolas_pueblo").doc(bolaId).get();
  const pubAntes: AnyMap = pubSnap.exists ? (pubSnap.data() as AnyMap) : {};

  const out = await acuerdoBolaConEspejo({
    db,
    bolaId,
    ofertaId,
    actorUid: uid,
    modo: "oferta_publicador",
    pubAntes,
  });

  return {
    ok: true,
    idempotent: out.idempotent,
    espejoSincronizado: true,
    viajeEspejoId: out.viajeEspejoId,
  };
});

/**
 * Conductor acepta la contraoferta del pasajero (pedido): el pasajero publicó un monto distinto al de la oferta del chofer.
 */
export const aceptarContraofertaClienteBola = onCall(async (request) => {
  const uidTaxista = request.auth?.uid;
  if (!uidTaxista) {
    throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
  }

  const bolaId = String(request.data?.bolaId ?? "").trim();
  const ofertaId = String(request.data?.ofertaId ?? "").trim();
  if (!bolaId || !ofertaId) {
    throw new HttpsError("invalid-argument", "Faltan bolaId u ofertaId.");
  }

  const db = getFirestore();
  const callerRol = await rolUsuario(db, uidTaxista);
  if (!esRolTaxista(callerRol)) {
    throw new HttpsError("permission-denied", "Solo conductores pueden aceptar esta contraoferta.");
  }

  const pubSnap = await db.collection("bolas_pueblo").doc(bolaId).get();
  const pubAntes: AnyMap = pubSnap.exists ? (pubSnap.data() as AnyMap) : {};

  const out = await acuerdoBolaConEspejo({
    db,
    bolaId,
    ofertaId,
    actorUid: uidTaxista,
    modo: "contraoferta_cliente_taxista",
    pubAntes,
  });

  return {
    ok: true,
    idempotent: out.idempotent,
    espejoSincronizado: true,
    viajeEspejoId: out.viajeEspejoId,
  };
});

/**
 * Pasajero acepta la contraoferta del conductor («Voy para»): el conductor publicó otro monto.
 */
export const aceptarContraofertaConductorBola = onCall(async (request) => {
  const uidCliente = request.auth?.uid;
  if (!uidCliente) {
    throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
  }

  const bolaId = String(request.data?.bolaId ?? "").trim();
  const ofertaId = String(request.data?.ofertaId ?? "").trim();
  if (!bolaId || !ofertaId) {
    throw new HttpsError("invalid-argument", "Faltan bolaId u ofertaId.");
  }

  const db = getFirestore();
  const callerRol = await rolUsuario(db, uidCliente);
  if (callerRol !== "cliente") {
    throw new HttpsError("permission-denied", "Solo pasajeros pueden aceptar esta contraoferta.");
  }

  const pubSnap = await db.collection("bolas_pueblo").doc(bolaId).get();
  const pubAntes: AnyMap = pubSnap.exists ? (pubSnap.data() as AnyMap) : {};

  const out = await acuerdoBolaConEspejo({
    db,
    bolaId,
    ofertaId,
    actorUid: uidCliente,
    modo: "contraoferta_conductor_cliente",
    pubAntes,
  });

  return {
    ok: true,
    idempotent: out.idempotent,
    espejoSincronizado: true,
    viajeEspejoId: out.viajeEspejoId,
  };
});

/**
 * Envía una oferta estándar (no contraoferta): valida monto en servidor y crea el doc.
 */
export const enviarOfertaBola = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
  }

  const bolaId = String(request.data?.bolaId ?? "").trim();
  const fromNombre = String(request.data?.fromNombre ?? "").trim();
  const fromRol = String(request.data?.fromRol ?? "").trim().toLowerCase();
  const mensaje = String(request.data?.mensaje ?? "").trim();
  const montoRd = Number(request.data?.montoRd ?? 0);

  if (!bolaId) {
    throw new HttpsError("invalid-argument", "Falta bolaId.");
  }
  if (!(montoRd > 0)) {
    throw new HttpsError("invalid-argument", "Monto inválido.");
  }

  const db = getFirestore();
  const pubRef = db.collection("bolas_pueblo").doc(bolaId);
  const pubSnap = await pubRef.get();
  if (!pubSnap.exists) {
    throw new HttpsError("not-found", "Publicación no encontrada.");
  }
  const pub = pubSnap.data()! as AnyMap;
  if (String(pub.estado ?? "") !== "abierta") {
    throw new HttpsError("failed-precondition", "Esta publicación ya no está abierta.");
  }

  const minRd = Number(pub.ofertaMinRd ?? 0);
  const maxRd = Number(pub.ofertaMaxRd ?? 0);
  exigirMontoEnRangoBola(montoRd, minRd, maxRd);

  const tipoPub = String(pub.tipo ?? "").trim().toLowerCase();
  const pendSnap = await pubRef.collection("ofertas").where("estado", "==", "pendiente").get();
  const batch = db.batch();

  for (const d of pendSnap.docs) {
    const m = d.data() as AnyMap;
    const fromUid = String(m.fromUid ?? "");
    if (fromUid !== uid) continue;
    const esContraC = m.esContraofertaCliente === true;
    const esContraT = m.esContraofertaConductor === true;
    if (!esContraC && !esContraT) {
      batch.set(
        d.ref,
        { estado: "retirada", updatedAt: FieldValue.serverTimestamp() },
        { merge: true },
      );
    }
    if (
      (fromRol === "taxista" || fromRol === "driver") &&
      tipoPub === "pedido" &&
      esContraC &&
      String(m.contraOfertaParaUid ?? "") === uid
    ) {
      batch.set(
        d.ref,
        { estado: "retirada", updatedAt: FieldValue.serverTimestamp() },
        { merge: true },
      );
    }
  }

  const nuevaRef = pubRef.collection("ofertas").doc();
  batch.set(nuevaRef, {
    fromUid: uid,
    fromNombre: fromNombre || "Usuario",
    fromRol: fromRol || "cliente",
    montoRd: Number.parseFloat(montoRd.toFixed(2)),
    mensaje,
    estado: "pendiente",
    createdAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
  });

  await batch.commit();
  return { ok: true, ofertaId: nuevaRef.id };
});

/**
 * Defensa en profundidad: contraofertas u escrituras directas deben respetar ofertaMin/Max.
 */
export const validarMontoOfertaBolaOnCreate = onDocumentCreated(
  {
    document: "bolas_pueblo/{bolaId}/ofertas/{ofertaId}",
    region: "us-central1",
  },
  async (event) => {
    const snap = event.data;
    if (!snap) return;

    const ofData = snap.data() as AnyMap;
    const montoRd = Number(ofData.montoRd ?? 0);
    const bolaId = String(event.params.bolaId ?? "").trim();
    if (!bolaId) return;

    const db = getFirestore();
    const pubSnap = await db.collection("bolas_pueblo").doc(bolaId).get();
    if (!pubSnap.exists) {
      await snap.ref.delete();
      return;
    }
    const pub = pubSnap.data()! as AnyMap;
    const minRd = Number(pub.ofertaMinRd ?? 0);
    const maxRd = Number(pub.ofertaMaxRd ?? 0);
    const esContra =
      ofData.esContraofertaCliente === true ||
      ofData.esContraofertaConductor === true;
    const valido = esContra
      ? montoDentroDeRangoContraofertaBola(montoRd, minRd, maxRd)
      : montoDentroDeRangoBola(montoRd, minRd, maxRd);
    if (!valido) {
      console.warn(
        "[validarMontoOfertaBolaOnCreate] monto fuera de rango",
        bolaId,
        snap.id,
        { montoRd, minRd, maxRd, esContra },
      );
      await snap.ref.delete();
    }
  },
);

/**
 * Pasajero rechaza la contraoferta del conductor; la publicación sigue abierta.
 */
export const rechazarContraofertaConductorBola = onCall(async (request) => {
  const uidCliente = request.auth?.uid;
  if (!uidCliente) {
    throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
  }

  const bolaId = String(request.data?.bolaId ?? "").trim();
  const ofertaId = String(request.data?.ofertaId ?? "").trim();
  const motivo = String(request.data?.motivo ?? "").trim();
  if (!bolaId || !ofertaId) {
    throw new HttpsError("invalid-argument", "Faltan bolaId u ofertaId.");
  }

  const db = getFirestore();
  const pubRef = db.collection("bolas_pueblo").doc(bolaId);
  const pubSnap = await pubRef.get();
  if (!pubSnap.exists) {
    throw new HttpsError("not-found", "Publicación no encontrada.");
  }
  const pub = pubSnap.data()!;
  if (pub.estado !== "abierta") {
    throw new HttpsError("failed-precondition", "Esta publicación ya no está abierta.");
  }

  const ofRef = pubRef.collection("ofertas").doc(ofertaId);
  const ofSnap = await ofRef.get();
  if (!ofSnap.exists) {
    throw new HttpsError("not-found", "Oferta no encontrada.");
  }
  const ofData = ofSnap.data()!;
  if (ofData.esContraofertaConductor !== true) {
    throw new HttpsError("invalid-argument", "No es una contraoferta del conductor.");
  }
  if (String(ofData.contraOfertaParaUid ?? "") !== uidCliente) {
    throw new HttpsError("permission-denied", "No podés rechazar esta contraoferta.");
  }
  if (String(ofData.estado ?? "") !== "pendiente") {
    throw new HttpsError("failed-precondition", "Esta contraoferta ya fue respondida.");
  }

  await ofRef.set(
    {
      estado: "rechazada",
      ...(motivo ? { motivoRechazo: motivo } : {}),
      updatedAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );
  return { ok: true };
});

/**
 * Conductor rechaza la contraoferta del pasajero; la bola sigue abierta.
 */
export const rechazarContraofertaClienteBola = onCall(async (request) => {
  const uidTaxista = request.auth?.uid;
  if (!uidTaxista) {
    throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
  }

  const bolaId = String(request.data?.bolaId ?? "").trim();
  const ofertaId = String(request.data?.ofertaId ?? "").trim();
  const motivo = String(request.data?.motivo ?? "").trim();
  if (!bolaId || !ofertaId) {
    throw new HttpsError("invalid-argument", "Faltan bolaId u ofertaId.");
  }

  const db = getFirestore();
  const pubRef = db.collection("bolas_pueblo").doc(bolaId);
  const pubSnap = await pubRef.get();
  if (!pubSnap.exists) {
    throw new HttpsError("not-found", "Publicación no encontrada.");
  }
  const pub = pubSnap.data()!;
  if (pub.estado !== "abierta") {
    throw new HttpsError("failed-precondition", "Esta publicación ya no está abierta.");
  }

  const ofRef = pubRef.collection("ofertas").doc(ofertaId);
  const ofSnap = await ofRef.get();
  if (!ofSnap.exists) {
    throw new HttpsError("not-found", "Oferta no encontrada.");
  }
  const ofData = ofSnap.data()!;
  if (ofData.esContraofertaCliente !== true) {
    throw new HttpsError("invalid-argument", "No es una contraoferta del pasajero.");
  }
  if (String(ofData.contraOfertaParaUid ?? "") !== uidTaxista) {
    throw new HttpsError("permission-denied", "No podés rechazar esta contraoferta.");
  }
  if (String(ofData.estado ?? "") !== "pendiente") {
    throw new HttpsError("failed-precondition", "Esta contraoferta ya fue respondida.");
  }

  await ofRef.set(
    {
      estado: "rechazada",
      ...(motivo ? { motivoRechazo: motivo } : {}),
      updatedAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );
  return { ok: true };
});

/**
 * Cliente o taxista asignados: actualizar forma de pago (evita permission-denied
 * del cliente por diff/merge estricto en reglas de `bolas_pueblo`).
 */
export const actualizarMetodoPagoBola = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
  }
  const bolaId = String(request.data?.bolaId ?? "").trim();
  const metodoRaw = String(request.data?.metodoPago ?? "").trim().toLowerCase();
  if (!bolaId) {
    throw new HttpsError("invalid-argument", "Falta bolaId.");
  }
  if (metodoRaw !== "efectivo" && metodoRaw !== "transferencia" && metodoRaw !== "tarjeta") {
    throw new HttpsError("invalid-argument", "Método de pago inválido.");
  }
  if (metodoRaw === "tarjeta") {
    const financeCfg = await getFinanceConfig();
    if (!financeCfg.pagosConTarjetaAzulHabilitados) {
      throw new HttpsError(
        "failed-precondition",
        "El pago con tarjeta no está habilitado en este momento.",
      );
    }
  }

  const db = getFirestore();
  const ref = db.collection("bolas_pueblo").doc(bolaId);
  const snap = await ref.get();
  if (!snap.exists) {
    throw new HttpsError("not-found", "Publicación no encontrada.");
  }
  const d = snap.data()!;
  const uidTx = String(d.uidTaxista ?? "").trim();
  const uidCli = String(d.uidCliente ?? "").trim();
  const estado = String(d.estado ?? "");

  if (!uidTx || !uidCli) {
    throw new HttpsError("failed-precondition", "Faltan participantes en el acuerdo.");
  }
  if (uid !== uidTx && uid !== uidCli) {
    throw new HttpsError("permission-denied", "Solo el cliente o el conductor asignados.");
  }
  if (estado !== "acordada" && estado !== "en_curso") {
    throw new HttpsError(
      "failed-precondition",
      "Solo se puede cambiar el pago en viaje acordado o en curso.",
    );
  }

  await ref.set(
    {
      metodoPago: metodoRaw,
      metodoPagoUpdatedBy: uid,
      metodoPagoUpdatedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );

  const viajeEspejoId = String(d.viajeEspejoId ?? "").trim();
  if (viajeEspejoId) {
    const metodoViaje =
      metodoRaw === "efectivo"
        ? "Efectivo"
        : metodoRaw === "tarjeta"
          ? "Tarjeta"
          : "Transferencia";
    const viajePatch: Record<string, unknown> = {
      metodoPago: metodoViaje,
      metodoPagoNormalizado: metodoRaw,
      metodoPagoUpdatedBy: uid,
      metodoPagoUpdatedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
      actualizadoEn: FieldValue.serverTimestamp(),
    };
    if (metodoRaw === "tarjeta") {
      viajePatch.estadoPago = "pendiente";
    }
    await db.collection("viajes").doc(viajeEspejoId).set(viajePatch, { merge: true });
  }

  return { ok: true };
});

/**
 * Taxista asignado: confirma abordo en `bolas_pueblo` (servidor).
 * Evita permission-denied por diff/merge estricto en reglas de cliente.
 */
export const confirmarPickupClienteAbordoBola = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
  }
  const bolaId = String(request.data?.bolaId ?? "").trim();
  if (!bolaId) {
    throw new HttpsError("invalid-argument", "Falta bolaId.");
  }

  const db = getFirestore();
  const ref = db.collection("bolas_pueblo").doc(bolaId);
  const snap = await ref.get();
  if (!snap.exists) {
    throw new HttpsError("not-found", "Publicación no encontrada.");
  }
  const d = snap.data()!;
  const uidTx = String(d.uidTaxista ?? "").trim();
  const estado = String(d.estado ?? "");

  if (!uidTx || uidTx !== uid) {
    throw new HttpsError("permission-denied", "Solo el taxista asignado puede confirmar el abordo.");
  }
  if (estado !== "acordada") {
    throw new HttpsError(
      "failed-precondition",
      "Solo aplica mientras el acuerdo está pendiente de iniciar.",
    );
  }

  await ref.set(
    {
      pickupConfirmadoTaxista: true,
      pickupConfirmadoTaxistaEn: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );
  return { ok: true };
});

/**
 * Confirmación de llegada al destino (cliente o taxista). Solo servidor escribe
 * finalizada + comisionAplicada + billetera (reglas bloquean eso al cliente).
 */
export const finalizarBolaPueblo = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
  }
  const bolaId = String(request.data?.bolaId ?? "").trim();
  if (!bolaId) {
    throw new HttpsError("invalid-argument", "Falta bolaId.");
  }

  const db = getFirestore();
  const ref = db.collection("bolas_pueblo").doc(bolaId);

  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) {
      throw new HttpsError("not-found", "Publicación no encontrada.");
    }
    const d = snap.data()!;
    const uidTx = String(d.uidTaxista ?? "").trim();
    const uidCli = String(d.uidCliente ?? "").trim();
    const estado = String(d.estado ?? "");

    if (!uidTx || !uidCli) {
      throw new HttpsError("failed-precondition", "Faltan participantes en el acuerdo.");
    }
    if (uid !== uidTx && uid !== uidCli) {
      throw new HttpsError("permission-denied", "Solo el cliente o el conductor asignados.");
    }
    if (estado !== "en_curso") {
      throw new HttpsError(
        "failed-precondition",
        "Solo se confirma llegada con el traslado en curso.",
      );
    }
    if (d.codigoVerificado !== true) {
      throw new HttpsError(
        "failed-precondition",
        "El inicio del traslado no está verificado.",
      );
    }

    const viajeEspejoId = String(d.viajeEspejoId ?? "").trim();
    let mirrorViajeYaFacturadoEnApp = false;
    if (viajeEspejoId) {
      const vSnap = await tx.get(db.collection("viajes").doc(viajeEspejoId));
      if (vSnap.exists) {
        const vd = (vSnap.data() ?? {}) as Record<string, unknown>;
        if (vd.completado !== true) {
          throw new HttpsError(
            "failed-precondition",
            "Este Bola Ahorro tiene viaje en la app: el cierre y la factura los hace el conductor "
              + "con «Finalizar viaje» en Mi viaje en curso (RAI Driver).",
          );
        }
        mirrorViajeYaFacturadoEnApp = true;
      }
    }

    const comision = Number(d.comisionRd ?? 0);
    if (!Number.isFinite(comision) || comision < 0) {
      throw new HttpsError("failed-precondition", "Comisión inválida en la publicación.");
    }

    const metodoPago = String(d.metodoPago ?? "efectivo").toLowerCase().trim();
    const esEfectivo =
      metodoPago.length === 0 || metodoPago.includes("efectivo");
    const esTarjeta =
      !esEfectivo &&
      (metodoPago.includes("tarjeta") || metodoPago.includes("card"));
    const metodoBola = esEfectivo
      ? "efectivo"
      : esTarjeta
        ? "tarjeta"
        : "transferencia";
    const updates: Record<string, unknown> = {
      updatedAt: FieldValue.serverTimestamp(),
      metodoPago: metodoBola,
    };
    if (uid === uidTx) {
      updates.confirmacionTaxistaFinal = true;
      updates.confirmacionTaxistaFinalEn = FieldValue.serverTimestamp();
    }
    if (uid === uidCli) {
      updates.confirmacionClienteFinal = true;
      updates.confirmacionClienteFinalEn = FieldValue.serverTimestamp();
    }

    const taxistaOk = uid === uidTx || d.confirmacionTaxistaFinal === true;
    const clienteOk = uid === uidCli || d.confirmacionClienteFinal === true;

    if (taxistaOk && clienteOk) {
      updates.estado = "finalizada";
      updates.estadoViajeBola = "finalizada";
      updates.finalizadaEn = FieldValue.serverTimestamp();
      if (d.comisionAplicada !== true) {
        const bRef = db.collection("billeteras_taxista").doc(uidTx);
        const bSnap = await tx.get(bRef);
        const deb = await debitarComisionBolaPuebloEnTx(tx, {
          uidTaxista: uidTx,
          bolaId,
          comisionRd: comision,
          fuente: mirrorViajeYaFacturadoEnApp
            ? "finalizar_bola_pueblo_cf_post_espejo"
            : "finalizar_bola_pueblo_cf",
          billeData: (bSnap.data() ?? {}) as Record<string, unknown>,
        });
        if (deb.appliedNow || deb.alreadyHadLedger) {
          updates.comisionAplicada = true;
          if (esTarjeta && viajeEspejoId) {
            const vSnapTarjeta = await tx.get(db.collection("viajes").doc(viajeEspejoId));
            if (vSnapTarjeta.exists) {
              const vd = (vSnapTarjeta.data() ?? {}) as Record<string, unknown>;
              const ep = String(vd.estadoPago ?? "").trim().toLowerCase();
              const payObj = (vd.payment ?? {}) as Record<string, unknown>;
              const captured =
                ep === "verificado" || String(payObj.status ?? "").trim().toLowerCase() === "captured";
              updates.estadoPago = captured ? "verificado" : "pendiente";
            } else {
              updates.estadoPago = "pendiente";
            }
          } else {
            updates.estadoPago = esEfectivo ? "pagado" : "pendiente";
          }
          updates.facturaSaldoPrepagoComisionRd = deb.saldoPrepagoDespues;
        }
      }
    }

    tx.set(ref, updates, { merge: true });
  });

  const after = await ref.get();
  const fd = after.data();
  if (fd && String(fd.estado ?? "") === "finalizada") {
    const ut = String(fd.uidTaxista ?? "").trim();
    if (ut) {
      await syncTaxistaComisionTrasBola(ut);
    }
    const espejoId = String(fd.viajeEspejoId ?? "").trim();
    if (espejoId) {
      await sincronizarFiscalBolaDesdeViajeEspejo({
        bolaId,
        viajeEspejoId: espejoId,
      });
    }
  }

  return { ok: true };
});

/**
 * Cancelar acuerdo Bola Ahorro antes de abordar (estado acordada, sin pickup ni PIN).
 * Tras iniciar ruta al destino (en_curso / código verificado) no se permite.
 */
export const cancelarAcuerdoBolaPueblo = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
  }
  const bolaId = String(request.data?.bolaId ?? "").trim();
  if (!bolaId) {
    throw new HttpsError("invalid-argument", "Falta bolaId.");
  }

  const db = getFirestore();
  const ref = db.collection("bolas_pueblo").doc(bolaId);

  let viajeEspejoId = "";
  let uidTaxista = "";
  let uidCliente = "";

  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) {
      throw new HttpsError("not-found", "Publicación no encontrada.");
    }
    const d = snap.data()!;
    const createdBy = String(d.createdByUid ?? "").trim();
    uidTaxista = String(d.uidTaxista ?? d.taxistaId ?? "").trim();
    uidCliente = String(d.uidCliente ?? "").trim();
    const estado = String(d.estado ?? "").trim();

    if (uid !== createdBy && uid !== uidTaxista && uid !== uidCliente) {
      throw new HttpsError("permission-denied", "No podés cancelar este acuerdo.");
    }
    if (estado !== "acordada") {
      throw new HttpsError(
        "failed-precondition",
        estado === "en_curso"
          ? "El traslado ya inició hacia el destino. No se puede cancelar."
          : "Solo se puede cancelar un acuerdo pendiente de iniciar.",
      );
    }
    if (d.pickupConfirmadoTaxista === true) {
      throw new HttpsError(
        "failed-precondition",
        "Ya se registró el abordo. No se puede cancelar.",
      );
    }
    if (d.codigoVerificado === true) {
      throw new HttpsError(
        "failed-precondition",
        "El traslado ya fue iniciado con el código PIN.",
      );
    }

    viajeEspejoId = String(d.viajeEspejoId ?? "").trim();

    // Validación en transacción; el borrado físico va después.
    tx.update(ref, { updatedAt: FieldValue.serverTimestamp() });
  });

  await borrarBolaPuebloCompleta(db, bolaId, {
    viajeEspejoId,
    uidsLimpiarViajeActivo: [uidTaxista, uidCliente, uid],
  });

  return { ok: true, bolaId, eliminada: true };
});

/**
 * Dueño elimina su publicación (abierta, cancelada o finalizada de prueba).
 */
export const retirarPublicacionBolaPueblo = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
  }
  const bolaId = String(request.data?.bolaId ?? "").trim();
  if (!bolaId) {
    throw new HttpsError("invalid-argument", "Falta bolaId.");
  }

  const db = getFirestore();
  const ref = db.collection("bolas_pueblo").doc(bolaId);
  let viajeEspejoId = "";
  let createdByUid = "";

  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) {
      throw new HttpsError("not-found", "Publicación no encontrada.");
    }
    const d = snap.data()!;
    createdByUid = String(d.createdByUid ?? "").trim();
    const estado = String(d.estado ?? "").trim();
    if (uid !== createdByUid) {
      throw new HttpsError(
        "permission-denied",
        "Solo quien publicó puede eliminar la publicación.",
      );
    }
    if (estado === "en_curso") {
      throw new HttpsError(
        "failed-precondition",
        "El traslado ya está en curso. Completalo o contactá soporte.",
      );
    }
    if (estado === "acordada") {
      throw new HttpsError(
        "failed-precondition",
        "Ya hay un acuerdo. Usá «Cancelar acuerdo» si aún no subiste al vehículo.",
      );
    }
    if (estado === "abierta") {
      const uidTx = String(d.uidTaxista ?? d.taxistaId ?? "").trim();
      const uidCli = String(d.uidCliente ?? "").trim();
      if (uidTx || uidCli) {
        throw new HttpsError(
          "failed-precondition",
          "Hay un acuerdo en curso. No se puede eliminar la publicación.",
        );
      }
    }
    if (
      estado !== "abierta" &&
      estado !== "cancelada" &&
      estado !== "finalizada"
    ) {
      throw new HttpsError(
        "failed-precondition",
        "Esta publicación no se puede eliminar desde aquí.",
      );
    }

    viajeEspejoId = String(d.viajeEspejoId ?? "").trim();
    createdByUid = String(d.createdByUid ?? "").trim();

    tx.update(ref, { updatedAt: FieldValue.serverTimestamp() });
  });

  await borrarBolaPuebloCompleta(db, bolaId, {
    viajeEspejoId,
    uidsLimpiarViajeActivo: [createdByUid],
  });

  return { ok: true, bolaId, eliminada: true };
});

/** Cliente reporta comprobante de transferencia (mismo modelo que viajes). */
export const reportarTransferenciaBolaClienteSeguro = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
  }
  const bolaId = String(request.data?.bolaId ?? "").trim();
  const comprobanteUrl = String(request.data?.comprobanteUrl ?? "").trim();
  if (!bolaId) {
    throw new HttpsError("invalid-argument", "Falta bolaId.");
  }
  if (!comprobanteUrl) {
    throw new HttpsError("invalid-argument", "Falta comprobanteUrl.");
  }

  const db = getFirestore();
  const ref = db.collection("bolas_pueblo").doc(bolaId);

  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) {
      throw new HttpsError("not-found", "Publicación no encontrada.");
    }
    const d = snap.data()!;
    const uidCli = String(d.uidCliente ?? "").trim();
    if (uidCli !== uid) {
      throw new HttpsError("permission-denied", "Solo el pasajero asignado puede reportar el comprobante.");
    }
    const estado = String(d.estado ?? "").trim();
    if (estado !== "finalizada") {
      throw new HttpsError(
        "failed-precondition",
        "Solo se reporta comprobante tras finalizar el traslado.",
      );
    }
    const metodo = String(d.metodoPago ?? "").toLowerCase().trim();
    if (!metodo.includes("transfer")) {
      throw new HttpsError(
        "failed-precondition",
        "Este acuerdo no está marcado como transferencia.",
      );
    }
    tx.set(
      ref,
      {
        comprobanteTransferenciaUrl: comprobanteUrl,
        transferenciaConfirmada: false,
        estadoPago: "pagado",
        transferenciaReportadaEn: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
  });

  return { ok: true, bolaId };
});

/** Taxista confirma recepción de transferencia (con comprobante del cliente). */
export const confirmarTransferenciaBolaTaxistaSeguro = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
  }
  const bolaId = String(request.data?.bolaId ?? "").trim();
  if (!bolaId) {
    throw new HttpsError("invalid-argument", "Falta bolaId.");
  }

  const db = getFirestore();
  const ref = db.collection("bolas_pueblo").doc(bolaId);

  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) {
      throw new HttpsError("not-found", "Publicación no encontrada.");
    }
    const d = snap.data()!;
    const uidTx = String(d.uidTaxista ?? d.taxistaId ?? "").trim();
    if (uidTx !== uid) {
      throw new HttpsError("permission-denied", "Solo el conductor asignado puede confirmar.");
    }
    const comprobante = String(d.comprobanteTransferenciaUrl ?? "").trim();
    if (!comprobante) {
      throw new HttpsError(
        "failed-precondition",
        "Aún no hay comprobante reportado por el cliente.",
      );
    }
    if (d.transferenciaConfirmada === true) {
      return;
    }
    tx.set(
      ref,
      {
        transferenciaConfirmada: true,
        transferenciaConfirmadaPor: "taxista",
        transferenciaConfirmadaEn: FieldValue.serverTimestamp(),
        estadoPago: "verificado",
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
  });

  return { ok: true, bolaId };
});
