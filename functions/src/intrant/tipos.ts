import type { Timestamp } from "firebase-admin/firestore";

export type IntrantCarnetEstado = "vigente" | "vencido" | "pendiente";

export type IntrantCesionEstado =
  | "pendiente_aprobacion"
  | "aprobado"
  | "rechazado";

export type IntrantCesionMetodo = "selfie" | "documento" | "biometrico";

export interface IntrantCarnet {
  numero?: string;
  fechaEmision?: string;
  fechaVencimiento?: string;
  estado?: IntrantCarnetEstado;
  urlArchivo?: string;
}

export interface IntrantDocumentos {
  cedula?: string;
  licencia?: {
    numero?: string;
    categoria?: string;
    vencimiento?: string;
    url?: string;
  };
  antecedentesPenales?: {
    fecha?: string;
    url?: string;
    estado?: string;
  };
  antidoping?: {
    fecha?: string;
    resultado?: string;
    url?: string;
  };
}

export interface IntrantVehiculo {
  placa?: string;
  chasis?: string;
  marca?: string;
  modelo?: string;
  anio?: number | string;
  seguro?: {
    poliza?: string;
    vencimiento?: string;
    url?: string;
  };
  numeroPuertas?: number | string;
}

export interface IntrantCesionCuenta {
  verificado?: boolean;
  metodo?: IntrantCesionMetodo;
  fechaVerificacion?: Timestamp | string;
  estado?: IntrantCesionEstado;
  selfieUrl?: string;
  cedulaUrl?: string;
  nombreDeclaradoCedula?: string;
}

export interface IntrantTarifaTransparente {
  base?: number;
  distancia?: number;
  tiempo?: number;
  total?: number;
}

export interface IntrantSnapshotViaje {
  carnetNumero?: string;
  vehiculoPlaca?: string;
  tarifaTransparente?: IntrantTarifaTransparente;
  canalReclamacion?: string;
}

export interface IntrantConfig {
  intrantBloqueoActivo?: boolean;
  intrantFechaActivacion?: Timestamp | string;
}

export const INTRANT_CONFIG_DOC = "config/intrant";
export const INTRANT_CANAL_RECLAMACION = "soporte@rai.do";

export type AnyMap = Record<string, unknown>;

export function asMap(v: unknown): AnyMap {
  return v !== null && typeof v === "object" && !Array.isArray(v)
    ? (v as AnyMap)
    : {};
}

export function asString(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}