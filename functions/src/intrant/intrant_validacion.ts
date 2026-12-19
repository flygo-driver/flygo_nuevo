import type {
  AnyMap,
  IntrantCarnet,
  IntrantCesionCuenta,
  IntrantDocumentos,
  IntrantVehiculo,
} from "./tipos.js";
import { asMap, asString } from "./tipos.js";

function parseIsoDate(s: string): Date | null {
  const t = Date.parse(s);
  if (Number.isNaN(t)) return null;
  return new Date(t);
}

export function normalizarNombre(s: string): string {
  return s
    .normalize("NFD")
    .replace(/\p{M}/gu, "")
    .toUpperCase()
    .replace(/\s+/g, " ")
    .trim();
}

export function carnetDesdeUsuario(d: AnyMap): IntrantCarnet {
  return asMap(d.intrantCarnet) as IntrantCarnet;
}

export function documentosDesdeUsuario(d: AnyMap): IntrantDocumentos {
  return asMap(d.intrantDocumentos) as IntrantDocumentos;
}

export function vehiculoDesdeUsuario(d: AnyMap): IntrantVehiculo {
  return asMap(d.intrantVehiculo) as IntrantVehiculo;
}

export function cesionDesdeUsuario(d: AnyMap): IntrantCesionCuenta {
  return asMap(d.intrantCesionCuenta) as IntrantCesionCuenta;
}

export function carnetVigente(carnet: IntrantCarnet, now = new Date()): boolean {
  if (carnet.estado === "vencido") return false;
  const venc = asString(carnet.fechaVencimiento);
  if (venc) {
    const dt = parseIsoDate(venc);
    if (dt && dt.getTime() < now.getTime()) return false;
  }
  if (asString(carnet.numero).length < 3) return false;
  if (!asString(carnet.urlArchivo)) return false;
  return carnet.estado === "vigente" || carnet.estado === "pendiente";
}

export function documentosCompletos(doc: IntrantDocumentos): boolean {
  if (!asString(doc.cedula)) return false;
  const lic = asMap(doc.licencia);
  if (!asString(lic.numero) || !asString(lic.url)) return false;
  const ap = asMap(doc.antecedentesPenales);
  if (!asString(ap.url)) return false;
  const ad = asMap(doc.antidoping);
  if (!asString(ad.url) || !asString(ad.resultado)) return false;
  return true;
}

export function vehiculoCompleto(v: IntrantVehiculo): boolean {
  if (!asString(v.placa) || !asString(v.chasis)) return false;
  const seg = asMap(v.seguro);
  if (!asString(seg.poliza) || !asString(seg.url)) return false;
  return true;
}

export function identidadAprobada(cesion: IntrantCesionCuenta): boolean {
  return cesion.verificado === true && cesion.estado === "aprobado";
}

export function identidadEnviada(cesion: IntrantCesionCuenta): boolean {
  return (
    !!asString(cesion.selfieUrl) &&
    !!asString(cesion.cedulaUrl) &&
    !!asString(cesion.nombreDeclaradoCedula)
  );
}

export function evaluarCumplimientoIntrant(
  d: AnyMap,
  now = new Date(),
): { cumple: boolean; errores: string[] } {
  const errores: string[] = [];
  const carnet = carnetDesdeUsuario(d);
  const docs = documentosDesdeUsuario(d);
  const veh = vehiculoDesdeUsuario(d);
  const cesion = cesionDesdeUsuario(d);

  if (!carnetVigente(carnet, now)) {
    errores.push("Carné INTRANT no vigente o incompleto");
  }
  if (!documentosCompletos(docs)) {
    errores.push("Documentos obligatorios incompletos");
  }
  if (!vehiculoCompleto(veh)) {
    errores.push("Datos del vehículo (placa, chasis, seguro) incompletos");
  }
  if (!identidadAprobada(cesion)) {
    errores.push("Verificación de identidad no aprobada");
  }

  return { cumple: errores.length === 0, errores };
}

export function requisitosListosParaRevision(d: AnyMap): string[] {
  const errores: string[] = [];
  const carnet = carnetDesdeUsuario(d);
  const docs = documentosDesdeUsuario(d);
  const veh = vehiculoDesdeUsuario(d);
  const cesion = cesionDesdeUsuario(d);

  if (asString(carnet.numero).length < 3 || !asString(carnet.urlArchivo)) {
    errores.push("Falta carné INTRANT");
  }
  if (!documentosCompletos(docs)) {
    errores.push("Faltan documentos personales");
  }
  if (!vehiculoCompleto(veh)) {
    errores.push("Faltan documentos del vehículo");
  }
  if (!identidadEnviada(cesion)) {
    errores.push("Falta verificación de identidad (selfie y cédula)");
  }
  if (cesion.estado === "rechazado") {
    errores.push("Identidad rechazada: vuelve a enviar verificación");
  }
  return errores;
}