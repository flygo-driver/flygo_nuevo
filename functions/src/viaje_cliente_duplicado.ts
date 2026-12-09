/**
 * Paridad con lib/utils/viaje_pool_taxista_gate.dart (duplicados + overlay cliente).
 */
import { Timestamp } from "firebase-admin/firestore";

export type AnyViajeMap = Record<string, unknown>;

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

export function trimOrEmpty(v: unknown): string {
  return (v ?? "").toString().trim();
}

function normalizeEstado(estado: string): string {
  const s = estado.trim().toLowerCase();
  if (s === "encamino_pickup") return "en_camino_pickup";
  if (s === "abordo") return "a_bordo";
  if (s === "encurso") return "en_curso";
  return s;
}

export function esTerminal(estado: string): boolean {
  return TERMINAL.has(estado.trim().toLowerCase());
}

function tsToMs(v: unknown): number | null {
  if (v instanceof Timestamp) return v.toMillis();
  if (typeof v === "number" && Number.isFinite(v)) return v;
  if (typeof v === "string") {
    const ms = Date.parse(v);
    return Number.isNaN(ms) ? null : ms;
  }
  if (v && typeof v === "object") {
    const o = v as AnyViajeMap;
    if (typeof o._seconds === "number") {
      return (o._seconds as number) * 1000;
    }
    if (typeof o.seconds === "number") {
      return (o.seconds as number) * 1000;
    }
  }
  return null;
}

export function ventanaPublicacionYAceptacionOk(vd: AnyViajeMap): boolean {
  const now = Date.now();
  const acceptMs = tsToMs(vd.acceptAfter);
  const publishMs = tsToMs(vd.publishAt);
  if (acceptMs != null && now < acceptMs) return false;
  if (vd.programado === true && publishMs == null) return false;
  if (publishMs != null && now < publishMs) return false;
  return true;
}

export function esReservaProgramadaLejana(vd: AnyViajeMap): boolean {
  if (!docMarcadoProgramado(vd)) return false;
  if (docEsPedidoAhora(vd)) return false;
  if (vd.activo === true) return false;
  return !ventanaPublicacionYAceptacionOk(vd);
}

function usuarioEsClienteEnDoc(data: AnyViajeMap, uid: string): boolean {
  const cid = trimOrEmpty(data.uidCliente) || trimOrEmpty(data.clienteId);
  return cid === uid;
}

function docMarcadoProgramado(data: AnyViajeMap): boolean {
  const p = data.programado;
  if (p === true) return true;
  if (p === 1) return true;
  const s = trimOrEmpty(p).toLowerCase();
  return s === "true" || s === "1";
}

function docEsPedidoAhora(data: AnyViajeMap): boolean {
  const a = data.esAhora;
  if (a === true) return true;
  if (a === 1) return true;
  const s = trimOrEmpty(a).toLowerCase();
  return s === "true" || s === "1";
}

/** Reserva sin conductor ni fase en ruta: no compite con pedido al instante. */
export function reservaProgramadaNoBloqueaViajeAhora(
  data: AnyViajeMap,
  uid: string,
): boolean {
  if (!usuarioEsClienteEnDoc(data, uid)) return false;
  if (!docMarcadoProgramado(data) || docEsPedidoAhora(data)) return false;

  const st = normalizeEstado(trimOrEmpty(data.estado));
  if (data.completado === true || esTerminal(st)) return false;
  if (data.rechazado === true) return false;
  if (ACTIVOS.has(st)) return false;

  const taxistaId =
    trimOrEmpty(data.uidTaxista) || trimOrEmpty(data.taxistaId);
  if (taxistaId) return false;
  if (data.aceptado === true) return false;

  return true;
}

export function clienteViajeExistenteBloqueaNuevoPedido(
  data: AnyViajeMap,
  uid: string,
  nuevoEsAhora: boolean,
): boolean {
  if (!usuarioEsClienteEnDoc(data, uid)) return false;

  const st = normalizeEstado(trimOrEmpty(data.estado));
  if (data.completado === true || esTerminal(st)) return false;
  if (data.rechazado === true) return false;

  if (nuevoEsAhora && reservaProgramadaNoBloqueaViajeAhora(data, uid)) {
    return false;
  }

  if (
    nuevoEsAhora &&
    docMarcadoProgramado(data) &&
    !docEsPedidoAhora(data) &&
    !ACTIVOS.has(st)
  ) {
    const taxistaId =
      trimOrEmpty(data.uidTaxista) || trimOrEmpty(data.taxistaId);
    if (!taxistaId && data.aceptado !== true) return false;
  }

  if (data.activo === false && !esReservaProgramadaLejana(data)) {
    return false;
  }

  const canceladoPor = trimOrEmpty(data.canceladoPor).toLowerCase();
  if (
    canceladoPor &&
    (canceladoPor === "cliente" ||
      canceladoPor === "taxista" ||
      canceladoPor === "taxista_forzado" ||
      canceladoPor === "sistema_inconsistencia") &&
    !ACTIVOS.has(st)
  ) {
    return false;
  }

  if (esReservaProgramadaLejana(data)) {
    return !nuevoEsAhora;
  }

  return true;
}

export function viajeDocDebeMostrarOverlayShellCliente(
  data: AnyViajeMap,
  uid: string,
): boolean {
  const st = normalizeEstado(trimOrEmpty(data.estado));
  if (data.completado === true || esTerminal(st)) return false;
  if (data.rechazado === true) return false;

  const canceladoPor = trimOrEmpty(data.canceladoPor).toLowerCase();
  if (
    (canceladoPor === "taxista" || canceladoPor === "taxista_forzado") &&
    !ACTIVOS.has(st)
  ) {
    return false;
  }

  const esCliente = usuarioEsClienteEnDoc(data, uid);
  const taxistaId = trimOrEmpty(data.uidTaxista);

  if (
    esCliente &&
    data.programado === true &&
    data.activo !== true &&
    data.esAhora !== true &&
    !ventanaPublicacionYAceptacionOk(data)
  ) {
    return false;
  }

  if (esCliente && reservaProgramadaNoBloqueaViajeAhora(data, uid)) {
    return false;
  }

  if (ACTIVOS.has(st)) return true;
  if (data.activo === true) return true;

  if (
    st === "pendiente" ||
    st === "pendiente_pago" ||
    st === "pendiente_admin"
  ) {
    if (
      esCliente &&
      (data.esAhora === true || ventanaPublicacionYAceptacionOk(data))
    ) {
      return true;
    }
    if (taxistaId === uid) return true;
  }

  return false;
}

export function patchUsuarioTrasCrearViajeCliente(args: {
  uidCliente: string;
  nuevoViajeId: string;
  nuevoEsAhora: boolean;
  userData: AnyViajeMap | undefined;
  viajeActivoDoc: AnyViajeMap | null;
}): { viajeActivoId: string; siguienteViajeId: string } {
  const sigPrev = trimOrEmpty(args.userData?.siguienteViajeId);
  const vidPrev = trimOrEmpty(args.userData?.viajeActivoId);
  let viajeActivoId = args.nuevoViajeId;
  let siguienteViajeId = sigPrev;
  const uid = args.uidCliente;

  if (vidPrev && args.viajeActivoDoc) {
    const vd = args.viajeActivoDoc;
    const reservaPrevNoBloqueaAhora = reservaProgramadaNoBloqueaViajeAhora(
      vd,
      uid,
    );
    if (
      esReservaProgramadaLejana(vd) ||
      (args.nuevoEsAhora && reservaPrevNoBloqueaAhora)
    ) {
      if (args.nuevoEsAhora) {
        if (!sigPrev) siguienteViajeId = vidPrev;
        viajeActivoId = args.nuevoViajeId;
      } else {
        viajeActivoId = args.nuevoViajeId;
      }
    } else if (
      !args.nuevoEsAhora &&
      viajeDocDebeMostrarOverlayShellCliente(vd, uid)
    ) {
      viajeActivoId = vidPrev;
      siguienteViajeId = args.nuevoViajeId;
    }
  }

  return { viajeActivoId, siguienteViajeId };
}