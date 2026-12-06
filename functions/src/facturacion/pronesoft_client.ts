import type { PronesoftInvoicePayload } from "./tipos.js";

const API_BASE_DEFAULT = "https://api.ecf.pronesoft.com";

export interface PronesoftEmitResult {
  encf: string;
  estadoDGII: string;
  documentStampUrl: string;
  securityCode: string;
  xmlContent: string;
  signatureValue: string;
}

export function sinCamposVacios<T extends Record<string, unknown>>(valor: T): T {
  const salida: Record<string, unknown> = {};
  for (const [clave, item] of Object.entries(valor)) {
    if (item === null || item === undefined) continue;
    if (typeof item === "string" && item.trim() === "") continue;
    if (Array.isArray(item)) {
      salida[clave] = item.map((entrada) => {
        if (entrada && typeof entrada === "object" && !Array.isArray(entrada)) {
          return sinCamposVacios(entrada as Record<string, unknown>);
        }
        return entrada;
      });
      continue;
    }
    if (typeof item === "object") {
      salida[clave] = sinCamposVacios(item as Record<string, unknown>);
      continue;
    }
    salida[clave] = item;
  }
  return salida as T;
}

function apiBase(): string {
  return (process.env.PRONESOFT_API_BASE ?? API_BASE_DEFAULT).replace(/\/$/, "");
}

function tokenUrl(): string {
  return process.env.PRONESOFT_TOKEN_URL ?? `${apiBase()}/oauth/token`;
}

function invoiceUrl(): string {
  const path = process.env.PRONESOFT_INVOICE_PATH ?? "/v1/invoices";
  return `${apiBase()}${path.startsWith("/") ? path : `/${path}`}`;
}

async function leerJson(response: Response): Promise<Record<string, unknown>> {
  const texto = await response.text();
  if (!texto.trim()) return {};
  try {
    const parsed: unknown = JSON.parse(texto);
    if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
      return parsed as Record<string, unknown>;
    }
  } catch {
    return { raw: texto };
  }
  return { raw: texto };
}

function texto(data: Record<string, unknown>, claves: string[]): string {
  for (const clave of claves) {
    const valor = data[clave];
    if (typeof valor === "string" && valor.trim()) return valor.trim();
  }
  return "";
}

function detalleRespuestaHttp(
  response: Response,
  data: Record<string, unknown>,
  claves: string[],
  etiqueta: string,
): string {
  const partes: string[] = [];
  const principal = texto(data, claves);
  if (principal) partes.push(principal);
  let raw =
    typeof data.raw === "string" ? data.raw.trim().replace(/\s+/g, " ") : "";
  if (raw && /<html/i.test(raw)) {
    const titulo = raw.match(/<title[^>]*>([^<]+)/i)?.[1]?.trim();
    partes.push(
      titulo
        ? `respuesta HTML: «${titulo}» (URL OAuth incorrecta, no es la API Pronesoft)`
        : "respuesta HTML en lugar de JSON (revisar PRONESOFT_API_BASE y PRONESOFT_TOKEN_URL)",
    );
    raw = "";
  } else if (raw && raw !== principal) {
    partes.push(raw.slice(0, 120));
  }
  const status = `${response.status}${response.statusText ? ` ${response.statusText}` : ""}`;
  let pista = "";
  if (response.status === 503) {
    pista =
      " — servicio no disponible (Pronesoft caído, mantenimiento o PRONESOFT_API_BASE incorrecto)";
  } else if (response.status === 401 || response.status === 403) {
    pista = " — revise PRONESOFT_CLIENT_ID / PRONESOFT_CLIENT_SECRET";
  }
  const cuerpo = partes.join(" · ") || "sin detalle en el cuerpo de respuesta";
  return `${etiqueta} ${status}${pista}: ${cuerpo}`;
}

export async function obtenerAccessToken(): Promise<string> {
  const clientId = (process.env.PRONESOFT_CLIENT_ID ?? "").trim();
  const clientSecret = (process.env.PRONESOFT_CLIENT_SECRET ?? "").trim();
  if (!clientId || !clientSecret) {
    throw new Error(
      "Faltan PRONESOFT_CLIENT_ID o PRONESOFT_CLIENT_SECRET",
    );
  }

  const body = new URLSearchParams({
    grant_type: "client_credentials",
    client_id: clientId,
    client_secret: clientSecret,
  });

  const response = await fetch(tokenUrl(), {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body,
  });
  const data = await leerJson(response);
  if (!response.ok) {
    throw new Error(
      detalleRespuestaHttp(response, data, [
        "error_description",
        "message",
        "error",
        "detail",
        "title",
      ], "Pronesoft OAuth"),
    );
  }
  const token = texto(data, ["access_token", "accessToken", "token"]);
  if (!token) throw new Error("Pronesoft no devolvió access_token");
  return token;
}

/** Envía el JSON. Pronesoft firma SHA-256 y transmite a la DGII. */
export async function emitirEnPronesoft(
  payload: PronesoftInvoicePayload,
): Promise<PronesoftEmitResult> {
  const limpio = sinCamposVacios(
    payload as unknown as Record<string, unknown>,
  );
  const token = await obtenerAccessToken();
  const response = await fetch(invoiceUrl(), {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(limpio),
  });
  const data = await leerJson(response);
  if (!response.ok) {
    throw new Error(
      detalleRespuestaHttp(response, data, [
        "message",
        "error",
        "detail",
        "error_description",
        "title",
      ], "Pronesoft e-CF"),
    );
  }

  const signatureValue = texto(data, [
    "signatureValue",
    "SignatureValue",
    "securityCode",
    "codigoSeguridad",
  ]);

  return {
    encf: texto(data, ["encf", "eNCF", "ncf", "ENCF"]),
    estadoDGII: texto(data, ["estadoDGII", "status", "dgiiStatus", "state"]) ||
      "enviado",
    documentStampUrl: texto(data, [
      "documentStampUrl",
      "stampUrl",
      "pdfUrl",
      "url",
    ]),
    securityCode: texto(data, ["securityCode", "codigoSeguridad"]).slice(0, 6) ||
      signatureValue.replace(/\s+/g, "").slice(0, 6),
    xmlContent: texto(data, ["xmlContent", "xml", "signedXml"]),
    signatureValue,
  };
}
