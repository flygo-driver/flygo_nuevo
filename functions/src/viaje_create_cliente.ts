/**
 * Crear viaje pendiente del pasajero (Admin SDK).
 * Evita permission-denied por reglas estrictas en `viajes` / `usuarios`.
 */
import { FieldValue, GeoPoint, Timestamp, getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { aplicarPromoNegocioAliadoEnTrip } from "./negocio_aliado_promo.js";
import { ensurePinAbordajeClienteEnUsuario } from "./cliente_pin_seguridad.js";

const db = () => getFirestore();

type AnyMap = Record<string, unknown>;

const MSG_YA_ACTIVO =
  "Ya tienes un viaje activo. Abre tu viaje en curso o espera a que termine antes de pedir otro.";

const TERMINAL = new Set(["completado", "finalizado", "cancelado", "rechazado"]);
const ACTIVOS = new Set([
  "aceptado",
  "en_camino_pickup",
  "encamino_pickup",
  "a_bordo",
  "abordo",
  "en_curso",
  "encurso",
]);

function trimOrEmpty(v: unknown): string {
  return (v ?? "").toString().trim();
}

function onlyDigits(value: unknown): string {
  return trimOrEmpty(value).replace(/\D/g, "");
}

function assertClienteCuentaReal(
  request: { auth?: { token?: Record<string, unknown> } },
): void {
  const firebase = request.auth?.token?.firebase as Record<string, string> | undefined;
  const provider = trimOrEmpty(firebase?.sign_in_provider).toLowerCase();
  if (provider === "anonymous") {
    throw new HttpsError(
      "failed-precondition",
      "Regístrate con teléfono, Google o correo para pedir viaje.",
    );
  }
}

/** Paridad app: ClienteVerificacionIdentidadService.debeVerificarAhora */
function esCuentaPasajeroSelfie(userData: AnyMap): boolean {
  const rol = trimOrEmpty(userData.rol).toLowerCase();
  if (rol === "cliente" || rol === "user" || rol === "") return true;
  if (userData.registroClienteCompleto === true) return true;
  if (trimOrEmpty(userData.verificacionIdentidadUrl)) return true;
  if (userData.verificacionIdentidadEn != null) return true;
  return false;
}

function selfieIntervaloMs(userData: AnyMap): number {
  const d = userData.verificacionIdentidadIntervaloDias;
  if (typeof d === "number" && Number.isFinite(d) && d >= 1 && d <= 365) {
    return Math.round(d) * 86_400_000;
  }
  return 30 * 86_400_000;
}

function clienteDebeVerificarSelfie(userData: AnyMap): boolean {
  if (!esCuentaPasajeroSelfie(userData)) return false;
  const revision = trimOrEmpty(userData.verificacionIdentidadRevision).toLowerCase();
  if (revision === "rechazada") return true;
  const intervaloMs = selfieIntervaloMs(userData);
  const now = Date.now();
  const ultimaMs = tsToMs(userData.verificacionIdentidadEn);
  if (ultimaMs != null) return now - ultimaMs >= intervaloMs;
  const registroMs = tsToMs(userData.fechaRegistro) ?? tsToMs(userData.createdAt);
  if (registroMs != null) return now - registroMs >= intervaloMs;
  return true;
}

function metodoPagoEsTarjeta(metodo: unknown): boolean {
  const m = trimOrEmpty(metodo).toLowerCase();
  if (m.includes("efectivo") || m.includes("transfer")) return false;
  return m.includes("tarjeta") || m.includes("card");
}

async function clienteTieneTarjetaPendienteReal(uid: string): Promise<boolean> {
  for (const campo of ["uidCliente", "clienteId"] as const) {
    const snap = await db()
      .collection("viajes")
      .where(campo, "==", uid)
      .where("cobroClientePendiente", "==", true)
      .limit(10)
      .get();
    for (const doc of snap.docs) {
      const data = (doc.data() ?? {}) as AnyMap;
      if (metodoPagoEsTarjeta(data.metodoPago)) return true;
    }
  }
  return false;
}

async function limpiarBloqueoCobroLegacyCliente(uid: string): Promise<void> {
  await db()
    .collection("usuarios")
    .doc(uid)
    .set(
      {
        tieneCobroViajePendiente: false,
        deudaViajesClienteRd: 0,
        updatedAt: FieldValue.serverTimestamp(),
        actualizadoEn: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
}

async function assertClienteSinBloqueoTarjetaPendiente(
  uid: string,
  userData: AnyMap,
): Promise<void> {
  if (userData.tieneCobroViajePendiente !== true) return;
  const tarjetaReal = await clienteTieneTarjetaPendienteReal(uid);
  if (tarjetaReal) {
    throw new HttpsError(
      "failed-precondition",
      "Tienes un pago con tarjeta pendiente con RAI. Abrí la factura del viaje y completá el cobro antes de pedir otro.",
    );
  }
  // Flag residual de efectivo/transfer (taxista verifica): no bloquea al cliente.
  await limpiarBloqueoCobroLegacyCliente(uid);
}

function assertClienteAptoParaCrearViaje(userData: AnyMap): void {
  if (userData.bloqueado === true) {
    throw new HttpsError(
      "failed-precondition",
      "Tu cuenta fue suspendida. Contacta soporte RAI para más información.",
    );
  }
  if (clienteDebeVerificarSelfie(userData)) {
    throw new HttpsError(
      "failed-precondition",
      "Por seguridad, confirma que eres tú con una selfie para continuar.",
    );
  }
}

function esTerminal(estado: string): boolean {
  return TERMINAL.has(estado.trim().toLowerCase());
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

function ventanaPublicacionYAceptacionOk(vd: AnyMap): boolean {
  const now = Date.now();
  const acceptMs = tsToMs(vd.acceptAfter);
  const publishMs = tsToMs(vd.publishAt);
  if (acceptMs != null && now < acceptMs) return false;
  if (vd.programado === true && publishMs == null) return false;
  if (publishMs != null && now < publishMs) return false;
  return true;
}

function esReservaProgramadaLejana(vd: AnyMap): boolean {
  if (vd.programado !== true) return false;
  if (vd.esAhora === true) return false;
  if (vd.activo === true) return false;
  return !ventanaPublicacionYAceptacionOk(vd);
}

function viajeOperativoCliente(vd: AnyMap): boolean {
  const st = trimOrEmpty(vd.estado).toLowerCase();
  if (vd.completado === true || esTerminal(st)) return false;
  if (ACTIVOS.has(st)) return true;
  if (vd.activo === true) return true;
  if (
    (st === "pendiente" || st === "pendiente_pago" || st === "pendiente_admin") &&
    (vd.esAhora === true || ventanaPublicacionYAceptacionOk(vd))
  ) {
    return true;
  }
  return false;
}

function clienteViajeExistenteBloqueaNuevoPedido(
  vd: AnyMap,
  uid: string,
  nuevoEsAhora: boolean,
): boolean {
  const cid = trimOrEmpty(vd.uidCliente) || trimOrEmpty(vd.clienteId);
  if (cid !== uid) return false;
  if (esReservaProgramadaLejana(vd)) return !nuevoEsAhora;
  const st = trimOrEmpty(vd.estado).toLowerCase();
  if (vd.completado === true || esTerminal(st)) return false;
  return true;
}

function patchUsuarioTrasCrearViajeCliente(args: {
  uid: string;
  nuevoViajeId: string;
  nuevoEsAhora: boolean;
  userData: AnyMap | undefined;
  viajeActivoDoc: AnyMap | null;
}): { viajeActivoId: string; siguienteViajeId: string } {
  const sigPrev = trimOrEmpty(args.userData?.siguienteViajeId);
  const vidPrev = trimOrEmpty(args.userData?.viajeActivoId);
  let viajeActivoId = args.nuevoViajeId;
  let siguienteViajeId = sigPrev;

  if (vidPrev && args.viajeActivoDoc) {
    const vd = args.viajeActivoDoc;
    if (esReservaProgramadaLejana(vd)) {
      if (args.nuevoEsAhora) {
        if (!sigPrev) siguienteViajeId = vidPrev;
        viajeActivoId = args.nuevoViajeId;
      } else {
        viajeActivoId = args.nuevoViajeId;
      }
    } else if (!args.nuevoEsAhora && viajeOperativoCliente(vd)) {
      viajeActivoId = vidPrev;
      siguienteViajeId = args.nuevoViajeId;
    }
  }

  return { viajeActivoId, siguienteViajeId };
}

function parseTimestamp(v: unknown, label: string): Timestamp {
  if (v instanceof Timestamp) return v;
  if (typeof v === "string") {
    const ms = Date.parse(v);
    if (!Number.isNaN(ms)) return Timestamp.fromDate(new Date(ms));
  }
  if (typeof v === "number" && Number.isFinite(v)) {
    return Timestamp.fromMillis(v);
  }
  if (v && typeof v === "object") {
    const o = v as AnyMap;
    if (typeof o._seconds === "number") {
      return new Timestamp(o._seconds as number, (o._nanoseconds as number) ?? 0);
    }
    if (typeof o.seconds === "number") {
      return new Timestamp(o.seconds as number, (o.nanoseconds as number) ?? 0);
    }
  }
  throw new HttpsError("invalid-argument", `Timestamp inválido: ${label}`);
}

function numCoord(v: unknown): number | null {
  if (typeof v === "number" && Number.isFinite(v)) return v;
  if (typeof v === "string") {
    const n = parseFloat(v);
    return Number.isFinite(n) ? n : null;
  }
  return null;
}

function round6(n: number): number {
  return Math.round(n * 1e6) / 1e6;
}

/** Paradas intermedias máx. multiparada pool (alineado con Flutter). */
export const MAX_WAYPOINTS_MULTIPARADA_POOL = 6;

function sanitizeWaypointsServer(raw: unknown[]): AnyMap[] {
  const parsed: AnyMap[] = [];
  for (const item of raw) {
    if (!item || typeof item !== "object") continue;
    const w = item as AnyMap;
    const lat = numCoord(w.lat);
    const lon = numCoord(w.lon) ?? numCoord((w as AnyMap).lng);
    if (!coordsValidas(lat, lon)) continue;
    const orden = typeof w.orden === "number" ? w.orden : 0;
    parsed.push({
      lat: round6(lat!),
      lon: round6(lon!),
      label: trimOrEmpty(w.label) || `Parada ${parsed.length + 1}`,
      orden,
    });
  }
  parsed.sort((a, b) => (Number(a.orden) || 0) - (Number(b.orden) || 0));
  for (let i = 0; i < parsed.length; i++) {
    parsed[i].orden = i + 1;
  }
  return parsed;
}

function coordsValidas(lat: number | null, lon: number | null): boolean {
  if (lat == null || lon == null) return false;
  if (Math.abs(lat) < 1e-6 && Math.abs(lon) < 1e-6) return false;
  return lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180;
}

function ensureRutaPuntosSnapshot(
  trip: AnyMap,
  latO: number,
  lonO: number,
  latD: number,
  lonD: number,
): void {
  const existing = trip.rutaPuntos;
  if (Array.isArray(existing) && existing.length > 0) return;
  const origen = trimOrEmpty(trip.origen) || "Origen";
  const destino = trimOrEmpty(trip.destino) || "Destino";
  trip.rutaPuntos = [
    { lat: round6(latO), lon: round6(lonO), label: origen, rol: "origen" },
    { lat: round6(latD), lon: round6(lonD), label: destino, rol: "destino" },
  ];
}

function assertTripCoordsAndPrecio(trip: AnyMap): void {
  const latO = numCoord(trip.latCliente) ?? numCoord(trip.latOrigen);
  const lonO = numCoord(trip.lonCliente) ?? numCoord(trip.lonOrigen);
  const latD = numCoord(trip.latDestino);
  const lonD = numCoord(trip.lonDestino);

  if (!coordsValidas(latO, lonO) || !coordsValidas(latD, lonD)) {
    throw new HttpsError(
      "invalid-argument",
      "Coordenadas de origen o destino inválidas.",
    );
  }

  const precio = numCoord(trip.precio);
  const esPromoGratisNegocio = trip.negocioAliadoPromoGratis === true;
  if (precio == null || precio < 0 || (!esPromoGratisNegocio && precio <= 0)) {
    throw new HttpsError("invalid-argument", "Precio inválido.");
  }

  const dist = numCoord(trip.distanciaKm);
  if (dist != null && dist <= 0) {
    throw new HttpsError("invalid-argument", "Distancia inválida.");
  }

  if (latO != null && lonO != null) {
    trip.latCliente = round6(latO);
    trip.lonCliente = round6(lonO);
    trip.latOrigen = round6(latO);
    trip.lonOrigen = round6(lonO);
  }
  if (latD != null && lonD != null) {
    trip.latDestino = round6(latD);
    trip.lonDestino = round6(lonD);
  }
  if (latO != null && lonO != null && latD != null && lonD != null) {
    trip.origenGeoPoint = new GeoPoint(round6(latO), round6(lonO));
    trip.destinoGeoPoint = new GeoPoint(round6(latD), round6(lonD));
    ensureRutaPuntosSnapshot(trip, latO, lonO, latD, lonD);
  }
}

function sanitizeTrip(
  raw: AnyMap,
  viajeId: string,
  uid: string,
  pinCliente: string,
): AnyMap {
  const uidCliente = trimOrEmpty(raw.uidCliente) || trimOrEmpty(raw.clienteId);
  if (uidCliente !== uid) {
    throw new HttpsError("permission-denied", "Solo podés crear viajes para tu cuenta.");
  }
  if (trimOrEmpty(raw.uidTaxista) !== "" || trimOrEmpty(raw.taxistaId) !== "") {
    throw new HttpsError("invalid-argument", "El viaje no debe tener taxista al crear.");
  }

  const tsFields = ["fechaHora", "acceptAfter", "publishAt", "startWindowAt"] as const;
  const out: AnyMap = { ...raw };
  out.id = viajeId;
  out.uidCliente = uid;
  out.clienteId = uid;
  out.uidTaxista = "";
  out.taxistaId = "";

  for (const key of tsFields) {
    if (out[key] != null) {
      out[key] = parseTimestamp(out[key], key);
    }
  }

  const forbidden = [
    "referenciaRecaudo",
    "recaudoDestino",
    "qrRecaudoPayload",
    "qrRecaudoTipo",
    "qrRecaudoVersion",
    "qrRecaudoGeneradoEn",
    "qrRecaudoEstado",
    "pagoAzulId",
    "payment",
    "pagoRegistrado",
    "liquidado",
    "pagoDetalle",
    "settlement",
    "comision_cents",
    "ganancia_cents",
    "comision",
    "comisionFlygo",
    "gananciaTaxista",
    "comisionCalculada",
    "comisionCalculadaEn",
    "confirmacionTransferencia",
  ];
  for (const k of forbidden) {
    delete out[k];
  }

  assertTripCoordsAndPrecio(out);

  const wpsRaw = out.waypoints;
  if (wpsRaw != null && Array.isArray(wpsRaw)) {
    const sanitized = sanitizeWaypointsServer(wpsRaw as unknown[]);
    if (sanitized.length > MAX_WAYPOINTS_MULTIPARADA_POOL) {
      throw new HttpsError(
        "invalid-argument",
        `Máximo ${MAX_WAYPOINTS_MULTIPARADA_POOL} paradas intermedias en multiparada.`,
      );
    }
    if (sanitized.length > 0) {
      out.waypoints = sanitized;
      const extras = (out.extras ?? {}) as AnyMap;
      extras.paradas_count = sanitized.length;
      out.extras = extras;
      const destOk = coordsValidas(
        numCoord(out.latDestino),
        numCoord(out.lonDestino),
      );
      const legsTotal = sanitized.length + (destOk ? 1 : 0);
      if (legsTotal > 0) {
        out.multiparadaLegsTotal = legsTotal;
        out.multiparadaLegCompletadas = 0;
        out.multiparadaParadasVisitadas = [];
        out.multiparadaParadasAbiertas = [];
        out.multiparadaRecogidaAbierta = false;
        out.multiparadaCompleta = false;
      }
    }
  }

  out.creadoEn = FieldValue.serverTimestamp();
  out.createdAt = FieldValue.serverTimestamp();
  out.updatedAt = FieldValue.serverTimestamp();
  out.actualizadoEn = FieldValue.serverTimestamp();

  const pin = onlyDigits(out.codigoVerificacion);
  if (pin.length !== 6) {
    out.codigoVerificacion = pinCliente;
    out.codigoVerificado = false;
  }

  return out;
}

async function buscarViajeOperativoClienteQueBloquea(
  uid: string,
  nuevoEsAhora: boolean,
  excluirViajeId?: string,
): Promise<string | null> {
  const excluir = trimOrEmpty(excluirViajeId);
  const userSnap = await db().collection("usuarios").doc(uid).get();
  const vid = trimOrEmpty(userSnap.data()?.viajeActivoId);
  if (vid && vid !== excluir) {
    const vSnap = await db().collection("viajes").doc(vid).get();
    if (vSnap.exists) {
      const vd = (vSnap.data() ?? {}) as AnyMap;
      if (clienteViajeExistenteBloqueaNuevoPedido(vd, uid, nuevoEsAhora)) {
        return vid;
      }
    }
  }
  for (const campo of ["uidCliente", "clienteId"] as const) {
    const snap = await db()
      .collection("viajes")
      .where(campo, "==", uid)
      .where("completado", "==", false)
      .limit(12)
      .get();
    for (const doc of snap.docs) {
      if (doc.id === excluir) continue;
      const vd = (doc.data() ?? {}) as AnyMap;
      const st = trimOrEmpty(vd.estado).toLowerCase();
      if (vd.completado === true || esTerminal(st)) continue;
      if (clienteViajeExistenteBloqueaNuevoPedido(vd, uid, nuevoEsAhora)) {
        return doc.id;
      }
    }
  }
  return null;
}

export const crearViajePendienteCliente = onCall(async (request) => {
  try {
    if (!request.auth?.uid) {
      throw new HttpsError("unauthenticated", "Debes iniciar sesión.");
    }
    assertClienteCuentaReal(request);
    const uid = request.auth.uid;
    const payload = (request.data ?? {}) as AnyMap;
    const viajeId = trimOrEmpty(payload.viajeId);
    const tripRaw = payload.trip;
    if (!viajeId || !tripRaw || typeof tripRaw !== "object") {
      throw new HttpsError("invalid-argument", "Faltan datos del viaje.");
    }

    const viajeRef = db().collection("viajes").doc(viajeId);
    const userRef = db().collection("usuarios").doc(uid);

    const userSnapPre = await userRef.get();
    const userDataPre = (userSnapPre.data() ?? {}) as AnyMap;
    assertClienteAptoParaCrearViaje(userDataPre);
    await assertClienteSinBloqueoTarjetaPendiente(uid, userDataPre);

    const pinCliente = await ensurePinAbordajeClienteEnUsuario(uid, userDataPre);
    const trip = sanitizeTrip(tripRaw as AnyMap, viajeId, uid, pinCliente);
    const nuevoEsAhora = trip.esAhora === true;

    const viajeBloqueante = await buscarViajeOperativoClienteQueBloquea(
      uid,
      nuevoEsAhora,
      viajeId,
    );
    if (viajeBloqueante) {
      throw new HttpsError("failed-precondition", MSG_YA_ACTIVO);
    }

    await db().runTransaction(async (tx) => {
      const userSnap = await tx.get(userRef);
      const userData = (userSnap.data() ?? {}) as AnyMap;
      assertClienteAptoParaCrearViaje(userData);
      const vid = trimOrEmpty(userData.viajeActivoId);
      let viajeActivoDoc: AnyMap | null = null;
      if (vid) {
        const vSnap = await tx.get(db().collection("viajes").doc(vid));
        if (vSnap.exists) {
          viajeActivoDoc = (vSnap.data() ?? {}) as AnyMap;
          if (
            clienteViajeExistenteBloqueaNuevoPedido(viajeActivoDoc, uid, nuevoEsAhora)
          ) {
            throw new HttpsError("failed-precondition", MSG_YA_ACTIVO);
          }
        }
      }

      let negocioCiudad = trimOrEmpty(userData.negocioReferidoCiudad);
      const codigoRef = trimOrEmpty(userData.negocioReferidoCodigo).toUpperCase();
      let negocioActivo = false;
      if (codigoRef) {
        const negSnap = await tx.get(db().collection("negocios_aliados").doc(codigoRef));
        if (negSnap.exists) {
          const negData = (negSnap.data() ?? {}) as AnyMap;
          negocioActivo = negData.activo === true;
          if (!negocioCiudad) {
            negocioCiudad = trimOrEmpty(negData.ciudad);
          }
        }
      }

      const tripFinal = aplicarPromoNegocioAliadoEnTrip({
        trip,
        clienteData: userData,
        negocioCiudad: negocioCiudad || undefined,
        negocioActivo,
      });

      tx.set(viajeRef, tripFinal);
      const userPatch = patchUsuarioTrasCrearViajeCliente({
        uid,
        nuevoViajeId: viajeId,
        nuevoEsAhora,
        userData,
        viajeActivoDoc,
      });
      tx.set(
        userRef,
        {
          viajeActivoId: userPatch.viajeActivoId,
          siguienteViajeId: userPatch.siguienteViajeId,
          updatedAt: FieldValue.serverTimestamp(),
          actualizadoEn: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
    });

    return { viajeId, ok: true };
  } catch (e) {
    if (e instanceof HttpsError) throw e;
    console.error("[crearViajePendienteCliente]", e);
    throw new HttpsError(
      "internal",
      "No se pudo crear el viaje. Intenta de nuevo.",
    );
  }
});
