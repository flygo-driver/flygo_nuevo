import {
  FieldValue,
  GeoPoint,
  Timestamp,
  type Firestore,
} from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";
import {
  comisionCentsDesdePrecioCents,
  getComisionViajePorcentajeCached,
} from "./comision_viaje_pct.js";
import { ensurePinAbordajeClienteEnUsuario } from "./cliente_pin_seguridad.js";
import {
  AHORA_THRESHOLD_MINUTES,
  poolOpensAtMsForScheduledPickup,
  startWindowAtMsForScheduledPickup,
} from "./trip_publish_windows.js";
import type { AnyMap } from "./bola_pueblo_acuerdo_logic.js";

export const BOLA_ESPEJO_ERROR_CODE = "bola_espejo_no_creado";
export const MSG_BOLA_ESPEJO_NO_CREADO =
  "No se pudo crear el viaje espejo. Volvé a tocar Aceptar.";

const TERMINAL_VIAJE = new Set([
  "completado",
  "completada",
  "cancelado",
  "cancelada",
  "cancelled",
  "finalizado",
  "finalizada",
]);

function numFin(v: unknown): number | null {
  const n = Number(v);
  return Number.isFinite(n) ? n : null;
}

function tsToMs(v: unknown): number | null {
  if (v instanceof Timestamp) return v.toMillis();
  if (typeof v === "number" && Number.isFinite(v)) return v;
  if (typeof v === "string") {
    const ms = Date.parse(v);
    return Number.isNaN(ms) ? null : ms;
  }
  return null;
}

function coordsValidas(lat: number | null, lon: number | null): boolean {
  if (lat == null || lon == null) return false;
  if (!(lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180)) return false;
  if (Math.abs(lat) < 1e-6 && Math.abs(lon) < 1e-6) return false;
  return true;
}

/** Exportado para tests. */
export function pubTieneCoordsEspejoBola(pub: AnyMap): boolean {
  const oLat = numFin(pub.origenLat);
  const oLon = numFin(pub.origenLon);
  const dLat = numFin(pub.destinoLat);
  const dLon = numFin(pub.destinoLon);
  return (
    coordsValidas(oLat, oLon) && coordsValidas(dLat, dLon)
  );
}

/** Exportado para tests. */
export function viajeEspejoBolaUtilizable(data: AnyMap | undefined): boolean {
  if (!data) return false;
  if (data.completado === true) return false;
  const st = String(data.estado ?? "").trim().toLowerCase();
  if (TERMINAL_VIAJE.has(st)) return false;
  if (String(data.tipoServicio ?? "").trim() !== "bola_ahorro") return false;
  return true;
}

/** Exportado para tests — documento inicial del espejo (sin timestamps de servidor). */
export function buildDatosViajeEspejoBolaInicial(params: {
  viajeId: string;
  bolaId: string;
  uidCliente: string;
  pub: AnyMap;
  montoPrecioRd: number;
  comisionPctLabel: number;
  pinCliente: string;
  nowMs: number;
}): AnyMap {
  const {
    viajeId,
    bolaId,
    uidCliente,
    pub,
    montoPrecioRd,
    comisionPctLabel,
    pinCliente,
    nowMs,
  } = params;

  const latOrigen = numFin(pub.origenLat)!;
  const lonOrigen = numFin(pub.origenLon)!;
  const latDestino = numFin(pub.destinoLat)!;
  const lonDestino = numFin(pub.destinoLon)!;
  const origen = String(pub.origen ?? "").trim() || "Origen";
  const destino = String(pub.destino ?? "").trim() || "Destino";
  const pickupMs = tsToMs(pub.fechaSalida) ?? nowMs;
  const esAhora = pickupMs <= nowMs + AHORA_THRESHOLD_MINUTES * 60_000;
  const now = new Date(nowMs);
  const publishAt = esAhora
    ? now
    : new Date(poolOpensAtMsForScheduledPickup(pickupMs, nowMs));
  const acceptAfter = publishAt;
  const startWindowAt = esAhora
    ? now
    : new Date(startWindowAtMsForScheduledPickup(pickupMs, nowMs));
  const fechaHora = new Date(pickupMs);

  const precioCents = Math.round(montoPrecioRd * 100);
  const comisionCents = comisionCentsDesdePrecioCents(precioCents, comisionPctLabel);
  const precio = Number.parseFloat((precioCents / 100).toFixed(2));

  const distKm = numFin(pub.distanciaKm);

  const data: AnyMap = {
    id: viajeId,
    clienteId: uidCliente,
    uidCliente,
    uidTaxista: "",
    taxistaId: "",
    nombreTaxista: "",
    telefono: "",
    placa: "",
    tipoVehiculo: "💚 AHORRA",
    tipoVehiculoOriginal: "Bola Ahorro",
    origen,
    destino,
    latCliente: latOrigen,
    lonCliente: lonOrigen,
    latOrigen,
    lonOrigen,
    latDestino,
    lonDestino,
    origenGeoPoint: new GeoPoint(latOrigen, lonOrigen),
    destinoGeoPoint: new GeoPoint(latDestino, lonDestino),
    sentido: "solo_ida",
    idaYVuelta: false,
    fechaHora: Timestamp.fromDate(fechaHora),
    acceptAfter: Timestamp.fromDate(acceptAfter),
    publishAt: Timestamp.fromDate(publishAt),
    startWindowAt: Timestamp.fromDate(startWindowAt),
    programado: !esAhora,
    esAhora,
    metodoPago: "Efectivo",
    transferenciaConfirmada: false,
    estadoPago: "pendiente",
    pagoATaxistaPendiente: false,
    estado: "pendiente",
    aceptado: false,
    rechazado: false,
    completado: false,
    codigoVerificacion: pinCliente,
    codigoVerificado: false,
    activo: esAhora,
    ignoradosPor: [],
    reservadoPor: "",
    reservadoHasta: null,
    precio,
    precio_cents: precioCents,
    comisionPorcentaje: comisionPctLabel,
    latTaxista: 0,
    lonTaxista: 0,
    driverLat: 0,
    driverLon: 0,
    tipoServicio: "bola_ahorro",
    canalAsignacion: "pool",
    bolaPuebloId: bolaId,
    bolaNegociacionAbierta: true,
    creadoEn: FieldValue.serverTimestamp(),
    createdAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
    actualizadoEn: FieldValue.serverTimestamp(),
  };

  if (distKm != null && distKm > 0) {
    data.distanciaKm = Number.parseFloat(distKm.toFixed(2));
  }

  const preferido = String(pub.tipoVehiculoPreferido ?? "").trim();
  if (preferido) {
    data.tipoVehiculoSolicitado = preferido;
  }

  return data;
}

async function resolverViajeEspejoExistente(
  db: Firestore,
  bolaId: string,
  pub: AnyMap,
): Promise<string | null> {
  const prev = String(pub.viajeEspejoId ?? "").trim();
  if (prev) {
    const snap = await db.collection("viajes").doc(prev).get();
    if (snap.exists && viajeEspejoBolaUtilizable(snap.data() as AnyMap)) {
      return prev;
    }
  }

  const viajesSnap = await db
    .collection("viajes")
    .where("bolaPuebloId", "==", bolaId)
    .limit(8)
    .get();

  for (const doc of viajesSnap.docs) {
    if (viajeEspejoBolaUtilizable(doc.data() as AnyMap)) {
      return doc.id;
    }
  }
  return null;
}

/**
 * Garantiza un doc en `viajes` enlazable como espejo Bola (crea si falta).
 */
export async function asegurarViajeEspejoBola(
  db: Firestore,
  bolaId: string,
  pub: AnyMap,
  uidCliente: string,
  montoPrecioRd: number,
): Promise<{ viajeId: string } | null> {
  const existente = await resolverViajeEspejoExistente(db, bolaId, pub);
  if (existente) {
    return { viajeId: existente };
  }

  const uidCli = uidCliente.trim();
  if (!uidCli) return null;
  if (!(montoPrecioRd > 0)) return null;
  if (!pubTieneCoordsEspejoBola(pub)) return null;

  const userSnap = await db.collection("usuarios").doc(uidCli).get();
  const userData = (userSnap.data() ?? {}) as AnyMap;
  const pinCliente = await ensurePinAbordajeClienteEnUsuario(uidCli, userData);
  const comisionPctLabel = await getComisionViajePorcentajeCached();

  const viajeRef = db.collection("viajes").doc();
  const nowMs = Date.now();
  const trip = buildDatosViajeEspejoBolaInicial({
    viajeId: viajeRef.id,
    bolaId,
    uidCliente: uidCli,
    pub,
    montoPrecioRd,
    comisionPctLabel,
    pinCliente,
    nowMs,
  });

  await viajeRef.set(trip);

  await db.collection("bolas_pueblo").doc(bolaId).set(
    {
      viajeEspejoId: viajeRef.id,
      errorSync: false,
      errorSyncViajeEspejo: false,
      errorSyncViajeEspejoDetalle: FieldValue.delete(),
      updatedAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );

  return { viajeId: viajeRef.id };
}

/** Exportado para tests — campos que revierte el acuerdo tras fallo de espejo. */
export function patchRevertirAcuerdoBolaPorFalloEspejo(
  ofertaId: string,
): Record<string, unknown> {
  return {
    estado: "abierta",
    ofertaAceptadaId: "",
    montoAcordadoRd: FieldValue.delete(),
    comisionPct: FieldValue.delete(),
    comisionRd: FieldValue.delete(),
    gananciaNetaChoferRd: FieldValue.delete(),
    uidTaxista: FieldValue.delete(),
    uidCliente: FieldValue.delete(),
    estadoViajeBola: FieldValue.delete(),
    codigoVerificacionBola: FieldValue.delete(),
    codigoGeneradoEn: FieldValue.delete(),
    codigoVerificado: FieldValue.delete(),
    codigoVerificadoEn: FieldValue.delete(),
    metodoPago: FieldValue.delete(),
    metodoPagoUpdatedAt: FieldValue.delete(),
    pickupConfirmadoTaxista: FieldValue.delete(),
    pickupConfirmadoTaxistaEn: FieldValue.delete(),
    acordadaEn: FieldValue.delete(),
    viajeEspejoId: FieldValue.delete(),
    errorSync: false,
    errorSyncViajeEspejo: false,
    errorSyncViajeEspejoDetalle: FieldValue.delete(),
    ultimoErrorAcuerdoEspejo: MSG_BOLA_ESPEJO_NO_CREADO,
    ofertaAceptadaFallidaId: ofertaId,
    updatedAt: FieldValue.serverTimestamp(),
  };
}

export async function revertirAcuerdoBolaPorFalloEspejo(
  db: Firestore,
  bolaId: string,
  ofertaId: string,
  opts: { uidTaxista?: string; uidCliente?: string } = {},
): Promise<void> {
  const pubRef = db.collection("bolas_pueblo").doc(bolaId);
  const ofRef = pubRef.collection("ofertas").doc(ofertaId);

  await db.runTransaction(async (tx) => {
    const pubSnap = await tx.get(pubRef);
    if (!pubSnap.exists) return;
    const pub = pubSnap.data() as AnyMap;
    if (String(pub.estado ?? "") !== "acordada") return;
    if (String(pub.ofertaAceptadaId ?? "") !== ofertaId) return;

    tx.set(pubRef, patchRevertirAcuerdoBolaPorFalloEspejo(ofertaId), {
      merge: true,
    });
    tx.set(
      ofRef,
      {
        estado: "pendiente",
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
  });

  const uids = [
    ...new Set(
      [opts.uidTaxista, opts.uidCliente]
        .map((x) => String(x ?? "").trim())
        .filter((x) => x.length > 0),
    ),
  ];

  await Promise.all(
    uids.map(async (u) => {
      const userRef = db.collection("usuarios").doc(u);
      const snap = await userRef.get();
      const vid = String((snap.data() ?? {}).viajeActivoId ?? "").trim();
      if (!vid) return;
      const vSnap = await db.collection("viajes").doc(vid).get();
      const vData = vSnap.data() as AnyMap | undefined;
      const bid = String(vData?.bolaPuebloId ?? "").trim();
      if (bid !== bolaId) return;
      await userRef.set(
        {
          viajeActivoId: "",
          siguienteViajeId: "",
          updatedAt: FieldValue.serverTimestamp(),
          actualizadoEn: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
    }),
  );
}

export function lanzarErrorEspejoBolaNoCreado(): never {
  throw new HttpsError("failed-precondition", MSG_BOLA_ESPEJO_NO_CREADO, {
    code: BOLA_ESPEJO_ERROR_CODE,
  });
}