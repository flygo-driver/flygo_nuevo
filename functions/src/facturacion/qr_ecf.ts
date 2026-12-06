import type { TipoEcf } from "./tipos.js";

/** Consumo electrónico por debajo de este monto usa el QR corto de la DGII. */
export const UMBRAL_E32_QR_CORTO_RD = 250_000;

const QR_BASE_DEFAULT = "https://ecf.dgii.gov.do/ecf/consultatimbre";

export interface DatosQrEcf {
  tipo: TipoEcf;
  rncEmisor: string;
  encf: string;
  montoTotal: number;
  codigoSeguridad: string;
  rncComprador?: string;
  /** dd-MM-yyyy */
  fechaEmision?: string;
  /** dd-MM-yyyy HH:mm:ss */
  fechaFirma?: string;
  baseUrl?: string;
}

export function codigoSeguridadDesdeFirma(signatureValue: string): string {
  const compacto = signatureValue.replace(/\s+/g, "");
  return compacto.slice(0, 6);
}

export function formatearFechaEmisionDgii(fecha: Date): string {
  const partes = partesSantoDomingo(fecha);
  return `${partes.dd}-${partes.mm}-${partes.yyyy}`;
}

export function formatearFechaFirmaDgii(fecha: Date): string {
  const partes = partesSantoDomingo(fecha);
  return `${partes.dd}-${partes.mm}-${partes.yyyy} ${partes.hh}:${partes.min}:${partes.ss}`;
}

function partesSantoDomingo(fecha: Date): {
  dd: string;
  mm: string;
  yyyy: string;
  hh: string;
  min: string;
  ss: string;
} {
  const fmt = new Intl.DateTimeFormat("en-GB", {
    timeZone: "America/Santo_Domingo",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
    hourCycle: "h23",
  });
  const map = new Map(
    fmt.formatToParts(fecha).map((p) => [p.type, p.value]),
  );
  return {
    dd: map.get("day") ?? "01",
    mm: map.get("month") ?? "01",
    yyyy: map.get("year") ?? "1970",
    hh: map.get("hour") ?? "00",
    min: map.get("minute") ?? "00",
    ss: map.get("second") ?? "00",
  };
}

/**
 * URL de consulta de timbre.
 * E31: emisor, e-NCF, comprador, fechas, monto y código.
 * E32 menor a RD$250,000: solo emisor, e-NCF, monto y código.
 */
export function urlQrEcf(datos: DatosQrEcf): string {
  const rncEmisor = datos.rncEmisor.trim();
  const encf = datos.encf.trim();
  const codigo = datos.codigoSeguridad.trim();
  if (!rncEmisor || !encf || !codigo) {
    throw new Error("QR e-CF requiere RncEmisor, ENCF y CodigoSeguridad");
  }
  if (!Number.isFinite(datos.montoTotal) || datos.montoTotal < 0) {
    throw new Error("QR e-CF requiere MontoTotal válido");
  }

  const params = new URLSearchParams();
  params.set("RncEmisor", rncEmisor);
  params.set("ENCF", encf);

  if (datos.tipo === "E31") {
    const rncComprador = (datos.rncComprador ?? "").trim();
    const fechaEmision = (datos.fechaEmision ?? "").trim();
    const fechaFirma = (datos.fechaFirma ?? "").trim();
    if (!rncComprador || !fechaEmision || !fechaFirma) {
      throw new Error(
        "QR E31 requiere RncComprador, FechaEmision y FechaFirma",
      );
    }
    params.set("RncComprador", rncComprador);
    params.set("FechaEmision", fechaEmision);
    params.set("MontoTotal", datos.montoTotal.toFixed(2));
    params.set("FechaFirma", fechaFirma);
    params.set("CodigoSeguridad", codigo.slice(0, 6));
  } else if (datos.montoTotal < UMBRAL_E32_QR_CORTO_RD) {
    params.set("MontoTotal", datos.montoTotal.toFixed(2));
    params.set("CodigoSeguridad", codigo.slice(0, 6));
  } else {
    throw new Error(
      "E32 de RD$250,000 o más queda fuera de este módulo; Pronesoft define el resumen",
    );
  }

  const base = (datos.baseUrl ?? process.env.DGII_QR_BASE_URL ?? QR_BASE_DEFAULT)
    .replace(/\/$/, "");
  return `${base}?${params.toString()}`;
}
